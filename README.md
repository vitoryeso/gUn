# gUn

Player de música básico para YouTube Music escrito em [Ship](https://ship-lang.dev/).

Busca músicas no catálogo do YouTube Music, toca o áudio no navegador e oferece fila, play/pause, anterior/próxima, volume, barra de progresso, seek nativo e avanço automático.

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

## Como funciona

| Parte | Papel |
|---|---|
| `Api` / `Server` | Rotas HTTP: `GET /` (página), `GET /api/search/{q}` (busca → JSON), `GET /api/stream/{id}` (resolve a URL direta do áudio → JSON `{url}`) |
| `Search` | Chama o endpoint InnerTube `youtubei/v1/search` (WEB_REMIX, pt-BR) e converte o JSON dinâmico (`Std.Wire.Value`) em `Std.Array(Track)` |
| `Audio` | Resolve a URL direta do melhor áudio com `yt-dlp -f bestaudio/best -g`, valida com uma requisição `Range: bytes=0-1023` no CDN e repete até 4 vezes se o CDN rejeitar a URL |
| `Page` | Página HTML/CSS/JS autocontida embutida no binário: busca, fila e player `<audio>` |

O áudio **não passa pelo backend**: `/api/stream/{id}` devolve a URL do `googlevideo.com`, o navegador toca direto do CDN em streaming progressivo e usa `Range` nativo do `<audio>` para seek. O frontend guarda as URLs resolvidas em memória por faixa (a troca de faixa já resolvida é imediata) e, se o CDN recusar uma URL, resolve de novo e tenta uma vez automaticamente com uma URL nova.

> Nota técnica: a rota `/api/stream/{id}` responde com `Connection: close`. Sem isso, no Ship nightly atual, uma conexão keep-alive reutilizada depois de um handler que chama `Std.Process.output` (o `yt-dlp`) fica pendurada na requisição seguinte.

## Limitações

- Uso pessoal/local, um único usuário; sem login, playlists ou biblioteca.
- A URL do `googlevideo.com` é resolvida a cada faixa na primeira vez (~2–4 s com `yt-dlp`); URLs expiram depois de algumas horas e são re-resolvidas em uma nova sessão/retry.
- A versão do cliente InnerTube usada na busca está fixa em `Search.request_body`; se o YouTube mudar, atualize `clientVersion`.
- A resolução/validação usa `yt-dlp` externo; se o formato escolhido pelo `yt-dlp` mudar ou o CDN mudar o esquema de assinatura, atualize o `yt-dlp`.
