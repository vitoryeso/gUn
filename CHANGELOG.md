# Changelog

Todas as mudanças relevantes do gUn. O formato segue [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/); a versão canônica fica em [`VERSION`](VERSION).

## [Unreleased]

## [1.7.0] — 2026-12-23

### Adicionado

- **Repeat por deck**: botão `↻` no transporte de cada deck ativa loop nativo (`audio.loop`) e no `cueAudio`, persistido em `gun.repeat.v1` (`c991f13`).
- **Modo POT (knobs giratórios)**: botão `POT` na topbar troca todos os sliders (faders A/B/MASTER, crossfader, tempo, FX, EQ do mixer/master, saídas e faixa de faders do phone) por knobs que giram; arraste ↑/↓ (Shift = fino, Alt = ultra-fino), scroll do mouse, teclado (setas/PageUp/PageDown/Home/End) e duplo clique reseta; estado salvo em `gun.knobs.v1`. O seek das faixas continua como barra de progresso.

### Corrigido

- **Knobs POT em FX e SAÍDAS**: knobs maiores (24 px no desktop, 20 px no gunbar, 28–30 px no phone), anel de progresso desenhado dentro do corpo (sem sobrepor linhas/botões vizinhos) e sincronização contínua com mudanças programáticas (AUTO PFL DLY, FLAT, `updateFxUI`/`updateCueLevelUI`).

## [1.6.0] — 2026-12-21

### Adicionado

- **Auto-update local**: `tools/update_local.ps1` baixa a release, valida hash/SHA-256, faz backup e rollback da instalação anterior, integrado ao `GET /api/update` que agora lê `latest.json`/manifesto da release (`35ade7e`, `a1f27e2`).
- **Manifesto de release**: `tools/build_release_manifest.py` gera `latest.json`/checksums no workflow a partir dos assets publicados (`a1f27e2`).

### Corrigido

- **Sliders verticais** (faders A/B/MASTER, EQ A/B, MASTER EQ): trilho e thumb agora ficam centralizados no eixo vertical (`d18e50a`, `c6c2e55`).
- **Platter**: clique/Enter davam `TypeError` e não alternavam play/pause (`c6c2e55`).
- **Streaming/URL do CDN**: proxy envia chunks fechados de 1 MiB no `Range`, evitando o 403 do googlevideo em `Range` aberto (`c6c2e55`).
- **Layout desktop/phone/gunbar**: modais acima do topbar/dock, breakpoint compacto em ≤800 px (pads C5–C8 visíveis em 1365×768), SAÍDAS/output-rack cabendo no gunbar, crossfader e sliders alinhados, descript do artista com clamp e “ler mais” (`93bc7e0`).
- **Acessibilidade/interação**: Space não sequestra controles focados, cards de artista/álbum/playlist focáveis por teclado, foco preso nos modais, hambúrguer alterna a sheet em phone/gunbar (`c6c2e55`).
- **Follow-ups**: placeholder i18n ao trocar aba, plural de status, TTL do import, aria-label do play, sem 2º download do `cueAudio`, sheet fecha ao carregar faixa (`3dd7dac`).

## [1.5.0] — 2026-12-21

### Adicionado

- **Browse na barra lateral**: artistas, álbuns e playlists abrem dentro do painel direito (decks e mixer sempre visíveis), com botão `← Voltar` e pilha de navegação; no modo gunbar o browse abre como gaveta à direita e no phone fica dentro do painel da biblioteca (`40e9f3b`).
- **Empacotamento Flatpak**: correções de staging, ícone/desktop app-id, refs `master` do `flatpak-builder` e limite de espaço do ostree (`f992cc5`, `2e5dad7`, `2c9833f`, `707c607`, `f9888ba`).
- **`ROADMAP.md`** com as frentes futuras publicadas (inclui a avaliação do backend em Blood).

### Corrigido

- **Reprodução parando com erro do CDN (403 acima de 1 MiB)**: o proxy `/api/audio` agora faz streaming pass-through do `Range` (sem limitar cada resposta a 256 KiB), eliminando a rajada de requisições do Chromium ao googlevideo que causava o erro `FFmpegDemuxer` e interrompia a música (`6b8b210`).
- **Análise BPM**: passa a resolver uma URL de stream dedicada, baixar chunks de 512 KiB de forma sequencial com espaçamento e só iniciar depois dos metadados do `<audio>`, sem competir com o deck; a fila de aceite do servidor subiu para 64 conexões (`6b8b210`).

## [1.4.0] — 2026-12-20

### Adicionado

- **Login Google / playlists (OAuth 2.0)**: modal de Conta com Authorization Code + PKCE (`youtube.readonly`), token local em `%APPDATA%\gUn\oauth_token.json` (ou `~/.config/gun`), aba Playlists da conta via YouTube Data API v3 (`978b63a`).
- **Beat Jump e beat loops**: botões de salto por ½–16 batidas e pads de loop em batidas (`0.25`–`32`), além de busca na biblioteca (`4ec64df`).
- **Cursor customizado** (seta gunmetal, sem retícula), adaptado ao tamanho do cursor do sistema (`8029230`, `7573649`, `4e93bc5`, `4620929`, `4209c52`).
- **Auto-update check**: `GET /api/update` com cache ~6 h, timeout curto, `GUN_UPDATE_CHECK=0` desliga e aviso discreto na topbar quando há versão nova.
- **Modo LAN**: flag `--lan` escuta em `0.0.0.0` com proteção por token (`?t=`/cookie), mantendo `127.0.0.1` como padrão.
- **i18n PT/EN e acessibilidade**: toggle persistente PT/EN (default pt-BR), `aria-label` nos controles custom (pads, platter, canvas de saída), foco visível e navegação por Tab.
- **Biblioteca e browse com paginação**: `X-Gun-Next-Token`/continuação em `/api/library` e `/api/browse` (shelf/playlist), botão **Carregar mais** preservando pilha e deduplicando por id; aba **EPs** filtrada no servidor (subtipo EP, sem karaokê/tributo/capa, preferindo relevância do artista).
- **Descoberta de versão do InnerTube**: `clientVersion` do WEB_REMIX descoberto via `ytcfg` com cache TTL 6 h, override por ambiente e fallback constante, mantendo o fallback `VISIONOS` no `/api/stream`.
- **Playlists Google**: cache local das playlists/faixas (TTL 6 h), botões de atualizar/limpar cache, aviso para playlists especiais (Curtidas/Mixes) e estados offline/erro.
- **Backup local e M3U**: exportar/importar JSON (favoritos, recentes, fila A SEGUIR, sets, EQ, saídas e preferências) com validação/mescla, além de exportação M3U/M3U8 da fila e dos sets; cache de URL com TTL configurável e re-resolução com backoff.
- **Análise e áudio offline**: análise progressiva de 60 s com refinamento em background, cancelamento ao trocar de faixa, limite de concorrência, cache versionado em IndexedDB, retry manual e métricas; cache de áudio offline em blocos Range (IndexedDB + fallback OPFS/memória, LRU e tratamento de quota).
- **Recursos de DJ/áudio (merge `feat/dj-audio`)**: keylock e detecção de tonalidade/Key (Camelot), grade de beats editável (TAP, nudge e downbeat), FX por deck (delay/reverb/filter), gravação do set, hot cues persistentes (`gun.cues.v1`), loops roll/resize/move, scratch audível com buffer decodificado, zoom + overview da waveform, cue-mix/PFL.
- **Empacotamento Linux**: AppImage portátil (`linux/build_appimage.sh`) e manifesto/script Flatpak (`linux/flatpak`, `linux/build_flatpak.sh`).
- **Site/landing** em `site/` (Firebase Hosting) com screenshots reais em `docs/screenshots/`.
- **Release/infra**: `LICENSE` MIT, `VERSION` como fonte única + `tools/bump_version.py`, CI (testes puros do backend, `bump_version.py --check`, shellcheck, `tools/sync_page.py`), workflow de release por tag e code signing opcional Windows via `signtool`.

### Corrigido

- **SYNC para BPMs distantes**: faixa de tempo selecionável ±8% / ±16% / ±50%, ampliação automática da faixa do deck escravo no SYNC e preservação do BPM ao trocar a faixa (`ed80da8`, `4869964`).
- **Responsividade** entre decks, racks e painéis (`777f6ca`).

## [1.3.0] — 2026-12-19

### Adicionado

- **Beat sync** (`SYNC`/`MASTER`): iguala BPM e alinha a fase ao outro deck, com correção de deriva e troca de papéis (`9cb8022`).
- Pacotes `.deb`/`.rpm` atualizados para 1.3.0 (`9afc0d3`).

## [1.2.0] — 2026-12-19

### Adicionado

- **Waveform real** com picos em 3 bandas, **BPM detectado** em Web Worker, grade de beats e **tempo fader** com faixas de pitch (`e6dbeb0`).
- Cache de análise em IndexedDB (`gun.analysis`) e prefetch de faixas (`d97f457`).

## [1.1.0] — 2026-12-19

### Adicionado

- **Redesign v2** da interface: sidebar, controladora com dois decks, painel YTM, barra de mini-decks e rack de EQ/saídas (`d52fa4f`, `e321a0e`).
- **Master Output** com modos HEAT/FFT/SCOPE e cores por deck A/B (`673cc0e`).
- Portal desktop Windows (WebView2) com instaladores Inno Setup e MSI, e pacotes Linux `.deb`/`.rpm` (`c8fcd88`).
- Modal de conta (cookies) e README com downloads (`d9a05f0`).

## [1.0.0] — 2026-12-18

### Adicionado

- Player/comunicação básica do gUn em Ship para YouTube Music (`6fd3e25`).
- Biblioteca categorizada (músicas/artistas/álbuns/EPs/playlists), páginas de artista/álbum/playlist, recentes e favoritos (`d090d99`, `d676c8d`, `aabbb76`).
- Console DJ de dois decks com pads, mixer, crossfader e cache de URLs; equalizador Web Audio por deck e master (`c5ef427`, `8d553a6`).
- Saídas independentes MASTER/FONE (PFL), split cue, compensação de delay e ferramenta de calibração WASAPI (`d130c3a`, `e7f48ed`, `d0fef35`, `7a39d97`, `e804120`, `d1ed809`).
- Prova de latência e documentação (`afc4077`, `c2e861a`, `d0c96ce`, `9476f00`).
- Port desktop Windows (backend Python + WebView2), instaladores e pacotes Linux iniciais (`7c86bb7`, `19edb0d`, `711fa9c`, `7e7b10d`).
