# gUn

Console DJ básico para YouTube Music escrito em [Ship](https://ship-lang.dev/).

Dois decks com platter giratório, pads de hot cue e loop, pitch/tempo, seek por waveform, mixer com faders de canal, crossfader equal-power, master, **equalizador por canal (3 bandas) + equalizador master (5 bandas)** com medidores de nível reais, além de uma biblioteca categorizada com busca por músicas, artistas, álbuns, EPs e playlists, navegação de artista/álbum/playlist, recentes e favoritos.

## Requisitos

- Linux x86-64 com o toolchain nightly do Ship (`ship`, `ship-serve`, ...) no `PATH` — instale em https://ship-lang.dev/download/.
- `yt-dlp` **recente** no `PATH` (testado com 2026.12.12; versões antigas como 2026.03.17 retornam HTTP 403 ao baixar/resolver áudio).
- Acesso de rede a `music.youtube.com` e aos hosts `*.googlevideo.com`.

## Rodar

```sh
ship exec apps/gUn@live
# abra http://127.0.0.1:8787 no navegador
```

Para validar a tipagem/efeitos:

```sh
ship check apps/gUn@live
```

## Biblioteca

Abas da biblioteca:

| Aba | Conteúdo | Ação |
|---|---|---|
| **Músicas** | Resultados de música do YouTube Music com artista, álbum e duração | Estrela (favoritar) e botões `A`/`B` para carregar e tocar; duplo clique carrega no deck ativo |
| **Artistas** | Cards de artistas com ouvintes mensais | Clique abre a página do artista com as top músicas |
| **Álbuns** | Álbuns, EPs e singles do artista/busca | Clique abre o álbum com a lista de faixas |
| **EPs** | Só resultados do tipo `EP` (busca com viés `"<termo> ep"` e filtro pelo subtipo) | Clique abre o EP com as faixas |
| **Playlists** | Playlists da comunidade | Clique abre a playlist com as faixas |
| **Recentes** | Últimas músicas tocadas nos decks (`localStorage gun.recent.v1`, até 50, sem duplicatas) | Campo de busca filtra em tempo real; `A`/`B` toca de novo |
| **Favoritos** | Faixas favoritadas (`localStorage gun.favorites.v1`) | Estrela remove; `A`/`B` toca |

Dentro de artista/álbum/EP/playlist há o cabeçalho com botão `←` para voltar aos resultados e a lista de faixas com estrela, `A`/`B` e duplo clique. A estrela também aparece no cabeçalho de cada deck para favoritar a faixa carregada.

## Controles DJ

| Controle | Ação |
|---|---|
| Biblioteca `A` / `B` | Resolve a faixa, carrega no deck e começa a tocar |
| Platter / PLAY | Play/pause do deck; o platter gira enquanto toca |
| CUE | Tocar: volta ao cue point e pausa. Pausado: toca do cue point. `Shift+clique` define o cue point na posição atual |
| TEMPO | Ajusta `playbackRate` de 0.50× a 1.50× (duplo clique → 1.00×) |
| Seek / waveform | Clique no seek ou na waveform para pular para a posição |
| Pads HOT CUE (C1–C8) | Vazio: marca hot cue na posição atual. Marcado: pula para o cue (e toca). Botão direito / `Shift+clique`: limpa |
| Pads LOOP (½s–60s) | Ativa loop temporal na posição atual a partir do pad; clique de novo desliga |
| Faders A/B (mixer) | Volume de cada canal (GainNode no grafo de áudio) |
| Crossfader | Curva equal-power: −1 = só A, 0 = centro (−3 dB cada), +1 = só B (duplo clique → centro) |
| MASTER | Volume master |
| Teclado | `Space` play/pause do deck ativo · `A`/`B` seleciona deck · `1–8` pads · `C` cue |

Os dois decks têm elementos `<audio>` próprios: é possível tocar as duas faixas ao mesmo tempo e fazer crossfade.

## Equalizador

Rack `EQ` abaixo do mixer, no mesmo grafo Web Audio dos dois decks:

| Grupo | Bandas | Faixa | Filtros |
|---|---|---|---|
| **EQ · DECK A** | LOW · MID · HIGH | ±12 dB (passo 1 dB) | lowshelf 250 Hz · peaking 1 kHz (Q 1) · highshelf 6 kHz |
| **MASTER EQ** | 60 · 230 · 910 · 3.6k · 14k | ±12 dB (passo 1 dB) | lowshelf 60 Hz · peaking 230/910/3600 Hz (Q 0.8) · highshelf 14 kHz |
| **EQ · DECK B** | LOW · MID · HIGH | ±12 dB (passo 1 dB) | mesmos filtros do deck A |

- Arraste para ajustar; o valor em dB aparece abaixo do slider. Duplo clique no slider zera a banda; botão `FLAT` zera o grupo inteiro.
- Configuração persiste em `localStorage` (`gun.eq.v1`).
- Cadeia de áudio: `MediaElementSource → 3 bandas do deck → GainNode (fader × crossfader) → AnalyserNode → 5 bandas master → GainNode master → AnalyserNode master → destination`.
- Os medidores usam o sinal real dos `AnalyserNode` (RMS em tempo real), não mais o valor nominal dos faders.

## Cache e tempo de troca

- **Cache de URL** em `localStorage` (`gun.urlcache.v1`, TTL 2 h, até 60 faixas) + memória da sessão. A URL direta do CDN é reutilizada por até 2 h, então voltar a uma faixa já resolvida não chama o `yt-dlp`.
- **Prefetch**: após cada busca de músicas (ou ao abrir um artista/álbum/playlist), as 3 primeiras faixas são resolvidas em segundo plano, uma a uma; o ponto verde no resultado indica que a URL já está pronta.
- O áudio é tocado pelo navegador via proxy same-origin `/api/audio/{id}?u=<url-do-cdn>` (um chunk de até 256 KB por request `Range`); o backend busca o range correspondente do `*.googlevideo.com` com `Range` e devolve `206 Partial Content` com `Content-Range`/`Content-Type`. O backend limita o tamanho de cada chunk e só aceita URLs `https://*.googlevideo.com` (ou `googlevideo.com`).
- Se o CDN recusar uma URL (ex.: expirada), o frontend apaga a entrada do cache e re-resolve uma vez.
- Trocar entre decks já carregados é imediato (cada deck mantém próprio `<audio>` e buffer). Carregar uma faixa nova pela primeira vez ainda leva ~2–4 s para o `yt-dlp` resolver.

## Como funciona

| Parte | Papel |
|---|---|
| `Api` / `Server` | Rotas: `GET /` (página), `GET /api/search/{q}` (busca legada), `GET /api/library/{filter}/{q}` (músicas/artistas/álbuns/playlists → JSON de `Item`), `GET /api/browse/{kind}/{id}` (artista/álbum/playlist → JSON de `BrowsePage` com faixas), `GET /api/stream/{id}` (resolve URL direta do áudio → JSON `{url}`), `GET /api/audio/{id}?u=<cdn>` (proxy `Range` same-origin para Web Audio) |
| `Search` | Cliente InnerTube (WEB_REMIX, pt-BR): busca com `params` de filtro (`songs`, `artists`, `albums`, `playlists`), parser de `Item` (tipo, subtítulo, álbum, duração, thumb, subtipo Álbum/EP/Single/Artista) e `browse` genérico de artista/álbum/playlist com cabeçalho e faixas |
| `Audio` | Resolve a URL direta do melhor áudio com `yt-dlp -f bestaudio/best -g`, valida com `Range: bytes=0-1023` no CDN (até 4 tentativas) e faz o proxy de ranges para o navegador |
| `Page` | Página HTML/CSS/JS autocontida embutida no binário: biblioteca, abas, navegação de artista/álbum/playlist, recentes/favoritos, 2 decks, pads, mixer, equalizador Web Audio e cache/prefetch no navegador |

> Nota técnica: a rota `/api/stream/{id}` responde com `Connection: close`. Sem isso, no Ship nightly atual, uma conexão keep-alive reutilizada depois de um handler que chama `Std.Process.output` (o `yt-dlp`) fica pendurada na requisição seguinte.

## Limitações

- Uso pessoal/local, um único usuário; sem login, playlists próprias ou biblioteca no servidor.
- Sem paginação: busca e páginas de artista/álbum/playlist usam o primeiro lote que o YouTube Music devolve (artista = 5 top músicas; álbum/playlist = lote inicial, ex. 9–10 faixas em playlists; busca = 20 itens).
- A aba **EPs** enviesa a consulta com `" ep"` e mantém só subtipo `EP`; resultados podem incluir karaokês/epônimos devolvidos pelo próprio YouTube Music.
- Thumbnails de artistas/álbuns vindos de `yt3.googleusercontent.com` às vezes são recusados pelo CDN; a UI cai para um placeholder local (músicas usam `i.ytimg.com` diretamente).
- O áudio trafega pelo backend Ship (proxy) porque o `googlevideo.com` não envia cabeçalhos CORS; com isso o Web Audio API pode processar o sinal. Cada range é limitado a 256 KB e não há streaming contínuo chunk-a-chunk no proxy (o navegador pede o próximo range conforme precisa; no localhost é imperceptível, via túnel SSH a latência por range aparece).
- Mixer sem efeitos além do EQ (sem delay/reverb/flanger).
- A waveform é um padrão visual determinístico por ID da faixa (não é análise de amplitude do áudio).
- Tempo/pitch altera `playbackRate` (sem time-stretch de qualidade DJ).
- A versão do cliente InnerTube usada na busca está fixa em `Search.request_body`; se o YouTube mudar, atualize `clientVersion`.
