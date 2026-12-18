#!/usr/bin/env python3
"""Calibra PFL DLY medindo os dois dispositivos de saída com WASAPI loopback.

Pré-requisitos (Windows):
  - gUn aberto no Chrome desktop com as saídas MASTER e FONE já escolhidas.
  - Chrome iniciado com --remote-debugging-port=9333 (ou passe --cdp).
  - Python com: numpy, soundcard, requests, websocket-client.

O script zera temporariamente o PFL DLY, dispara o botão TESTE (beep de 1 kHz
sincronizado no MASTER e no FONE), captura o loopback dos dois dispositivos
simultaneamente e calcula a diferença de chegada. Positivo = MASTER chegou
depois -> FONE precisa de atraso positivo; negativo = FONE chegou depois ->
MASTER precisa de atraso (valor negativo no PFL DLY).

Exemplo:
  python tools/calibrate_pfl_loopback.py --cdp http://127.0.0.1:9333 --runs 5 --apply
  python tools/calibrate_pfl_loopback.py --master-loopback BEHRINGER --cue-loopback "LG FULL HD"
"""

import argparse
import json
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


def detect_onset(y, sr):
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
    # Ignora o primeiro trecho: o stream WASAPI loopback pode entregar um
    # transiente/pacote antigo no início da captura (o beep chega ~0,3 s).
    skip = min(len(env), int(0.12 * sr))
    tail = env[skip:]
    if tail.size == 0:
        return None, peak
    tail_peak = float(tail.max())
    if tail_peak < 1e-5:
        return None, peak
    thr = tail_peak * 0.25
    idx = int(np.argmax(tail > thr)) + skip
    return idx, tail_peak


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
    ev(ws, "document.getElementById('cue-test').click(); true")
    for th in threads:
        th.join()
    m_idx, m_peak = detect_onset(res["master"], SR)
    c_idx, c_peak = detect_onset(res["cue"], SR)
    if m_idx is None or c_idx is None:
        raise RuntimeError("beep não detectado (picos M=%.5f F=%.5f)" % (m_peak, c_peak))
    m_arr = res["master_t"] + m_idx / SR
    c_arr = res["cue_t"] + c_idx / SR
    diff_ms = (m_arr - c_arr) * 1000.0
    return {
        "diff_ms": diff_ms,
        "master_arrival_s": m_idx / SR,
        "cue_arrival_s": c_idx / SR,
        "master_peak": m_peak,
        "cue_peak": c_peak,
    }


def set_page_delay(ws, value):
    return ev(ws, """(() => {
      const d = document.getElementById('cue-delay');
      d.value = String(%d);
      d.dispatchEvent(new Event('input', { bubbles: true }));
      return gunState.output.cueDelayMs;
    })()""" % int(value))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cdp", default="http://127.0.0.1:9333")
    ap.add_argument("--runs", type=int, default=9)
    ap.add_argument("--apply", action="store_true", help="aplicar o valor medido no PFL DLY da página")
    ap.add_argument("--master-loopback", default="", help="substring do nome do loopback do MASTER")
    ap.add_argument("--cue-loopback", default="", help="substring do nome do loopback do FONE")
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
                print("  run %d: M=%.3f s F=%.3f s (peak M %.4f / F %.4f) -> diff=%+.2f ms" % (
                    i + 1, r["master_arrival_s"], r["cue_arrival_s"],
                    r["master_peak"], r["cue_peak"], r["diff_ms"]))
        except Exception:
            set_page_delay(ws, old_delay)
            raise

        median = statistics.median(diffs)
        suggested = max(-150, min(150, int(round(median))))
        print("n=%d  mediana=%+.2f ms  min=%+.2f ms  max=%+.2f ms" % (
            len(diffs), median, min(diffs), max(diffs)))
        print("PFL DLY sugerido: %+d ms (positivo atrasa FONE; negativo atrasa MASTER)" % suggested)
        if args.apply:
            applied = set_page_delay(ws, suggested)
            print("Aplicado no gUn: %s ms" % applied)
        else:
            set_page_delay(ws, old_delay)
            print("Não aplicado (use --apply para gravar PFL DLY=%+d ms). Delay anterior restaurado: %s ms" % (
                suggested, old_delay))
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
