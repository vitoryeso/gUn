# gUn

Player de música básico para YouTube Music escrito em [Ship](https://ship-lang.dev/).

Busca músicas no catálogo do YouTube Music, toca o áudio no navegador e oferece fila, play/pause, anterior/próxima, volume, barra de progresso e avanço automático.

## Requisitos

- Linux x86-64 com o toolchain nightly do Ship (`ship`, `ship-serve`, ...) no `PATH` — instale em https://ship-lang.dev/download/.
- `yt-dlp` **recente** no `PATH` (testado com 2026.12.12; versões antigas como 2026.03.17 retornam HTTP 403 ao baixar áudio).
- Acesso de rede a `music.youtube.com`.

## Rodar

```sh
ship exec apps/gUn@live
# abra http://127.0.0.1:8787 no navegador
```

Para validar a tipagem/efeitos:

```sh
ship check apps/gUn@live
```

## Como funciona

| Parte | Papel |
|---|---|
| `Api` / `Server` | Rotas HTTP: `GET /` (página), `GET /api/search/{q}` (busca → JSON), `GET /api/stream/{id}` (bytes do áudio) |
| `Search` | Chama o endpoint InnerTube `youtubei/v1/search` (WEB_REMIX, pt-BR) e converte o JSON dinâmico (`Std.Wire.Value`) em `Std.Array(Track)` |
| `Audio` | Baixa o melhor áudio com `yt-dlp -f bestaudio/best -o -`, com até 3 tentativas, e detecta o tipo (`audio/mp4` ou `audio/webm`) pelos primeiros bytes |
| `Page` | Página HTML/CSS/JS autocontida embutida no binário: busca, fila e player `<audio>` |

O áudio é baixado inteiro pelo backend via `yt-dlp` e servido em `/api/stream/{id}`; o frontend transforma a resposta em Blob URL, o que permite seek completo mesmo com o servidor respondendo `200` fixo. O cache em memória do frontend evita baixar de novo a mesma faixa na fila.

## Limitações

- Uso pessoal/local, um único usuário; sem login, playlists ou biblioteca.
- A faixa só começa depois que o backend termina de baixá-la (alguns segundos).
- O tipo do stream é inferido apenas entre MP4 (`ftyp`) e WebM — formatos `bestaudio` do `yt-dlp`.
- A versão do cliente InnerTube usada na busca está fixa em `Search.request_body`; se o YouTube mudar, atualize `clientVersion`.
