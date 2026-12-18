#!/usr/bin/env python3
"""Calibra PFL DLY medindo os dois dispositivos de saída com WASAPI loopback.

Pré-requisitos (Windows):
  - gUn aberto no Chrome desktop com as saídas MASTER e FONE já escolhidas.
  - Chrome iniciado com --remote-debugging-port=9333 (ou passe --cdp).
  - Python com: numpy, soundcard, requests, websocket-client.

O script zera temporariamente o PFL DLY, dispara o tom de teste (beep de 1 kHz
sincronizado no MASTER e no FONE), captura o loopback dos dois dispositivos
simultaneamente, mede a latência absoluta de cada endpoint (agendamento do
TESTE -> onset capturado no loopback) e calcula a diferença de chegada.
Positivo = MASTER chegou depois -> FONE precisa de atraso positivo; negativo =
FONE chegou depois -> MASTER precisa de atraso (valor negativo no PFL DLY).

Salva um JSON de calibração por par de saídas e por dispositivo de loopback
(padrão: ~/.config/gun/pfl-calibration.json; use --json para outro caminho).

Exemplo:
  python tools/calibrate_pfl_loopback.py --cdp http://127.0.0.1:9333 --runs 9 --apply
  python tools/calibrate_pfl_loopback.py --master-loopback BEHRINGER --cue-loopback "LG FULL HD"
"""

import argparse
from datetime import datetime
import json
from pathlib import Path
import re
import statistics
import sys
import threading
import time

import numpy as np
import requests
import soundcard as sc
import websocket

SR = 48000
BEEP_HZ = 1000.0
BEEP_MS = 90.0


def cdp_connect(url):
    pages = [p for p in requests.get(url.rstrip("/") + "/json", timeout=5).json() if p.get("type") == "page"]
    if not pages:
        raise RuntimeError("nenhuma página do Chrome encontrada em " + url)
    page = next((p for p in pages if "127.0.0.1:8787" in p.get("url", "")), pages[0])
    return websocket.create_connection(page["webSocketDebuggerUrl"], timeout=30)


def ev(ws, expression, await_promise=False):
    mid = int(time.time() * 1000) % 100000000
    ws.send(json.dumps({
        "id": mid,
        "method": "Runtime.evaluate",
        "params": {
            "expression": expression,
            "awaitPromise": await_promise,
            "returnByValue": True,
            "userGesture": True,
        },
    }))
    while True:
        msg = json.loads(ws.recv())
        if msg.get("id") == mid:
            result = msg.get("result", {})
            if "exceptionDetails" in result:
                raise RuntimeError(str(result["exceptionDetails"]))
            return result.get("result", {}).get("value")


def norm(s):
    return re.sub(r"[^a-z0-9]+", " ", (s or "").lower()).strip()


def page_state(ws):
    return ev(ws, """(() => {
      const m = document.getElementById('sink-master');
      const c = document.getElementById('sink-cue');
      const label = (sel, id) => { const o = Array.from(sel.options).find(x => x.value === id); return o ? o.textContent : ''; };
      return {
        masterSink: gunState.output.masterSink,
        cueSink: gunState.output.cueSink,
        masterLabel: label(m, gunState.output.masterSink),
        cueLabel: label(c, gunState.output.cueSink),
        split: gunState.output.split,
        delayMs: gunState.output.cueDelayMs,
        hasTest: !!document.getElementById('cue-test')
      };
    })()""")


def find_loopback(devices, label, override=None):
    loops = [d for d in devices if getattr(d, "isloopback", False)]
    if not loops:
        raise RuntimeError("nenhum dispositivo de loopback WASAPI encontrado")
    query = override or label or ""
    if not query or norm(query) in ("padrao do sistema", "default", "padrao"):
        query = sc.default_speaker().name
    qn = norm(query)
    if not qn:
        raise RuntimeError("nome de dispositivo vazio")
    best = None
    best_score = 0.0
    for d in loops:
        dn = norm(d.name)
        score = 0.0
        if qn and dn and (qn in dn or dn in qn):
            score = 0.95
        else:
            qt = set(qn.split())
            dt = set(dn.split())
            score = len(qt & dt) / max(1, len(qt))
        if score > best_score:
            best_score = score
            best = d
    if best is None or best_score < 0.45:
        raise RuntimeError(
            "não encontrei loopback para %r; disponíveis: %s" % (query, ", ".join(d.name for d in loops))
        )
    return best, best_score


def detect_onset(y, sr, expected_s=None):
    x = np.asarray(y, dtype=np.float64)
    if x.ndim > 1:
        x = x[:, 0]
    if x.size == 0:
        return None, 0.0
    win = max(1, int(0.004 * sr))
    env = np.sqrt(np.convolve(x * x, np.ones(win) / win, mode="same"))
    peak = float(env.max())
    if peak < 1e-5:
        return None, peak
    if expected_s is not None:
        # O TESTE foi agendado para target_py; procuramos o beep numa janela
        # ao redor desse alvo (evita transientes antigos do stream loopback).
        start = max(0, int((expected_s - 0.05) * sr))
        end = min(len(env), int((expected_s + 0.30) * sr))
        if end <= start:
            return None, peak
        seg = env[start:end]
    else:
        start = min(len(env), int(0.12 * sr))
        seg = env[start:]
    if seg.size == 0:
        return None, peak
    seg_peak = float(seg.max())
    if seg_peak < 1e-5:
        return None, peak
    thr = seg_peak * 0.25
    idx = int(np.argmax(seg > thr)) + start
    return idx, seg_peak


def capture_once(ws, master_mic, cue_mic, seconds=1.2):
    numframes = int(SR * seconds)
    res = {}

    def rec(key, mic):
        with mic.recorder(samplerate=SR, channels=2) as rec_ctx:
            res[key + "_t"] = time.time()
            res[key] = rec_ctx.record(numframes=numframes)
            res[key + "_done"] = time.time()

    threads = [
        threading.Thread(target=rec, args=("master", master_mic)),
        threading.Thread(target=rec, args=("cue", cue_mic)),
    ]
    for th in threads:
        th.start()
    while "master_t" not in res or "cue_t" not in res:
        time.sleep(0.001)
    time.sleep(0.05)
    py_before_ms = time.time() * 1000.0
    info = ev(ws, "gunAudio.playCueTest()")
    py_after_ms = time.time() * 1000.0
    if not isinstance(info, dict) or "targetEpochMs" not in info or "pageNowEpochMs" not in info:
        raise RuntimeError("página não retornou o timing de playCueTest(); atualize o gUn")
    py_ref_ms = (py_before_ms + py_after_ms) / 2.0
    target_py_ms = py_ref_ms + (info["targetEpochMs"] - info["pageNowEpochMs"])
    for th in threads:
        th.join()
    m_expected_s = target_py_ms / 1000.0 - res["master_t"]
    c_expected_s = target_py_ms / 1000.0 - res["cue_t"]
    m_idx, m_peak = detect_onset(res["master"], SR, m_expected_s)
    c_idx, c_peak = detect_onset(res["cue"], SR, c_expected_s)
    if m_idx is None or c_idx is None:
        raise RuntimeError("beep não detectado (picos M=%.5f F=%.5f)" % (m_peak, c_peak))
    m_arr_ms = res["master_t"] * 1000.0 + (m_idx / SR) * 1000.0
    c_arr_ms = res["cue_t"] * 1000.0 + (c_idx / SR) * 1000.0
    diff_ms = m_arr_ms - c_arr_ms
    return {
        "diff_ms": diff_ms,
        "master_abs_ms": m_arr_ms - target_py_ms,
        "cue_abs_ms": c_arr_ms - target_py_ms,
        "master_arrival_s": m_idx / SR,
        "cue_arrival_s": c_idx / SR,
        "master_peak": m_peak,
        "cue_peak": c_peak,
        "target_delay_ms": info.get("delayMs"),
    }


def set_page_delay(ws, value):
    return ev(ws, """(() => {
      const d = document.getElementById('cue-delay');
      d.value = String(%d);
      d.dispatchEvent(new Event('input', { bubbles: true }));
      return gunState.output.cueDelayMs;
    })()""" % int(value))


def stats(values):
    return {
        "n": len(values),
        "median": round(statistics.median(values), 2),
        "min": round(min(values), 2),
        "max": round(max(values), 2),
        "mean": round(statistics.mean(values), 2),
    }


def default_json_path():
    return str(Path.home() / ".config" / "gun" / "pfl-calibration.json")


def load_calibration(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return data
    except FileNotFoundError:
        pass
    except Exception as e:
        print("AVISO: não consegui ler %s (%s); criando novo." % (path, e), file=sys.stderr)
    return {"version": 1, "pairs": {}, "devices": {}}


def save_calibration(path, data):
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_suffix(p.suffix + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    tmp.replace(p)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cdp", default="http://127.0.0.1:9333")
    ap.add_argument("--runs", type=int, default=9)
    ap.add_argument("--apply", action="store_true", help="aplicar o valor medido no PFL DLY da página")
    ap.add_argument("--master-loopback", default="", help="substring do nome do loopback do MASTER")
    ap.add_argument("--cue-loopback", default="", help="substring do nome do loopback do FONE")
    ap.add_argument("--json", default=default_json_path(), help="arquivo JSON de calibração (padrão: ~/.config/gun/pfl-calibration.json)")
    args = ap.parse_args()

    ws = cdp_connect(args.cdp)
    try:
        st = page_state(ws)
        if not st["hasTest"]:
            raise RuntimeError("página do gUn sem botão TESTE; atualize o app")
        print("gUn: MASTER=%r FONE=%r split=%s delay_atual=%s ms" % (
            st["masterLabel"], st["cueLabel"], st["split"], st["delayMs"]))
        if st["split"]:
            print("SPLIT CUE ligado: MASTER e FONE usam a mesma saída/contexto; PFL DLY = 0 ms.")
            if args.apply:
                set_page_delay(ws, 0)
            ws.close()
            return 0
        if st["masterSink"] == st["cueSink"]:
            print("MASTER e FONE estão na mesma saída; PFL DLY = 0 ms.")
            if args.apply:
                set_page_delay(ws, 0)
            ws.close()
            return 0

        devices = sc.all_microphones(include_loopback=True)
        master_mic, ms = find_loopback(devices, st["masterLabel"], args.master_loopback or None)
        cue_mic, cs = find_loopback(devices, st["cueLabel"], args.cue_loopback or None)
        print("loopback MASTER: %s (match %.2f)" % (master_mic.name, ms))
        print("loopback FONE:   %s (match %.2f)" % (cue_mic.name, cs))
        if str(master_mic.id) == str(cue_mic.id):
            print("Mesmo loopback para os dois lados; PFL DLY = 0 ms.")
            if args.apply:
                set_page_delay(ws, 0)
            ws.close()
            return 0

        old_delay = st["delayMs"] if isinstance(st["delayMs"], (int, float)) else 0
        ev(ws, "gunAudio.resume(); true")
        time.sleep(0.25)
        set_page_delay(ws, 0)
        time.sleep(0.2)

        diffs = []
        m_abs = []
        c_abs = []
        target_delays = []
        try:
            # A primeira captura de loopback pode ter um transitório de início;
            # descarta um aquecimento para os streams assentarem.
            try:
                capture_once(ws, master_mic, cue_mic)
            except Exception:
                pass
            for i in range(max(1, args.runs)):
                r = capture_once(ws, master_mic, cue_mic)
                diffs.append(r["diff_ms"])
                m_abs.append(r["master_abs_ms"])
                c_abs.append(r["cue_abs_ms"])
                if r.get("target_delay_ms") is not None:
                    target_delays.append(r["target_delay_ms"])
                print("  run %d: M_abs=%+.2f ms F_abs=%+.2f ms (peak M %.4f / F %.4f) -> diff=%+.2f ms" % (
                    i + 1, r["master_abs_ms"], r["cue_abs_ms"],
                    r["master_peak"], r["cue_peak"], r["diff_ms"]))
        except Exception:
            set_page_delay(ws, old_delay)
            raise

        m_stat = stats(m_abs)
        c_stat = stats(c_abs)
        d_stat = stats(diffs)
        median = d_stat["median"]
        suggested = max(-150, min(150, int(round(median))))
        print("MASTER abs: n=%d mediana=%+.2f ms (min %+.2f, max %+.2f)" % (
            m_stat["n"], m_stat["median"], m_stat["min"], m_stat["max"]))
        print("FONE   abs: n=%d mediana=%+.2f ms (min %+.2f, max %+.2f)" % (
            c_stat["n"], c_stat["median"], c_stat["min"], c_stat["max"]))
        print("Diferença (M-F): mediana=%+.2f ms  min=%+.2f ms  max=%+.2f ms" % (
            d_stat["median"], d_stat["min"], d_stat["max"]))
        print("PFL DLY sugerido: %+d ms (positivo atrasa FONE; negativo atrasa MASTER)" % suggested)
        applied = None
        if args.apply:
            applied = set_page_delay(ws, suggested)
            print("Aplicado no gUn: %s ms" % applied)
        else:
            set_page_delay(ws, old_delay)
            print("Não aplicado (use --apply para gravar PFL DLY=%+d ms). Delay anterior restaurado: %s ms" % (
                suggested, old_delay))

        measured_at = datetime.now().astimezone().isoformat(timespec="seconds")
        data = load_calibration(args.json)
        data.setdefault("version", 1)
        data["updated_at"] = measured_at
        data["method"] = (
            "TESTE 1 kHz/90 ms sincronizado; WASAPI loopback; "
            "abs = agendamento -> onset no loopback (inclui alinhamento do stream); "
            "diff = MASTER - FONE; positivo atrasa FONE"
        )
        pairs = data.setdefault("pairs", {})
        pair_key = "%s -> %s" % (st["masterLabel"], st["cueLabel"])
        pairs[pair_key] = {
            "measured_at": measured_at,
            "master": {
                "label": st["masterLabel"],
                "sink_id": st["masterSink"],
                "loopback": master_mic.name,
                "abs_ms": m_stat,
            },
            "cue": {
                "label": st["cueLabel"],
                "sink_id": st["cueSink"],
                "loopback": cue_mic.name,
                "abs_ms": c_stat,
            },
            "diff_ms": d_stat,
            "suggested_pfl_dly_ms": suggested,
            "applied": bool(args.apply),
            "applied_value_ms": applied,
            "runs": d_stat["n"],
            "sample_rate_hz": SR,
            "test_tone_hz": BEEP_HZ,
            "test_tone_ms": BEEP_MS,
            "target_delay_ms": round(statistics.median(target_delays), 2) if target_delays else None,
        }
        devices = data.setdefault("devices", {})
        for side, label, sink, mic, st_abs in (
            ("master", st["masterLabel"], st["masterSink"], master_mic, m_stat),
            ("cue", st["cueLabel"], st["cueSink"], cue_mic, c_stat),
        ):
            dev = devices.setdefault(mic.name, {"loopback": mic.name})
            dev["last_label"] = label
            dev["last_sink_id"] = sink
            dev["last_abs_ms"] = st_abs["median"]
            dev["last_abs_range_ms"] = [st_abs["min"], st_abs["max"]]
            dev["last_n"] = st_abs["n"]
            dev["updated_at"] = measured_at
        save_calibration(args.json, data)
        print("JSON de calibração salvo em %s (%d pares, %d dispositivos)" % (
            args.json, len(pairs), len(devices)))
    finally:
        try:
            ws.close()
        except Exception:
            pass
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        print("ERRO: %s" % e, file=sys.stderr)
        sys.exit(1)
