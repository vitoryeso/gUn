# gUn — Prova de latência

Este documento define o que medimos, como medimos e o que os números provam (e o que não
provam). A meta é separar **atraso que o código do gUn adiciona** do **atraso de rede,
`yt-dlp` e da saída de áudio do navegador/SO**.

## Como reproduzir

Na interface do gUn, clique em **PROVA** (canto superior direito) e depois em
**Rodar benchmark**. O benchmark padrão executa:

- `3` carregamentos **cold** (URL removida do cache → passa por `yt-dlp` e `/api/stream`)
- `10` carregamentos **warm** (URL em cache, áudio carregado do mesmo servidor) + play + seek
- `5` execuções **cued** (warm, com `currentTime` em 25% da faixa antes do play) para medir
  o pipeline de áudio sem depender do silêncio/entrada da música

O botão **Exportar JSON** baixa `gun-latency-*.json` com todos os registros brutos.
Pelo console: `gunLatency.report()` devolve o mesmo relatório e
`await gunLatency.benchmark({coldRuns:3, warmRuns:20, cueRuns:20})` roda uma amostra maior.

O servidor envia `Server-Timing: gun_proxy;dur=...` em `/api/audio/...` e
`Server-Timing: gun_resolve;dur=...` em `/api/stream/...`; o browser lê esses valores via
`PerformanceResourceTiming.serverTiming`.

## O que é medido

| Marcador | Definição |
|---|---|
| `load.resolve_ms` | `fetch('/api/stream/{id}')` → URL do CDN resolvida (0 se cache hit) |
| `load.url_ready_ms` | início do `loadTrack` → URL pronta (inclui espera de prefetch em voo) |
| `load.src_set_ms` | `audio.src` atribuído e `audio.load()` chamado |
| `load.metadata_ms` / `load.total_ms` | até `loadedmetadata` / `canplay` |
| `proxy.server_upstream_ms` | `Server-Timing` do handler Ship: tempo dentro de `Std.Http.send` ao CDN |
| `resolve.server_ms` | `Server-Timing` do `/api/stream`: tempo gasto em `yt-dlp` + validação |
| `play.playing_ms` | clique/`play()` → evento `playing` do `<audio>` |
| `play.ttfa_signal_ms` | clique/`play()` → primeiro sinal não nulo (> 0,00001) no `AnalyserNode` do deck |
| `play.new_requests` | requisições novos `/api/audio` ou `/api/stream` iniciados durante o play |
| `play.ttfa_output_est_ms` | `ttfa_signal_ms + AudioContext.baseLatency + AudioContext.outputLatency` |
| `seek.seeked_ms` | evento `seeking` → `seeked` do `<audio>` (não é saída física) |

O sinal é lido com `getFloatTimeDomainData` a cada ~2 ms (resolução efetiva de ~4,4 ms no
Chromium testado). O `AnalyserNode` está imediatamente antes do destino do
`AudioContext`; o que acontece depois dele é o buffer de saída do navegador/SO.

## Resultados medidos

Ambiente: Chromium headless 159.0.0.0 no Windows (`hardware_concurrency: 16`,
`device_memory: 32 GB`, viewport 1365×768), `AudioContext` 48 kHz, `baseLatency = 10 ms`,
`outputLatency = 40 ms`; servidor Ship no `yalien`, acessado por `127.0.0.1:18787` através
de túnel SSH. Faixa usada pelo benchmark: primeira faixa de `queen` no YouTube Music.

Amostra grande (`coldRuns=3, warmRuns=20, cueRuns=20`):

| Cenário | Métrica | n | p50 | p95 | p99 |
|---|---|---:|---:|---:|---:|
| cold | `load.total_ms` | 3 | 3711,3 ms | 5701,3 ms | 5878,2 ms |
| cold | `load.resolve_ms` | 3 | 3001,5 ms | 3242,7 ms | 3264,1 ms |
| cold | `proxy.server_upstream_ms` | 3 | 69,0 ms | 73,5 ms | 73,9 ms |
| warm | `load.total_ms` | 20 | 6,6 ms | 41,9 ms | 505,2 ms |
| warm | `play.playing_ms` | 20 | 0,3 ms | 0,4 ms | 0,4 ms |
| warm | `play.ttfa_signal_ms` | 20 | 6,7 ms | 11,2 ms | 11,3 ms |
| warm | `play.ttfa_output_est_ms` | 20 | 56,7 ms | 61,2 ms | 61,3 ms |
| warm | `seek.seeked_ms` | 20 | 0,5 ms | 97,8 ms | 1570,2 ms |
| cue | `load.total_ms` | 20 | 7,15 ms | 11,95 ms | 12,63 ms |
| cue | `play.playing_ms` | 20 | 0,3 ms | 0,4 ms | 0,4 ms |
| cue | `play.ttfa_signal_ms` | 20 | 6,3 ms | 11,42 ms | 11,64 ms |
| cue | `play.new_requests` | 20 | 0 | 0 | 0 |
| cue | `play.ttfa_output_est_ms` | 20 | 56,3 ms | 61,42 ms | 61,64 ms |
| cue | `seek.seeked_ms` | 20 | 0,5 ms | 0,7 ms | 0,7 ms |

Amostra padrão da interface (`cold=3, warm=10, cue=5`): os valores ficam na mesma ordem (`cue play.ttfa_signal_ms` p50 6,2 ms, `warm` p50 10,9 ms,
`cold` resolve p50 2,44 s).

## O que isso prova

### 1. Caminho pré-carregado / cued: o gUn não adiciona espera além do pipeline de áudio

No cenário `cue`, a faixa está carregada (URL em cache, `readyState >= 2`), o play começa
com `currentTime` em 25% e **nenhuma requisição nova é iniciada durante o play**
(`play.new_requests = 0` em 20/20 execuções). O evento `playing` ocorre em ~0,3 ms e o
primeiro sinal chega ao `AnalyserNode` em **6,3 ms p50** (p95 11,4 ms).

O browser informa `baseLatency = 10 ms` e `outputLatency = 40 ms`. Logo o limite inferior
observável do caminho é:

```
TTFA_estimado = sinal_no_analyser + baseLatency + outputLatency
              = 6,3 ms + 10 ms + 40 ms = 56,3 ms p50
```

O valor medido de `ttfa_output_est_ms` é exatamente 56,3 ms p50. O offset do código gUn
entre o clique e o evento `playing` é ~0,3 ms; a diferença até o sinal (~6 ms) é
decodificação/entrega do elemento de mídia ao grafo Web Audio, com resolução de amostragem
de ~4,4 ms. **Não há cache miss, `yt-dlp`, rede nem espera artificial nesse caminho.**

O que não é visto pelo navegador é o buffer físico de saída depois do `AudioContext`. O
próprio navegador estima 50 ms (`base + output`); para fechar essa última lacuna é
necessário um **loopback físico** (cabo/placa de som com entrada e saída, ou captura
WASAPI/ALSA loopback) gravando um impulso e medindo o intervalo real. Sem loopback, a
prova é até a entrada do destino do `AudioContext`; os 50 ms são o lower bound reportado
pelo próprio browser, não uma invenção do gUn.

### 2. O caminho de faixa fria NÃO é o mínimo possível

No cenário `cold`, `load.total_ms` é 3,7 s p50 (p95 5,7 s), dos quais 3,0 s são
`load.resolve_ms` (dominado por `yt-dlp` + validação no servidor: `resolve.server_ms`
~2,0-3,0 s) e o restante é rede/proxy. **Isso é um limite do fluxo atual, não do
pipeline de áudio.** Para performance extrema, o mínimo real exige eliminar o custo de
faixa fria:

- resolver URLs por InnerTube direto (sem spawnar `yt-dlp` por faixa);
- manter cache persistente de áudio decodificado/arquivo local (OPFS/IndexedDB) ou
  pré-carregar em background as próximas faixas;
- manter os dois decks carregados e usar `CUE`/hot cue (caminho `cue`, ~56 ms estimado).

### 3. Seek depende do buffer

`seek.seeked_ms` é 0,5 ms p50 quando o trecho já está em buffer (cenário `cue`), mas
p95 97,8 ms e p99 1,57 s no `warm` quando o browser precisa buscar a nova posição via
proxy Range. Isso é tempo de rede/IO, não de código JS; pré-carregar a faixa inteira
(OPFS) ou manter buffer ahead reduz o p99.

## Limites da prova

1. A medição do sinal usa polling de ~2 ms; a resolução efetiva foi ~4,4 ms. Um valor
   real de 6,3 ms pode ser até ~4 ms menor; não pode ser maior que o detectado.
2. Não há loopback físico neste ambiente; `baseLatency`/`outputLatency` são as estimativas
   do Chromium. Troque por loopback para medir o buffer de hardware.
3. Os números acima incluem o túnel SSH `xmain → yalien`; o `proxy.server_upstream_ms`
   (≈70 ms) está separado do `proxy.ttfb_ms` (≈337 ms no cold, ≈747 ms no warm) para
   mostrar quanto é servidor e quanto é caminho cliente-servidor.
4. `seek.seeked_ms` mede eventos do `<audio>`, não a chegada do som ao falante.
5. O benchmark altera o deck A para a faixa de teste e restaura os valores de mixer que
   ele mesmo alterou para garantir sinal. Faixas em reprodução são pausadas.
