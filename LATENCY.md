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

Medições no servidor (`curl` no próprio `yalien`, `/api/stream/{id}`):

| Caso | Tempo total | `Server-Timing` | Fonte |
|---|---:|---:|---|
| Primeira resolução (sem `visitorData`) | **739 ms** | `gun_resolve;dur=738` | `innertube` |
| Resolução seguinte (com `?v=`) | **138 ms** | `gun_resolve;dur=137` | `innertube` |

Antes (só `yt-dlp`), a mesma resolução levava ~3,0 s no servidor e ~3,7 s de `load.total` no browser.

## Caminho de áudio já resolvido (cache)

Com a faixa já em `gun.urlcache.v1` e `preload="metadata"` (medição no Chromium via túnel SSH `xmain → yalien`):

| Métrica | Valor |
|---|---:|
| `load.total_ms` (metadata/canplay) | 490 ms |
| `play.playing_ms` | 5,2 ms |
| `play.ttfa_signal_ms` | **12,4 ms** |
| `play.ttfa_output_est_ms` | **62,4 ms** (`12,4 + 10 + 40`) |

O deck não baixa a faixa inteira ao carregar: `preload="metadata"`; ao pausar, o page muda para `preload="none"`, o `networkState` volta a `1` (idle) e o `buffered.end` para de crescer. Ao dar play novamente, volta para `preload="auto"`.

### O que isso prova

1. **No play de faixa já carregada**, o gUn não adiciona espera artificial: `playing` em ~5 ms, primeiro sinal no analisador em 12,4 ms, e o restante é o pipeline reportado pelo browser (`12,4 + 10 + 40 = 62,4 ms`). A medição do sinal usa polling de ~2 ms (resolução efetiva ~4 ms).
2. **O que o browser não mostra** é o buffer físico depois do `AudioContext`. `baseLatency`/`outputLatency` são estimativas do Chromium; para fechar a prova física é preciso loopback de áudio (cabo/placa ou captura WASAPI/ALSA).
3. **A resolução fria agora é dominada por rede/YouTube**, não por `yt-dlp`: 739 ms na primeira vez e 138 ms com `visitorData` em cache. Se o YouTube bloquear o IP com "Sign in to confirm you're not a bot" (ex.: excesso de testes automatizados), tanto InnerTube quanto `yt-dlp` falham até o cooldown do IP; faixas já em `gun.urlcache.v1` continuam tocando.

## Limites

1. Os números de browser incluem o túnel SSH `xmain → yalien`; o `Server-Timing` separa o tempo do servidor do caminho cliente-servidor.
2. `seek.seeked_ms` mede eventos do `<audio>`, não a chegada do som ao falante.
3. O benchmark altera o deck A para a faixa de teste e restaura os valores de mixer que ele mesmo alterou para garantir sinal. Faixas em reprodução são pausadas.
4. Sem loopback físico, a latência até o falante é `ttfa_output_est_ms` (lower bound reportado pelo Chromium), não uma medição acústica.
