# gUn

Console DJ básico para YouTube Music escrito em [Ship](https://ship-lang.dev/).

Dois decks com platter giratório, pads de hot cue e loop, pitch/tempo, seek por waveform, mixer com faders de canal, crossfader equal-power e master, busca no catálogo do YouTube Music e cache de URLs resolvidas com prefetch.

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

## Controles

| Controle | Ação |
|---|---|
| Biblioteca `A` / `B` | Resolve a faixa, carrega no deck e começa a tocar |
| Platter / PLAY | Play/pause do deck; o platter gira enquanto toca |
| CUE | Tocar: volta ao cue point e pausa. Pausado: toca do cue point. `Shift+clique` define o cue point na posição atual |
| TEMPO | Ajusta `playbackRate` de 0.50× a 1.50× (duplo clique → 1.00×) |
| Seek / waveform | Clique no seek ou na waveform para pular para a posição |
| Pads HOT CUE (C1–C8) | Vazio: marca hot cue na posição atual. Marcado: pula para o cue (e toca). Botão direito / `Shift+clique`: limpa |
| Pads LOOP (½s–60s) | Ativa loop temporal na posição atual a partir do pad; clique de novo desliga |
| Faders A/B (mixer) | Volume de cada canal (`audio.volume = master × fader × crossfader`) |
| Crossfader | Curva equal-power: −1 = só A, 0 = centro (−3 dB cada), +1 = só B (duplo clique → centro) |
| MASTER | Volume master |
| Teclado | `Space` play/pause do deck ativo · `A`/`B` seleciona deck · `1–8` pads · `C` cue |

Os dois decks têm elementos `<audio>` próprios: é possível tocar as duas faixas ao mesmo tempo e fazer crossfade.

## Cache e tempo de troca

- **Cache de URL** em `localStorage` (`gun.urlcache.v1`, TTL 2 h, até 60 faixas) + memória da sessão. A URL direta do CDN é reutilizada por até 2 h, então voltar a uma faixa já resolvida não chama o `yt-dlp`.
- **Prefetch**: após cada busca, as 3 primeiras faixas são resolvidas em segundo plano, uma a uma; o ponto verde no resultado indica que a URL já está pronta.
- O áudio em si **não** é armazenado em cache/baixado pelo backend: o navegador faz streaming direto do `*.googlevideo.com` em chunks `Range`. Se o CDN recusar uma URL (ex.: expirada), o frontend apaga a entrada e re-resolve uma vez.
- Trocar entre decks já carregados é imediato (cada deck mantém próprio `<audio>` e buffer). Carregar uma faixa nova pela primeira vez ainda leva ~2–4 s para o `yt-dlp` resolver.

## Como funciona

| Parte | Papel |
|---|---|
| `Api` / `Server` | Rotas HTTP: `GET /` (página), `GET /api/search/{q}` (busca → JSON), `GET /api/stream/{id}` (resolve a URL direta do áudio → JSON `{url}`) |
| `Search` | Chama o endpoint InnerTube `youtubei/v1/search` (WEB_REMIX, pt-BR) e converte o JSON dinâmico (`Std.Wire.Value`) em `Std.Array(Track)` |
| `Audio` | Resolve a URL direta do melhor áudio com `yt-dlp -f bestaudio/best -g`, valida com uma requisição `Range: bytes=0-1023` no CDN e repete até 4 vezes se o CDN rejeitar a URL |
| `Page` | Página HTML/CSS/JS autocontida embutida no binário: biblioteca, 2 decks, pads, mixer e cache/prefetch no navegador |

> Nota técnica: a rota `/api/stream/{id}` responde com `Connection: close`. Sem isso, no Ship nightly atual, uma conexão keep-alive reutilizada depois de um handler que chama `Std.Process.output` (o `yt-dlp`) fica pendurada na requisição seguinte.

## Limitações

- Uso pessoal/local, um único usuário; sem login, playlists ou biblioteca persistente.
- Mixer sem EQ/efeitos por limitação de CORS: áudio direto de `googlevideo.com` não pode passar por `Web Audio API` (MediaElementSource ficaria mudo), então faders/crossfader/master atuam sobre `audio.volume`.
- A waveform é um padrão visual determinístico por ID da faixa (não é análise de amplitude do áudio).
- Tempo/pitch altera `playbackRate` (as mesmas mudanças de velocidade do `<audio>`; sem time-stretch de qualidade DJ).
- A versão do cliente InnerTube usada na busca está fixa em `Search.request_body`; se o YouTube mudar, atualize `clientVersion`.
