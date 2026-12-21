# Roadmap

Itens fora da versão atual (1.4.0). Cada item só entra quando houver um teste ou medição que o cubra.

## Avaliar Blood para o backend nativo

- **Motivação:** o gUn acumulou muitas funções (streaming/proxy Range, OAuth, cache offline, análise de BPM/key, sync, FX, gravação). [Blood](https://blood-lang.org/) promete o que ajuda verificação nesse tamanho de código: refinement types, typed effects (testes trocam filesystem/clock em compile time), rechecagem incremental por função, zero `unsafe`.
- **Situação (2026-12-20):** o compilador **ainda não foi lançado**. O site diz “compiler and docs next week” e o GitHub `anomalyco/blood` não tem nenhuma release; só os 5 CLIs (`bgrep`, `bfd`, `bdu`, `bjq`, `bawk`) estão publicados.
- **Escopo da pilotagem (quando o compilador sair):** reescrever **um módulo isolado** em Blood — candidatos: proxy Range/stream (`/api/audio`) ou análise BPM/key — e medir tempo de build, tempo de teste, tamanho do binário e taxa de erros capturados em compilação contra a implementação atual.
- **Decisão:** migrar só se a pilotagem mostrar ganho real; o servidor canônico continua em Ship (`apps/gUn/g-un.sexp`) e o `backend.py` continua como port Windows até lá.

## Legado / futuros

- Controladora MIDI (hardware).
- Widgets e modo mobile dedicado.
- Vídeo promocional e `gun.vitoryeso.com`.
- Paridade de contas/playlists Google no servidor Ship (hoje só no desktop).
