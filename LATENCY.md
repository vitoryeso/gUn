# gUn — Prova de latência

Este documento separa **atraso do gUn** de **atraso de rede, YouTube/`yt-dlp` e saída de áudio do navegador/SO**.

## Como reproduzir

Na interface do gUn, clique em **PROVA** (canto superior direito) e depois em **Rodar benchmark**:

- `3` carregamentos **cold** (URL removida do cache → `/api/stream` resolve de novo)
- `10` carregamentos **warm** (URL em cache) + play + seek
- `5` execuções **cued** (URL em cache, `currentTime` em 25% da faixa antes do play)

**Exportar JSON** baixa `gun-latency-*.json`; no console, `gunLatency.report()` devolve o mesmo relatório e `await gunLatency.benchmark({coldRuns:3, warmRuns:20, cueRuns:20})` roda uma amostra maior.

O servidor envia `Server-Timing: gun_proxy;dur=...` em `/api/audio/...` e `Server-Timing: gun_resolve;dur=...` em `/api/stream/...`; o browser lê esses valores via `PerformanceResourceTiming.serverTiming`.

## Marcadores

| Marcador | Definição |
|---|---|
| `load.resolve_ms` | `fetch('/api/stream/{id}')` → URL do CDN resolvida (0 se cache hit) |
| `load.total_ms` | início do `loadTrack` → `canplay` |
| `resolve.server_ms` | `Server-Timing` do `/api/stream` |
| `proxy.server_upstream_ms` | `Server-Timing` do handler Ship: tempo dentro de `Std.Http.send` ao CDN |
| `play.playing_ms` | clique/`play()` → evento `playing` do `<audio>` |
| `play.ttfa_signal_ms` | clique/`play()` → primeiro sinal não nulo (> 0,00001) no `AnalyserNode` |
| `play.new_requests` | requisições novas `/api/audio` ou `/api/stream` durante o play |
| `play.ttfa_output_est_ms` | `ttfa_signal_ms + AudioContext.baseLatency + AudioContext.outputLatency` |
| `seek.seeked_ms` | evento `seeking` → `seeked` do `<audio>` (não é saída física) |

O `AnalyserNode` fica imediatamente antes do destino do `AudioContext`; o que vem depois é buffer de saída do navegador/SO.

## Resolução de URL

- `/api/stream/{id}` tenta primeiro o `player` da InnerTube (`clientName: VISIONOS`, `visitorData`), sem subprocesso `yt-dlp`.
- O `visitorData` volta no JSON (`{url, visitor, source}`), é guardado pelo frontend em `localStorage` (`gun.visitor.v1`) e reenviado como `?v=`; só a primeira resolução busca a home do YouTube.
- Se a resolução direta falhar (ou o host não for `*.googlevideo.com`), cai para `yt-dlp` com validação de Range.

Medições no servidor (`curl` no próprio `yalien`, `/api/stream/{id}`, 17/12/2026 ~23:55 BRT):

| Caso | Tempo total | `Server-Timing` | Fonte |
|---|---:|---:|---|
| Primeira resolução (sem `visitorData`) | **600 ms** | `gun_resolve;dur=591` | `innertube` |
| Resoluções seguintes (com `?v=`, 3 amostras) | **162–174 ms** | `gun_resolve;dur=154–166` | `innertube` |

Antes (só `yt-dlp`), a mesma resolução levava ~3,0 s no servidor e ~3,7 s de `load.total` no browser.

## Benchmark completo (17/12/2026, 23:53 BRT)

Executado no Chromium real (xmain → túnel SSH para yalien) pelo botão **PROVA → Rodar benchmark** com `gunLatency.benchmark({coldRuns:3, warmRuns:20, cueRuns:20})`, faixa **Bohemian Rhapsody** (YTM).

Ambiente reportado pelo benchmark: Chrome 159, Windows 10 x64, 16 threads, 32 GB, viewport 1365×768 DPR 1.25; `AudioContext` `running`, 48 kHz, `baseLatency=10 ms`, `outputLatency=40 ms`; 5 URLs em cache; 126 registros instrumentados.

| Cenário | Métrica | n | p50 | p95 | p99 |
|---|---|---:|---:|---:|---:|
| **cold** | `load.total_ms` | 3 | 3700 ms | 3725 ms | 3728 ms |
| **cold** | `load.resolve_ms` | 3 | 2384 ms | 3045 ms | 3104 ms |
| **cold** | `resolve.server_ms` | 3 | 162 ms | 183 ms | 185 ms |
| **cold** | `proxy.server_upstream_ms` | 3 | 82 ms | 150 ms | 156 ms |
| **cold** | `play.ttfa_signal_ms` | 3 | 6,7 ms | 8,0 ms | 8,1 ms |
| **cold** | `play.ttfa_output_est_ms` | 3 | 56,7 ms | 58,0 ms | 58,1 ms |
| **warm** | `load.total_ms` | 20 | 3,85 ms | 24,3 ms | 320,6 ms |
| **warm** | `play.playing_ms` | 20 | 0,3 ms | 1,32 ms | 1,54 ms |
| **warm** | `play.ttfa_signal_ms` | 20 | 5,75 ms | 12,11 ms | 12,18 ms |
| **warm** | `play.ttfa_output_est_ms` | 20 | 55,75 ms | 62,11 ms | 62,18 ms |
| **warm** | `play.new_requests` | 20 | 0 | 0,05 | 0,81 |
| **warm** | `seek.seeked_ms` | 20 | 0,5 ms | 90,0 ms | 1445 ms |
| **cued** | `load.total_ms` | 20 | 3,95 ms | 4,43 ms | 4,89 ms |
| **cued** | `play.playing_ms` | 20 | 0,3 ms | 0,4 ms | 0,4 ms |
| **cued** | `play.ttfa_signal_ms` | 20 | 6,4 ms | 11,12 ms | 11,34 ms |
| **cued** | `play.ttfa_output_est_ms` | 20 | 56,4 ms | 61,12 ms | 61,34 ms |
| **cued** | `play.new_requests` | 20 | 0 | 0 | 0 |
| **cued** | `seek.seeked_ms` | 20 | 1,1 ms | 2,01 ms | 2,08 ms |

O deck não baixa a faixa inteira ao carregar: `preload="metadata"`; ao pausar, o page muda para `preload="none"`, o `networkState` volta a `1` (idle) e o `buffered.end` para de crescer. Ao dar play novamente, volta para `preload="auto"`.

## Prova física: WASAPI loopback (18/12/2026, 00:13 BRT)

Para sair da estimativa do browser, medi o sinal que o Windows entrega ao endpoint de saída padrão (**BEHRINGER UMC 202HD 192k**, 48 kHz) com WASAPI loopback (`soundcard`) enquanto o deck A do gUn toca no Chrome desktop (não-headless, perfil dedicado).

- **Sinal de teste:** WAV estéreo 48 kHz com 200 ms de silêncio + burst de 1 kHz por 100 ms (amplitude 0,20), carregado no `<audio id="audio-A">` do gUn para passar pelo mesmo grafo Web Audio (MediaElementSource → EQ → fader → crossfader → analyser → master → destination).
- **Confirmação de que passou pelo mixer:** o pico observado no loopback foi **0,0962** = `0,20 × 0,85 × 0,80 × 0,7071` (amp × fader A × master × centro equal-power do crossfader).
- **Cronometragem:** 20 execuções; `performance.timeOrigin + performance.now()` imediatamente antes do clique em ▶; captura iniciada antes; marcador localizado por correlação normalizada com o template (correlação **0,9971** em todas as execuções); `delay = tempo_capturado(marcador) − timestamp_clique − 0,20 s`.

| Métrica | n | min | p50 | p95 | max | média |
|---|---:|---:|---:|---:|---:|---:|
| Clique ▶ → início do burst no WASAPI loopback | 20 | 30,73 ms | **33,91 ms** | 41,79 ms | 43,67 ms | 34,74 ms |

- `click_return_ms` do CDP (inclui ida/volta): 0,74–2,03 ms.
- O loopback captura o stream já mixado pelo Windows, depois do `AudioContext` do Chrome e **antes** do DAC/alto-falante. O número mede a latência observável por software até o endpoint de saída; **não inclui** conversão D/A, amplificador, cabo e propagação acústica.
- Incerteza: o timestamp de início da captura é anotado logo após `IAudioClient.Start`; pré-roll/buffer do audio engine pode deslocar a estimativa em cerca de um período de engine (ordem de ~10 ms). O valor medido fica abaixo dos 50 ms de `baseLatency + outputLatency` (10 + 40), que é uma estimativa conservadora do Chromium.
### Loopback físico/eletrônico pela entrada IN 1-2 (mesmo teste, 10 execuções)

Também tentei capturar o sinal pela entrada analógica `IN 1-2` da própria BEHRINGER (cabo/loopback físico ou acoplamento elétrico), no mesmo protocolo e com 300 ms de warm-up antes do clique para estabilizar o stream de entrada.

| Métrica | n | min | p50 | p95 | max | média |
|---|---:|---:|---:|---:|---:|---:|
| Clique ▶ → marcador capturado em `IN 1-2` | 10 | 65,06 ms | **69,70 ms** | 73,14 ms | 73,22 ms | 69,49 ms |

- Correlação com o template: 0,772–0,896; pico capturado 0,0036–0,0093 (≈ −28 dB em relação ao loopback WASAPI, consistente com ganho baixo de entrada ou acoplamento).
- O valor inclui o pipeline de captura da entrada (`IN 1-2`), que não é um microfone calibrado; portanto não isola a latência do alto-falante nem conversão D/A–amplificador–D/A acústica. É um limite superior observável do caminho físico/eletrônico na interface, não uma medição acústica no ar.
- O microfone da câmera Intelbras foi testado como alternativa acústica, mas o sinal ficou fraco e a correlação baixa/imprevisível (`pico ~0,0033`, `corr ~−0,45`), então foi descartado como prova. Sem microfone calibrado ou cabo OUT→IN com calibração de latência, não é possível fechar a medição até o som no ambiente.

### O que isso prova

1. **No play de faixa já carregada**, o gUn não adiciona espera artificial: `playing` em ~0,3 ms; primeiro sinal no analisador em **6,4 ms p50** (cued) / **5,75 ms p50** (warm); nenhuma requisição nova durante o play no caminho cued (`new_requests = 0` em 20/20). O restante é o pipeline reportado pelo browser (`6,4 + 10 + 40 = 56,4 ms`). A medição do sinal usa polling de ~2 ms (resolução efetiva ~4 ms).
2. **O que o browser não mostra** é o buffer físico depois do `AudioContext`. `baseLatency`/`outputLatency` são estimativas do Chromium; para fechar a prova física é preciso loopback de áudio (cabo/placa ou captura WASAPI/ALSA).
3. **A resolução fria ainda é dominada por rede/YouTube**, não por `yt-dlp`: no servidor local a primeira resolução leva ~600 ms e as seguintes com `visitorData` ~160 ms; no browser via túnel, `load.total_ms` cold ficou em ~3,7 s p50 (o `Server-Timing` foi só ~160 ms, então a diferença é rede/túnel/validação e variabilidade externa). O primeiro cold do lote foi 1,0 s; os outros dois ~3,7 s. Se o YouTube bloquear o IP com "Sign in to confirm you're not a bot" (ex.: excesso de testes automatizados), tanto InnerTube quanto `yt-dlp` falham até o cooldown do IP; faixas já em `gun.urlcache.v1` continuam tocando.
4. **Seek**: no caminho cued o seek fica em 1,1 ms p50 e 2,01 ms p95; no warm com seek para 25% da faixa, p50 0,5 ms mas p95 90 ms / p99 1,45 s quando o proxy precisa buscar um `Range` novo no CDN.

## Calibração PFL: AUTO vs loopback WASAPI (18/12/2026)

### AUTO (latência reportada pelo navegador)

Medido no Chrome desktop (xmain) com dispositivos reais, 3 execuções por par; todos os valores foram idênticos nas 3 execuções.

| MASTER | FONE | AUTO | Latência informada (M / F) | Origem |
|---|---|---:|---|---|
| OUT 1-2 (BEHRINGER UMC 202HD) | LG FULL HD (NVIDIA) | **−2 ms** | 54,5 / 56,4 ms | `getOutputTimestamp` |
| LG FULL HD (NVIDIA) | OUT 1-2 (BEHRINGER UMC 202HD) | **−1 ms** | 52,0 / 53,0 ms | `baseLatency+outputLatency` |
| OUT 1-2 (BEHRINGER UMC 202HD) | Digital Audio (S/PDIF) | **−1 ms** | 52,0 / 53,0 ms | `baseLatency+outputLatency` |
| Digital Audio (S/PDIF) | OUT 1-2 (BEHRINGER UMC 202HD) | **0 ms** | 53,0 / 53,0 ms | `baseLatency+outputLatency` |
| LG FULL HD (NVIDIA) | Digital Audio (S/PDIF) | **−1 ms** | 52,0 / 53,0 ms | `baseLatency+outputLatency` |
| Digital Audio (S/PDIF) | LG FULL HD (NVIDIA) | **−1 ms** | 52,0 / 53,0 ms | `baseLatency+outputLatency` |

O `AUTO` usa `getOutputTimestamp` quando **os dois** contextos têm timestamp fresco (< 500 ms); caso contrário usa `baseLatency + outputLatency`. Ele reflete o que o Chromium reporta, não o buffer específico de cada endpoint.

### Loopback WASAPI externo (`tools/calibrate_pfl_loopback.py`)

Para medir diferenças reais de dispositivo, o script externo `tools/calibrate_pfl_loopback.py` (Python + `soundcard`) usa o botão **TESTE** do gUn: zera temporariamente o `PFL DLY`, faz um disparo de aquecimento, dispara beeps de 1 kHz sincronizados no MASTER e no FONE e captura o loopback WASAPI dos dois dispositivos simultaneamente. A detecção usa o onset RMS do beep (ignorando os primeiros 120 ms do stream) e o resultado é a mediana de 5–9 execuções.

| MASTER | FONE | n | diffs (ms) | mediana | PFL DLY sugerido |
|---|---|---:|---|---:|---:|
| OUT 1-2 (BEHRINGER UMC 202HD) | LG FULL HD (NVIDIA) | 5 | −0,94 … −0,64 | **−0,77 ms** | **−1 ms** |
| OUT 1-2 (BEHRINGER UMC 202HD) | Digital Audio (S/PDIF) | 3 | −46,09 … −45,59 | **−45,59 ms** | **−46 ms** |
| LG FULL HD (NVIDIA) | OUT 1-2 (BEHRINGER UMC 202HD) | 3 | +0,98 … +1,05 | **+1,04 ms** | **+1 ms** |

- Sinal: `diff = chegada(MASTER) − chegada(FONE)`. Positivo → MASTER chegou depois → atrasar FONE (valor positivo); negativo → atrasar MASTER (valor negativo).
- **A divergência no par BEHRINGER → S/PDIF é a prova da limitação do AUTO:** o navegador informou `−1 ms`, mas o loopback real mediu `−45,6 ms` (buffer do endpoint S/PDIF). Para compensação de hardware real, use o script externo.
- O script aplica o valor no gUn com `--apply` (testado: gravou `-1 ms` no `PFL DLY`); em SPLIT CUE ou mesma saída retorna `0 ms` sem tocar no loopback.
- **Latência absoluta por endpoint:** além do diff, o script mede `agendamento do TESTE → onset no loopback` para cada dispositivo. Exemplo (9 runs, BEHRINGER OUT 1-2 → LG FULL HD): `MASTER abs` mediana **33,85 ms** (31,32–35,87), `FONE abs` mediana **32,64 ms** (29,89–37,48), `diff` mediana **+1,31 ms** → `PFL DLY +1 ms`. Em outra sessão (3 runs, `--apply`) deu `M 30,94 / F 33,06 / diff −2,72 ms` → `−3 ms`; a variação entre sessões é ~±3 ms pelo alinhamento do início dos streams de loopback — use 9+ execuções. Os valores absolutos ficam na mesma ordem dos **33,91 ms** medidos no loopback do clique em ▶ (seção anterior).
- **JSON de calibração por dispositivo:** por padrão grava em `~/.config/gun/pfl-calibration.json` (ou `--json CAMINHO`), mantendo pares e dispositivos:
  ```json
  {
    "version": 1,
    "pairs": {
      "MASTER -> FONE": {
        "measured_at": "...",
        "master": { "label": "...", "sink_id": "...", "loopback": "...", "abs_ms": { "n": 9, "median": 33.85, "min": 31.32, "max": 35.87, "mean": 33.35 } },
        "cue": { "label": "...", "sink_id": "...", "loopback": "...", "abs_ms": { "n": 9, "median": 32.64, "min": 29.89, "max": 37.48, "mean": 32.81 } },
        "diff_ms": { "n": 9, "median": 1.31, "min": -1.61, "max": 3.53, "mean": 0.55 },
        "suggested_pfl_dly_ms": 1,
        "applied": false,
        "applied_value_ms": null,
        "runs": 9,
        "target_delay_ms": 249.9
      }
    },
    "devices": {
      "<loopback>": { "loopback": "...", "last_label": "...", "last_sink_id": "...", "last_abs_ms": 33.85, "last_abs_range_ms": [31.32, 35.87], "last_n": 9, "updated_at": "..." }
    }
  }
  ```
- Uso:
  ```sh
  python tools/calibrate_pfl_loopback.py --cdp http://127.0.0.1:9333 --runs 9 --apply
  ```
  Requer Chrome desktop com `--remote-debugging-port`, gUn aberto com MASTER/FONE escolhidos, e Python com `numpy`, `soundcard`, `requests`, `websocket-client` (Windows/WASAPI).
- A sincronização do **TESTE** entre os dois `AudioContexts` foi corrigida: agenda ambos os beeps em `performance.now() + 250 ms`; o `setSinkId` agora desperta o contexto via `suspend/resume` quando o clock do Chrome fica parado após trocar de saída.

## Limites

1. Os números de browser incluem o túnel SSH `xmain → yalien`; o `Server-Timing` separa o tempo do servidor do caminho cliente-servidor. O benchmark cold de 23:53 BRT reflete essa latência adicional: `resolve.server_ms` ~162 ms enquanto o `fetch` no browser levou ~2,4–3,1 s.
2. `seek.seeked_ms` mede eventos do `<audio>`, não a chegada do som ao falante.
3. O benchmark altera o deck A para a faixa de teste e restaura os valores de mixer que ele mesmo alterou para garantir sinal. Faixas em reprodução são pausadas.
4. A prova de loopback foi feita por WASAPI na saída padrão (BEHRINGER UMC 202HD) do xmain, em Chrome desktop; a entrada `IN 1-2` da mesma interface também foi medida (69,70 ms p50, incluindo o pipeline de captura da entrada). Nenhuma das duas mede o som acústico no ar; para isso seria necessário microfone calibrado ou cabo OUT→IN com calibração independente de latência.
5. A calibração PFL externa (`tools/calibrate_pfl_loopback.py`) mede o loopback digital de cada endpoint (antes do DAC/alto-falante). O `AUTO` do gUn é apenas uma estimativa pelo navegador; para diferenças reais de endpoint, use o script externo ou o `TESTE` + ajuste fino.
