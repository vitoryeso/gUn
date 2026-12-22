<p align="center">
  <a href="https://github.com/vitoryeso/gUn/releases/latest" title="Baixar o gUn para Windows e Linux">
    <img src="desktop/assets/icon.png" width="160" alt="gUn — logotipo">
  </a>
</p>

<h1 align="center">gUn</h1>

<p align="center">
  <a href="https://github.com/vitoryeso/gUn/releases/latest">
    <img src="https://img.shields.io/badge/Download-Windows%20%7C%20Linux-e52d3b?style=for-the-badge&logo=github&logoColor=white" alt="Baixar gUn — Windows e Linux">
  </a>
  <a href="https://gun.vitoryeso.com">
    <img src="https://img.shields.io/badge/Site-gun.vitoryeso.com-1b1b1f?style=for-the-badge&logo=firefox&logoColor=white" alt="Site oficial do gUn">
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-c7c7cc?style=for-the-badge" alt="Licença MIT">
  </a>
</p>
<p align="center"><sub>Windows: <code>.exe</code> (Inno) e <code>.msi</code> · Linux: <code>.deb</code>, <code>.rpm</code>, <code>.AppImage</code> e Flatpak · Site: <a href="https://gun.vitoryeso.com">gun.vitoryeso.com</a></sub></p>

Console DJ para YouTube Music escrito em [Ship](https://ship-lang.dev/). Documentação resumida em inglês: [`README.en.md`](README.en.md). Itens futuros e experimentos em [`ROADMAP.md`](ROADMAP.md).

Dois decks com capa/platter, pads de hot cue e loop, waveform real com grade de beats, BPM detectado em Web Worker, tempo fader com faixas ±8/16/50%, **beat sync** (SYNC + MASTER com alinhamento de fase e faixa automática), mixer com faders, crossfader equal-power, master, saídas independentes MASTER + FONE (PFL) e equalizador Web Audio por canal/master com medidores reais, além de uma biblioteca completa de YouTube Music (músicas, artistas, álbuns, EPs, playlists, recentes e favoritos) com páginas ricas de artista.

A interface **redesign v2** (_controladora_) traz barra lateral de navegação e sets, palco central com os dois decks, painel direito com abas **BIBLIOTECA / A SEGUIR**, rack inferior de **MASTER EQ + SAÍDAS**, visualizador **MASTER OUTPUT** (HEAT/FFT/SCOPE) e barra inferior de mini-player dupla. A paleta é preta/cinza com vermelho e aço apenas para estado (progresso, PFL, deck A/B).

## Screenshots

Capturadas da UI real (dados de demonstração via mocks locais; script em `tools/capture_screenshots.py`):

![Controladora do gUn com decks A/B, mixer, Master Output e racks](docs/screenshots/gun-controladora.png)

| Explorar / artista | MASTER OUTPUT + MASTER EQ / SAÍDAS |
|---|---|
| ![Página de artista](docs/screenshots/gun-explorar.png) | ![Racks de saída e EQ](docs/screenshots/gun-saidas-eq.png) |

## Requisitos

- Linux x86-64 com glibc >= 2.34. Para rodar do fonte precisa do toolchain nightly do Ship no `PATH` (https://ship-lang.dev/download/); nos pacotes `.deb`/`.rpm` o binário já vai compilado.
- `yt-dlp` **recente** no `PATH` (testado com 2026.12.12; versões antigas como 2026.03.17 retornam HTTP 403 ao baixar/resolver áudio).
- Acesso de rede a `music.youtube.com`, `*.googlevideo.com`, `*.ytimg.com` e hosts de thumbnail do Google (`yt3.googleusercontent.com`, `*.ggpht.com`).
- Navegador com Web Audio; Chromium/Chrome desktop para saídas MASTER/FONE independentes (`setSinkId`).

## Rodar

```sh
ship exec apps/gUn@live
# abra http://127.0.0.1:8787 no navegador
```

Para validar a tipagem/efeitos:

```sh
ship check apps/gUn@live
```

## Testes, CI e sincronia da UI

O CI (`.github/workflows/ci.yml`) roda em `ubuntu-latest` e `windows-latest`:

```sh
python -m compileall -q desktop tools tests
python -m pytest tests -q                    # backend puro + bump_version (sem rede)
python tools/bump_version.py --check         # VERSION x README/instaladores/spec
shellcheck -S warning linux/*.sh linux/gUn-launcher
python tools/sync_page.py                    # Page.html (Ship) == desktop/web/index.html
```

`tools/sync_page.py` sobe `ship exec apps/gUn@live`, busca `http://127.0.0.1:8787/` e compara com `desktop/web/index.html`. Sem `ship` no `PATH` (como no CI) ele pula com aviso e sai 0; use `--require-ship` para exigir `ship` num check local/pré-commit. A UI canônica continua em `apps/gUn/g-un.sexp` (Page.html) — edite via Ship e espelhe em `desktop/web/index.html`.

O workflow `.github/workflows/release.yml` roda em tags `vX.Y.Z` (precisa bater com `VERSION`) e também pode ser disparado manualmente (`workflow_dispatch`, input `tag`): gera `gUn.exe`, `gUnSetup-*.exe`, `gUn-*.msi`, `.deb`, `.rpm`, `.AppImage`, `.flatpak` (best effort) e o tarball Linux, anexando tudo à release. O job Linux usa o toolchain Ship pinado na release pré-release `ship-toolchain` (nightly de 2026-12-17, glibc 2.34) porque o nightly atual do ship-lang.dev exige GLIBC 2.44 e não inclui Std no arquivo. Assinatura opcional via secrets `GUN_CERT_PFX_BASE64` e `GUN_CERT_PASSWORD`.

## Site / landing

A landing page estática fica em [`site/`](site/index.html), publicada em **https://gun.vitoryeso.com** (domínio customizado Firebase Hosting; fallback https://yesolabs-site.web.app, projeto `yesolabs-site`; config em `site/firebase.json`/`site/.firebaserc`), com screenshots reais, recursos, downloads e instruções de instalação. Para testar localmente:

```sh
cd site && python -m http.server 8080   # http://127.0.0.1:8080/
```

O deploy (`cd site && firebase deploy --only hosting --project yesolabs-site`) está documentado em [`site/README.md`](site/README.md). Versão em inglês resumida: [`README.en.md`](README.en.md).

## Linux (pacotes `.deb`, `.rpm`, AppImage e Flatpak)

Instaladores nativos para as principais distros, ambos com o app no menu, ícones hicolor, `/usr/bin/gUn` e `/usr/bin/gUn-launcher` (que sobe o servidor em background e abre `http://127.0.0.1:8787/` no navegador). A versão padrão vem de [`VERSION`](VERSION); `--version` sobrescreve pontualmente.

```sh
ship build apps/gUn@live --release -o build/gUn
bash linux/build_linux_packages.sh --version 1.6.0
# saídas em dist/linux/
sudo apt install ./dist/linux/gun_1.6.0_amd64.deb       # Ubuntu/Debian/Mint/Pop!
sudo dnf install ./dist/linux/gun-1.6.0-1.x86_64.rpm    # Fedora/RHEL/openSUSE
```
 
- `.deb`: `gun_1.6.0_amd64.deb` (depende de `libc6 >= 2.34` e `bash`; recomenda `yt-dlp`, `xdg-utils`, `chromium | firefox`).
- `.rpm`: `gun-1.6.0-1.x86_64.rpm` (mesmos `Requires`/`Recommends`).
- Para rebuildar: requer `dpkg-deb` (e `fakeroot` se a versão não tiver `--root-owner-group`) para o `.deb`; para o `.rpm` usa `rpmbuild` se instalado, senão Docker com `linux/Dockerfile.rpm`.
- Instala `/usr/libexec/gUn/gUn`, `/usr/bin/gUn` (symlink), `/usr/bin/gUn-launcher`, `/usr/share/applications/gUn.desktop`, ícones em `/usr/share/icons/hicolor/.../apps/gUn.*` e docs em `/usr/share/doc/gun/`.
- Instale `yt-dlp` recente (recomendado via pip/pipx em `~/.local/bin`, que o launcher inclui no `PATH`) e um navegador compatível.
- Pacotes de arquivo `.deb`/`.rpm` em si não têm ícone customizável no gerenciador de arquivos (o ícone de tipo é do desktop/MIME); o app instalado, atalhos e menu usam o ícone do gUn.

### AppImage (portátil, sem root)

```sh
bash linux/build_appimage.sh --binary build/gUn
# saída: dist/linux/gUn-1.4.0-x86_64.AppImage
chmod +x dist/linux/gUn-1.4.0-x86_64.AppImage
./dist/linux/gUn-1.4.0-x86_64.AppImage
```

O AppImage embute o binário, o `.desktop`, os ícones hicolor e um `AppRun` equivalente ao `gUn-launcher` (sobe o servidor local na 8787 se necessário e abre o navegador; mantém o processo vivo até você fechar o terminal/processo). Não precisa de root nem instalação. O script usa `appimagetool` do `PATH` ou `APPIMAGETOOL=/caminho`; se não existir, baixa o `appimagetool-x86_64.AppImage` contínuo para `~/.cache/gun/`.

### Flatpak (manifesto local)

```sh
# requer flatpak + flatpak-builder e runtime org.freedesktop.Platform/Sdk 24.08
bash linux/build_flatpak.sh --binary build/gUn
# saída: dist/linux/gUn-1.4.0.flatpak
flatpak install --user dist/linux/gUn-1.4.0.flatpak
```

O manifesto fica em `linux/flatpak/io.github.vitoryeso.gUn.yml` (app-id `io.github.vitoryeso.gUn`, `--share=network` para o servidor local e o portal `org.freedesktop.portal.Desktop` para abrir o navegador). O script prepara `linux/flatpak/files/` (ignorado pelo git) com o binário, launcher, ícone e docs, roda `flatpak-builder` num diretório temporário e gera o bundle `.flatpak`. A validação completa exige `flatpak-builder` + runtime instalados.

## Desktop Windows

Há um app desktop Windows independente do toolchain Ship em [`desktop/`](desktop/README.md). Instaladores e pacotes estão na página de [releases](https://github.com/vitoryeso/gUn/releases):
WebView2 + backend Python com port da API (`search`, `library`, `browse`, `stream`, proxy de áudio/thumb).

```powershell
cd desktop
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe desktop_app.py   # janela nativa
.\build.ps1                               # gera desktop\dist\gUn.exe
.\build_installers.ps1                    # gera desktop\dist\installers\gUnSetup-1.6.0.exe e gUn-1.6.0.msi
```

O executável embute Python, `requests`, `yt-dlp` e a UI redesign v2 (`desktop/web/index.html`, mantida em sincronia com `Page.html` do app Ship); requer WebView2 Runtime (padrão no Windows 10/11). Login Google por OAuth 2.0 para playlists (veja abaixo); cookies opcionais só por ambiente (`GUN_COOKIES`/`GUN_COOKIES_FROM_BROWSER`) para o resolvedor; fallback `yt-dlp` forçável com `GUN_RESOLVER=ytdlp`.

Os instaladores usam uma variante cinza do ícone (`desktop/installer/assets/icon.*`) para diferenciar o instalador do `gUn.exe`/atalhos (ícone escuro original). O MSI tem wizard em português com tela final **“Concluído”** e checkbox **“Iniciar gUn”** marcado (abre o app ao clicar em Concluir). O MSI não controla o ícone do arquivo `.msi` no Explorer (Windows usa o ícone genérico de pacote MSI); o cinza aparece no ARP e o setup Inno usa o ícone cinza embutido.

## Interface (redesign v2)

| Região | Conteúdo |
|---|---|
| Topbar | Hamburger (recolhe/expande a lateral), logo gUn, busca, status, aviso de **nova versão** (quando há update), botão **PT/EN**, **PROVA** e botão de **Conta** (login Google OAuth) |
| Sidebar | **Controladora**, **Explorar**, **Biblioteca**, botão **+ Novo set** e atalhos Favoritos/Recentes + sets salvos |
| Controladora | Deck A · mixer estreito (EQ 3 bandas por deck embutido, faders, crossfader) · Deck B; abaixo **MASTER OUTPUT** e rack **MASTER EQ + SAÍDAS** |
| Painel direito | Abas **BIBLIOTECA** (busca e listas) e **A SEGUIR** (fila de preparação, contador no badge) |
| Barra inferior | Mini-decks A/B clicáveis (selecionam o deck ativo), capa, título/artista, tempo e progresso de cada deck + crossfader espelhado |

- **A SEGUIR**: o botão `＋` em cada faixa enfileira a música (`localStorage gun.queue.v1`, até 100, sem duplicar). A aba permite carregar em `A`/`B`, remover item ou `LIMPAR` a fila.
- **Sets**: `+ Novo set` abre um modal próprio (sem `prompt` nativo, compatível com WebView2) e salva uma cópia da fila A SEGUIR em `localStorage gun.sets.v1` (até 30 sets). Clicar num set recarrega suas faixas em A SEGUIR; `×` abre confirmação para remover.
- **Explorar / páginas**: abrir artista, álbum ou playlist mostra o browse dentro do painel lateral direito (decks e mixer continuam visíveis); o botão `← Voltar` percorre a pilha (álbum → artista → biblioteca). No modo gunbar abre como gaveta à direita e no phone fica no painel da biblioteca.
- **Master Output**: identidade por deck usando os taps `AnalyserNode` pós-EQ/fader/crossfader de A e B; o `masterAnalyser` continua só para nível/dB total e `−∞ dB` em silêncio. **HEAT** = STFT waterfall log com duas camadas aditivas/screen: A vermelho `#e52d3b`, B aço `#c7c7cc`; quando ambos tocam, as colunas misturam as cores (vermelho+aço → rosa/claro). **FFT** = 64 bandas espelhadas A para cima (vermelho) e B para baixo (aço), cada uma com peak-hold na sua cor. **SCOPE** = sobreposição dos traços de tempo dos decks ativos (A vermelho, B aço) em screen. Alterna modos pelos botões ou clique no canvas.
- **Conta (desktop)**: botão de usuário na topbar abre o modal **Conta Google / YouTube Music**. Mostra `Modo anônimo`, `Aguardando login no navegador…` ou `Conta Google conectada` (`email · nome`), inicia o **OAuth 2.0 do Google** (escopo `youtube.readonly`) no navegador padrão e permite sair. O token fica só no computador; a aba **Playlists** (busca vazia) lista e abre as playlists da conta Google conectada via YouTube Data API v3.
- **Master EQ + SAÍDAS** ficam no rack inferior; **EQ A/B** ficam dentro do mixer. Todos os IDs/controles de áudio continuam os mesmos.

## Biblioteca

Painel direito fixo (328–380 px conforme a largura, ocupa a altura da janela, rolagem própria) com abas, chips e cards:

| Aba | Conteúdo | Ação |
|---|---|---|
| **Músicas** | Resultados de música do YouTube Music com artista, álbum e duração | Estrela (favoritar) e botões `A`/`B` para **carregar** no deck; duplo clique carrega no deck ativo |
| **Artistas** | Cards com foto, nome e ouvintes mensais | Clique abre a página do artista |
| **Álbuns** | Cards de álbuns, EPs e singles | Clique abre o álbum com a lista de faixas |
| **EPs** | Só resultados do tipo `EP` (busca com viés `"<termo> ep"` e filtro pelo subtipo) | Clique abre o EP |
| **Playlists** | Busca playlists da comunidade; com conta Google conectada e busca vazia, lista as **playlists da sua conta** | Clique abre a playlist; faixas carregam em A/B ou A SEGUIR |
| **Recentes** | Últimas faixas carregadas nos decks (`localStorage gun.recent.v1`, até 50, sem duplicatas) | Campo de busca filtra em tempo real; `A`/`B` carrega de novo |
| **Favoritos** | Faixas favoritadas (`localStorage gun.favorites.v1`) | Estrela remove; `A`/`B` carrega |

### Página do artista

- Cabeçalho hero com foto/banner, nome, ouvintes mensais, chips de estatísticas e seção **Sobre** com descrição (3 linhas + `ler mais`/`ler menos`, com rolagem interna ao expandir).
- **Top músicas**: até 100 faixas (via playlist de "Top músicas" do artista), 10 visíveis + `Ver todas`/`Ver menos`, com numeração, estrela e `A`/`B`.
- **Álbuns**: discografia completa do artista (ex.: 56 no Queen), 12 visíveis + `Ver todas`.
- **Singles e EPs**: discografia de singles/EPs (ex.: 27), cards com badge `EP`/`SINGLE`.
- **Vídeos** e **Apresentações ao vivo**: faixas tocáveis extraídas de `watchEndpoint`.
- **Incluído em** e **Playlists do artista**: cards de playlists que abrem a playlist.
- **Os fãs também podem gostar de...**: artistas relacionados que abrem outra página de artista.
- Navegação em pilha: abrir um álbum/playlist/artista relacionado a partir de um artista e voltar (`←`) restaura a página anterior sem refetch.

### Álbum, EP e playlist

- Cabeçalho hero com capa, título, subtítulo, metadados e chips de contagem.
- Lista de faixas numerada com estrela e botões `A`/`B`; carregar não inicia o play.
- Navegação: `←` volta para a página anterior (ex.: artista) ou para a busca.

### Thumbnails

Fotos de artistas/álbuns do Google (`yt3.googleusercontent.com`, `*.ggpht.com`, `lh3.googleusercontent.com`) passam pelo proxy same-origin `GET /api/thumb?u=<url>` (hosts permitidos, cache de 1 dia) para evitar bloqueio CORS/ORB; músicas usam `i.ytimg.com` direto; falhas caem para placeholder local.

## Comportamento ao carregar uma faixa

- Clicar em `A` ou `B` (ou duplo clique na linha) **apenas carrega** a faixa no deck: resolve a URL se necessário, pré-carrega metadados/primeiro trecho (`preload="metadata"`), posiciona em 0:00 e deixa o deck **pronto/pausado**. Nada toca automaticamente.
- `▶` (ou `CUE`/`Space`) inicia a reprodução. `CUE` pausado começa no cue point; `CUE` tocando pausa e volta ao cue point.
- Carregar no deck oposto não interrompe o deck que já está tocando.
- Ao pausar, o deck muda para `preload="none"`: o navegador para de baixar o resto da faixa e não ocupa conexões do proxy. Ao dar play de novo, volta para `preload="auto"`.
- Em erro de áudio, o retry preserva o estado `wantPlay` do deck.

## Controles DJ

| Controle | Ação |
|---|---|
| Biblioteca `A` / `B` | Carrega a faixa no deck (pausado, sem tocar) |
| Biblioteca `＋` | Adiciona a faixa à fila **A SEGUIR** |
| Mini-decks na barra inferior | Clique seleciona o deck ativo; mostram capa, título/artista, tempo e progresso |
| Platter (arrastar / roda) | Arrastar o prato faz scratch/seek; roda do mouse avança/volta (Shift = 2 s); clique simples no prato vazio alterna play |
| Sidebar | Controladora/Explorar/Biblioteca, + Novo set e atalhos Favoritos/Recentes/sets |
| Platter / PLAY | Play/pause do deck; o platter gira enquanto toca |
| CUE | Tocando: pausa e volta ao cue point. Pausado: toca do cue point. `Shift+clique` define o cue point na posição atual |
| TEMPO | Fader de pitch com faixa selecionável **±8% / ±16% / ±50%** (clique no botão `±8%` ao lado do TEMPO para alternar; `playbackRate = 1 + slider × faixa`; duplo clique → 0%). Trocar a faixa preserva o BPM atual. O rótulo mostra o % e o **BPM efetivo** (`BPM detectado × rate`), e a waveform exibe esse BPM efetivo junto à grade de beats. |
| SYNC / MASTER | `SYNC` no deck escravo iguala o BPM efetivo ao outro deck (que vira **MASTER**) e alinha a fase das batidas. Se a diferença não couber na faixa atual, a faixa do escravo é ampliada automaticamente para caber (±16% ou ±50%; acima de ±50% o SYNC é recusado). O botão do master mostra `MASTER` e clicar nele inverte os papéis. Mexer no fader do escravo solta o SYNC; mexer no fader do master atualiza o escravo em tempo real. Enquanto os dois tocam, o tick corrige deriva de fase acima de ~15 ms. |
| Waveform | Janela de 8 s centrada na posição atual, com picos reais em 3 bandas (low/mid/high, 200 buckets/s) coloridos por deck; grade de beats do BPM detectado (compassos a cada 4 beats em destaque). Arrastar a waveform faz scrub/seek na faixa; clique simples pula para o ponto clicado dentro da janela. |
| Seek | Barra de seek do track inteiro (independente da janela da waveform) |
| Pads HOT CUE (C1–C8) | Vazio: marca hot cue na posição atual. Marcado: pula para o cue (e toca). Botão direito / `Shift+clique`: limpa |
| Pads LOOP (½s–60s) | Ativa loop temporal na posição atual a partir do pad; clique de novo desliga |
| Faders A/B | Volume de cada canal (GainNode) |
| Crossfader | Curva equal-power: −1 = só A, 0 = centro (−3 dB cada), +1 = só B (duplo clique → centro) |
| MASTER | Volume master |
| **SAÍDAS** | Escolhe as saídas **MASTER** (PA) e **FONE** (CUE) independentes |
| **PFL** (deck A/B) | Manda o áudio bruto do deck para a saída FONE (pré-fader/pré-EQ) |
| CUE VOL | Volume da saída FONE |
| Teclado | `Space` play/pause do deck ativo · `A`/`B` seleciona deck · `1–8` pads · `C` cue · `P` PFL do deck ativo |

Os dois decks têm elementos `<audio>` próprios: é possível tocar as duas faixas ao mesmo tempo e fazer crossfade.

## Saídas múltiplas (PA + fone)

O painel **SAÍDAS** no mixer roteia dois barramentos independentes no Chrome/Edge:

- **MASTER** → saída de pauta (caixa/PA): o mix normal (faders, crossfader, master, EQs).
- **FONE** → saída de monitoração: recebe apenas os decks com **PFL** ativo, em volume `CUE VOL`.
- **SPLIT** (`SPLIT CUE`) → usa **uma única saída estéreo** (a saída MASTER): MASTER mixado no canal **L** e PFL no canal **R**. O select FONE fica desabilitado enquanto o split está ligado; o PFL passa pelo mesmo `AudioContext` do master, sem duplicar saída direta.
- **PFL DLY** (`-150` a `+150 ms`) → compensação de latência entre os barramentos: valor positivo atrasa o FONE (R no split); valor negativo atrasa o MASTER (L no split). Fica em 0 ms por padrão.
- **AUTO** → estima a compensação a partir da latência reportada pelos dois `AudioContexts` (`baseLatency`/`outputLatency` e `getOutputTimestamp`), ajusta `PFL DLY` e mostra `M`/`F` em ms. Em split cue ou com MASTER e FONE na mesma saída, define 0 ms. É uma estimativa do navegador; para o buffer real de cada endpoint use o calibrador externo abaixo.
- **TESTE** → dispara um beep de 1 kHz sincronizado no MASTER e no FONE (L/R no split cue) para conferir roteamento e compensação de ouvido.

Fluxo típico: escolha `MASTER` na interface ligada à caixa e `FONE` nos fones (ou na segunda saída da interface). Clique em **HABILITAR** uma vez — o Chrome pede permissão de microfone apenas para listar os dispositivos de saída (`enumerateDevices`); o stream é encerrado na hora e nada é gravado. Ligue **PFL** no deck B (ou `P` com ele ativo) e dê play no deck B: você ouve B no fone para achar o drop enquanto o deck A continua tocando na caixa; fader/crossfader do canal B seguem controlando só a saída MASTER.

- O áudio do PFL é **pré-fader e pré-EQ** (não passa pelo equalizador nem pelo master).
- Em saídas separadas, o PFL usa um `<audio>` próprio (`cueAudio`) ligado a um `AudioContext` de cue com `DelayNode` (compensação `PFL DLY`) e `setSinkId` próprio; o master usa outro `AudioContext` com `setSinkId`.
- Em `SPLIT CUE`, o tap de cada deck (`source` pré-EQ) vai para um `ChannelMerger` (L = master, R = PFL) dentro do `AudioContext` do master, com `DelayNode` no braço do cue para `PFL DLY` positivo e nos braços do master para `PFL DLY` negativo.
- Seleção de dispositivos, `CUE VOL`, `PFL DLY` e `SPLIT CUE` persistem em `localStorage` (`gun.output.v1`); PFL começa desligado a cada carregamento.
- Se as saídas não estiverem liberadas ou o navegador não suportar `setSinkId`, só a saída padrão fica disponível e a interface avisa no status do painel.
- Com MASTER e FONE na mesma saída e SPLIT desligado, o PFL não toca (evita duplicar/phasing); o status e a dica do painel orientam a usar SPLIT ou escolher outra saída.

### Guia rápido e caso da Behringer UMC 202HD

O painel `SAÍDAS` mostra uma dica dinâmica (`#routing-hint`) e o botão `?` abre um guia com a lista de saídas que o Chrome está vendo e os cenários de ligação.

- Se `MASTER` e `FONE` apontam para a mesma saída e SPLIT está desligado, a dica avisa que caixa e fone ouvem o mesmo mix; nesse estado o `PFL` fica **silencioso** (para não duplicar ou causar cancelamento de fase). Escolha outra saída em `FONE` ou use `SPLIT`.
- **Behringer UMC 202HD sozinha:** o Windows expõe **uma única saída estéreo** (`OUT 1-2 (BEHRINGER UMC 202HD 192k)`); o jack de fone e as saídas principais compartilham esse stream. Com caixa e fone ambos nela, não há separação por software.
  - `SPLIT CUE` resolve para fone estéreo: **L = MASTER**, **R = FONE/PFL**. Se a caixa também estiver no mesmo par estéreo, ela recebe L e R (o R com PFL) — é limitação física; para caixa separada, mova a caixa ou o fone para outra saída.
  - Alternativa real: mova o fone (ou a caixa) para outra saída do PC e selecione em `FONE`/`MASTER`.
- **Saídas detectadas neste PC (xmain):** `OUT 1-2 (BEHRINGER UMC 202HD 192k)`, `LG FULL HD (2- NVIDIA High Definition Audio)` (áudio HDMI/DP do monitor) e `Digital Audio (S/PDIF) (2- High Definition Audio Device)`.
- **P3 da placa-mãe:** o Windows/Chrome atualmente **não lista** uma saída analógica do codec da placa-mãe; só o `Digital Audio (S/PDIF)` (digital, não é o P3). Para usar o P3, habilite o codec/driver de áudio da placa-mãe (Realtek/High Definition Audio) no Windows/BIOS; aí a saída analógica aparece para `HABILITAR`.
- **S/PDIF para fone:** não é recomendado — é digital e o loopback mostrou **~45,6 ms** de buffer extra nesse endpoint; prefira BEHRINGER, monitor LG/HDMI ou uma saída analógica/USB.
- Para conferir o roteamento: `TESTE` toca um beep no MASTER e no FONE (L/R no split); `AUTO`/`PFL DLY` ajustam a compensação.

### Calibração externa de PFL (WASAPI loopback)

Para medir a diferença real de latência entre dois endpoints (não só a estimativa do Chrome), use `tools/calibrate_pfl_loopback.py` (requer Chrome desktop com `--remote-debugging-port=9333`, gUn aberto com MASTER/FONE escolhidos, e Python com `numpy`, `soundcard`, `requests`, `websocket-client`):

```sh
python tools/calibrate_pfl_loopback.py --cdp http://127.0.0.1:9333 --runs 9 --apply
```

O script zera temporariamente o `PFL DLY`, faz um disparo de aquecimento, captura simultaneamente o loopback WASAPI do dispositivo MASTER e do FONE enquanto o **TESTE** toca beeps sincronizados de 1 kHz, calcula a mediana da diferença de chegada e (com `--apply`) grava o valor em `PFL DLY`.

Também mede a **latência absoluta** de cada endpoint (`agendamento do TESTE → onset no loopback`, ex.: ~31–34 ms em BEHRINGER/LG) e salva um JSON por par e por dispositivo de loopback em `~/.config/gun/pfl-calibration.json` (ou `--json CAMINHO`), com `abs_ms` por lado, `diff_ms`, `suggested_pfl_dly_ms`, `applied`/`applied_value_ms` e timestamps. O JSON é mesclado entre execuções (`pairs` e `devices`).

Exemplos reais medidos: BEHRINGER OUT 1-2 → LG FULL HD: 9 runs deram `MASTER abs 33,85 ms`, `FONE abs 32,64 ms`, `diff +1,31 ms` → `PFL DLY +1 ms` (outra sessão com 5 runs deu `−0,77 ms`); BEHRINGER OUT 1-2 → S/PDIF deu `−45,59 ms` → `−46 ms`, enquanto o `AUTO` do navegador informava `−1 ms` porque não vê o buffer do endpoint S/PDIF. A variação entre sessões é ~±3 ms pelo alinhamento dos streams de loopback; prefira `--runs 9`. Tabela completa em [`LATENCY.md`](LATENCY.md).

## Equalizador

Rack `EQ` no mesmo grafo Web Audio dos dois decks:

| Grupo | Bandas | Faixa | Filtros |
|---|---|---|---|
| **EQ · DECK A** | LOW · MID · HIGH | ±12 dB (passo 1 dB) | lowshelf 250 Hz · peaking 1 kHz (Q 1) · highshelf 6 kHz |
| **MASTER EQ** | 60 · 230 · 910 · 3.6k · 14k | ±12 dB (passo 1 dB) | lowshelf 60 Hz · peaking 230/910/3600 Hz (Q 0.8) · highshelf 14 kHz |
| **EQ · DECK B** | LOW · MID · HIGH | ±12 dB (passo 1 dB) | mesmos filtros do deck A |

- Arraste para ajustar; valor em dB ao lado; duplo clique zera a banda; `FLAT` zera o grupo.
- Persistência em `localStorage` (`gun.eq.v1`).
- Cadeia: `MediaElementSource → EQ deck (3 bandas) → Gain (fader × crossfader) → Analyser → EQ master (5 bandas) → Gain master → Analyser master → destination`.
- Medidores usam RMS real dos `AnalyserNode`.

## Cache e tempo de troca

- **Cache de URL** em `localStorage` (`gun.urlcache.v1`, TTL 2 h, até 60 faixas) + memória da sessão.
- **Análise de áudio local (IndexedDB `gun.analysis`)**: ao carregar a faixa, o frontend baixa o áudio em blocos `Range` de 256 KB (até 6 em paralelo), decodifica com `OfflineAudioContext`, reduz para mono 12 kHz e analisa num Web Worker. Picos em 3 bandas (Biquad lowpass 250 Hz / highpass 3,5 kHz, máximo absoluto por bucket, 200 buckets/s) e BPM por fluxo espectral (FFT 512, hop 64 → 187,5 fps) + autocorrelação com prior de 120 BPM e normalização de meio/dobro para BPM < 85. A prévia usa os primeiros 60 s e é refinada com a faixa inteira; o resultado fica em IndexedDB e carrega em ~0,3 s nos próximos usos.
- **Resolução direta**: `/api/stream/{id}` usa o `player` da InnerTube (cliente `VISIONOS`) com `visitorData` primeiro (~0,1–0,7 s) e cai para `yt-dlp` só se a API direta falhar. O `visitorData` é devolvido junto com a URL, guardado em `localStorage` (`gun.visitor.v1`) e enviado como `?v=` nas próximas resoluções, evitando buscar a home do YouTube a cada faixa.
- **Prefetch**: após cada busca de músicas (ou ao abrir artista/álbum/playlist), a primeira faixa é resolvida em segundo plano; o ponto verde marca faixas com URL pronta. Prefetch limitado a 1 reduz chamadas ao YouTube.
- **Proxy de áudio same-origin**: `/api/audio/{id}?u=<url-do-cdn>` faz `Range` no `*.googlevideo.com` (chunk de até 256 KB por request, `206 Partial Content`, cache de 1 h) para o Web Audio API poder processar o sinal sem CORS.
- Se o CDN recusar a URL (expirada), o frontend apaga a entrada e re-resolve uma vez.
- Trocar entre faixas já carregadas nos dois decks é imediato; uma faixa nova resolve em ~0,14 s (com `visitorData` em cache) ou ~0,74 s (primeira resolução) no servidor.

## Login Google / playlists (OAuth 2.0, desktop)

O app desktop faz login oficial na conta Google para listar as playlists do YouTube Music via **YouTube Data API v3**:

1. Crie um projeto no Google Cloud Console e habilite a **YouTube Data API v3**.
2. Crie um **OAuth client ID** do tipo **Desktop app** e baixe o JSON (`client_secret_*.json`).
3. Salve esse arquivo como `%APPDATA%\gUn\google_client.json` (ou `~/.config/gun/google_client.json`), ou defina `GUN_GOOGLE_CLIENT_ID` e `GUN_GOOGLE_CLIENT_SECRET` no ambiente. Sem credenciais o backend mantém o placeholder `COLE_SEU_CLIENT_ID.apps.googleusercontent.com` e o modal mostra **Login Google não configurado**.
4. Em modo **Testing** do OAuth consent screen, adicione os e-mails autorizados como test users (até 100); para distribuir publicamente, o app precisa passar pela verificação do Google para o escopo `youtube.readonly`.
5. No gUn, abra **Conta** (ícone de usuário) → **Entrar com Google**. O backend sobe um callback temporário `http://127.0.0.1:<porta>/oauth/callback`, usa Authorization Code + PKCE, abre `accounts.google.com` no navegador padrão e troca o code por tokens. O token (access + refresh) fica em `%APPDATA%\gUn\oauth_token.json` (ou `~/.config/gun/oauth_token.json`) com permissão restrita e é renovado automaticamente.
6. Com a conta conectada, a aba **Playlists** com a busca vazia lista suas playlists (`playlists.list?mine=true`); clicar abre as faixas (`playlistItems.list`) com duração (`videos.list`). O áudio continua sendo resolvido pelo InnerTube/`yt-dlp` (a YouTube Data API não entrega streams); playlists especiais do YouTube Music podem não aparecer na API oficial.
7. **Sair da conta Google** remove o token local. No servidor Ship web (sem backend desktop) o modal fica em modo anônimo.

Cookies só por ambiente continuam disponíveis para o resolvedor, sem UI de importação:

| Configuração | Uso |
|---|---|
| `GUN_COOKIES=/caminho/cookies.txt` | Arquivo Netscape opcional; se presente, é enviado no header `Cookie` do InnerTube e ao fallback `yt-dlp` |
| `GUN_COOKIES_FROM_BROWSER=chrome:Default` | Opcional, só para o fallback `yt-dlp` |

## Endpoints

| Rota | Papel |
|---|---|
| `GET /` | Página HTML/CSS/JS autocontida |
| `GET /api/search/{q}` | Busca legada (tracks) |
| `GET /api/library/{filter}/{q}` | Busca categorizada (`songs`, `artists`, `albums`, `playlists`) → `Array(Item)` |
| `GET /api/browse/{kind}/{id}` | Página `artist`, `album` ou `playlist` → `BrowsePage` com `tracks`, `sections`, `description`, `meta` |
| `GET /api/stream/{id}?v=<visitor>` | Resolve URL direta de áudio: InnerTube `VISIONOS` primeiro, `yt-dlp` como fallback → `{url, visitor, source}`; `v` é opcional |
| `GET /api/audio/{id}?u=<cdn>` | Proxy de áudio same-origin com suporte a `Range` |
| `GET /api/thumb?u=<google-url>` | Proxy de thumbnails Google same-origin (cache 1 dia) |
| `GET /api/account/status` | **Desktop:** `{mode, connected, configured, client_id_source, email, name, pending, last_error, ...}` — nunca expõe tokens/secret |
| `POST /api/account/login` | **Desktop:** inicia Authorization Code + PKCE, sobe callback loopback e devolve `{auth_url, redirect_uri, opened}` |
| `POST /api/account/logout` | **Desktop:** remove o token OAuth local e volta ao modo anônimo |
| `GET /api/account/playlists` | **Desktop (conectado):** playlists da conta Google via YouTube Data API v3 → array de itens `kind:"playlist", source:"google"` |
| `GET /api/account/playlists/{id}` | **Desktop (conectado):** detalhe da playlist com `tracks` (título, artista, duração, thumb) |
| `GET /api/update` | Versão e atualização: `{current, latest, url, behind, assets}` (lê `releases/latest/download/latest.json`, fallback API GitHub, cache ~6 h; `GUN_UPDATE_CHECK=0` desliga) |

### Backend de browse

- `Search.browse` base via InnerTube (`youtubei/v1/browse`, WEB_REMIX, pt-BR).
- Para `artist`, além do browse base, busca:
  - playlist "Top músicas" (`musicShelfRenderer.bottomEndpoint.browseEndpoint.browseId`) → até ~100 faixas;
  - discografia (`MPAD` + `artistId`, params de álbuns e de singles/EPs) → 50+ álbuns e 20+ singles/EPs;
  - carrosséis da página do artista (vídeos, apresentações ao vivo, playlists, artistas relacionados) e descrição/`monthlyListenerCount`.
- `Item` unifica faixas (`kind: "song"`) e coleções (`album`, `artist`, `playlist`) com `subtitle`, `detail`, `duration`, `thumb`, `subtype`.
- `BrowseSection` = `{title, kind, items: Array(Item)}` com `kind` `songs`/`albums`/`artists`/`playlists`.

> Nota técnica: `/api/stream/{id}` responde com `Connection: close`. Sem isso, no Ship nightly atual, uma conexão keep-alive reutilizada depois de um handler que chama `Std.Process.output` (`yt-dlp`) fica pendurada na requisição seguinte.

## Prova de latência

- Botão **PROVA** na barra superior abre o modal com tabela de percentis (p50/p95/p99),
  ambiente do `AudioContext`, registros recentes e ações `Rodar benchmark`, `Exportar JSON`
  e `Limpar`.
- `window.gunLatency.report()` devolve o relatório completo; `window.gunLatency.benchmark()`
  executa cold/warm/cued/seek.
- O JSON exportável inclui timestamps por estágio (`resolve`, `url_ready`, `src_set`,
  `loadedmetadata`, `canplay`, `playing`, primeiro sinal no `AnalyserNode`, seeks),
  `PerformanceResourceTiming` e `Server-Timing`.
- `/api/stream` devolve `Server-Timing: gun_resolve;dur=...` e `/api/audio` devolve
  `Server-Timing: gun_proxy;dur=...` + `x-gun-proxy-us`.
- Resultados e método completos: [`LATENCY.md`](LATENCY.md).

## Limitações

- Uso pessoal/local, um único usuário; login é por **OAuth 2.0 do Google** no app desktop (modal de Conta) para listar playlists via YouTube Data API v3; não há senha armazenada nem login Google no servidor Ship web. O streaming de áudio não usa a Data API e segue pelo resolvedor InnerTube/`yt-dlp`.
- Sets, A SEGUIR, favoritos e recentes são locais do navegador; não sincronizam entre máquinas. Playlists da conta Google são carregadas ao vivo da API (sem cache persistente).
- O token OAuth fica em `%APPDATA%\gUn\oauth_token.json` (access + refresh; ~/.config/gun no Linux); quem tiver acesso ao seu usuário Windows pode usá-lo. Use **Sair da conta Google** ao terminar em máquina compartilhada. `GUN_GOOGLE_CLIENT_SECRET` / `google_client.json` também ficam locais.
- Para uso público, o projeto Google Cloud precisa da verificação do Google para o escopo `youtube.readonly`; em Testing só e-mails cadastrados como test users fazem login.
- **Master Output** colorido por deck usa os analisadores de A/B **antes do merger** (pós-EQ do deck, fader e crossfader), com escala compartilhada; o `masterAnalyser` continua a única fonte do dB/ nível total. O EQ master fica depois dos taps, então as camadas A/B refletem o áudio antes do EQ master (o total em dB reflete o EQ master). Os traços do `SCOPE` de A/B vêm de analisadores independentes e não são alinhados em fase; cancelamentos entre decks só aparecem no dB/forma de onda do master. Não há tentativa de separar A/B a partir do sinal somado (matematicamente subdeterminado). A cor por deck no master é uma extensão própria do gUn — Serato/rekordbox/Traktor/VirtualDJ/Mixxx usam waveform por frequência ou cor de deck nos decks e level meter no master.
- Sem paginação além do lote que o YouTube Music fornece (top músicas 100, discografia 56 álbuns/27 singles, buscadores ~20 itens).
- A aba **EPs** enviesa a consulta com `" ep"` e mantém só subtipo `EP`; resultados podem incluir karaokês/epônimos devolvidos pelo YouTube Music.
- Thumbnails passam pelo backend (custo de latência extra para 84+ imagens por página de artista; carregamento é lazy e em cache por 1 dia no navegador).
- O áudio trafega pelo backend Ship (proxy) para o Web Audio API; cada range é limitado a 256 KB.
- Mixer sem efeitos além do EQ (sem delay/reverb/flanger).
- PFL manda o áudio bruto do deck (pré-fader/pré-EQ) para a saída FONE; a sincronização do `cueAudio` busca acompanhar o deck principal (correções de posição em saltos > 120 ms). `PFL DLY` é um atraso manual (0 por padrão); `AUTO` usa a latência reportada pelo navegador (não faz loopback físico nem mede o atraso acústico/DAC real), e `TESTE` serve para conferir/ajustar de ouvido.
- A waveform dos decks usa análise real do áudio em janela de 8 s; a grade de beats assume compasso 4/4 (não há detecção de downbeat) e a posição do primeiro beat é uma estimativa por energia do onset. O **MASTER OUTPUT** usa o sinal real dos `AnalyserNode`s de A/B (HEAT/FFT/SCOPE) e do master para o dB total.
- A análise baixa o arquivo de áudio inteiro do proxy; faixas longas ou CDN lento atrasam a exibição do BPM/waveform (a reprodução não espera pela análise). Ainda não há detecção de tonalidade, waveform variável/zoom configurável ou scratch com som (o arrasto do platter/waveform faz seek). O SYNC usa BPM/fase da análise estimada (sem detecção de downbeat) e aceita diferenças de até ±50% (faixa ampliada automaticamente), alterando também o tom da faixa conforme o pitch aplicado.
- Tempo/pitch altera `playbackRate` (sem time-stretch/keylock de qualidade DJ).
- A versão do cliente InnerTube usada está fixa em `Search.search_context` (`clientVersion`); se o YouTube mudar, atualize.

## Auto-update e modo LAN

- **Atualização local (Windows/xmain):** `tools\update_local.ps1` substitui `%LOCALAPPDATA%\Programs\gUn\gUn.exe` e a cópia do Desktop (quando existe) pelo `desktop\dist\gUn.exe`, com backup em `%LOCALAPPDATA%\gUn\updates\previous\`, verificação SHA-256 e restauração automática se o app novo não abrir. Uso típico:
   ```powershell
   cd C:\Users\vitor\world\gUn
   .\tools\update_local.ps1              # copia dist\gUn.exe, encerra, troca e relança
   .\tools\update_local.ps1 -Build       # roda desktop\build.ps1 antes
   .\tools\update_local.ps1 -NoRestart   # só troca os arquivos
   ```
   O script encerra processos `gUn` antes da troca, preserva `%APPDATA%\gUn` e `%LOCALAPPDATA%\gUn\webview` e aceita `-Source`, `-InstallDir`, `-DesktopExe` e `-BackupDir` para testes isolados.
- **Verificação de versão:** o workflow de release gera `latest.json` e `SHA256SUMS.txt` na própria release (via `tools/build_release_manifest.py`), com versão, URL e assets (`name`, `url`, `size`, `sha256`, `platform`, `kind`). `GET /api/update` lê `VERSION`, consulta `https://github.com/vitoryeso/gUn/releases/latest/download/latest.json` com timeout de 4 s e usa `https://api.github.com/repos/vitoryeso/gUn/releases/latest` apenas como fallback para releases antigas sem manifesto. O resultado fica em memória e em disco por ~6 h (`%LOCALAPPDATA%\gUn\update_cache.json` no Windows; `~/.cache/gUn/update_cache.json` no Linux) e devolve `{current, latest, url, behind, assets}`. Defina `GUN_UPDATE_CHECK=0` para desligar a consulta (retorna `behind: false`). A topbar mostra um aviso discreto e clicável quando `behind` é verdadeiro; sem backend (web estática) o aviso simplesmente não aparece.
- **Modo LAN (opt-in):** o padrão continua sendo `127.0.0.1` sem autenticação. Com `--lan`, o servidor escuta em `0.0.0.0` e exige um token simples (`--token`, `GUN_LAN_TOKEN` ou um token aleatório impresso ao subir):

```sh
python desktop/desktop_app.py --lan --port 8787
# ou só o servidor:
python desktop/backend.py --lan --port 8787
# saída: http://<ip-da-lan>:8787/?t=<token>
```

Abra a URL com `?t=<token>` (o servidor grava o cookie `gun_lan` HttpOnly/SameSite=Lax e exige esse token/cookie em todas as rotas e `/api/*`; sem token a resposta é `401`). O token não é enviado a serviços externos. Em rede confiável, libere a porta no firewall apenas na sub-rede local (ex.: `sudo ufw allow from 192.168.0.0/16 to any port 8787 proto tcp` ou `New-NetFirewallRule -DisplayName "gUn LAN" -Direction Inbound -LocalPort 8787 -Protocol TCP -Action Allow` no Windows) e **não** exponha a porta na internet — o modo LAN não tem TLS.

## Idioma e acessibilidade

A UI tem um botão **PT/EN** na topbar (persistido em `localStorage gun.lang.v1`; padrão `pt-BR`) que traduz os rótulos principais da topbar, abas, painel, controles DJ, saídas/EQ e modais, mantendo todos os IDs e contratos de áudio. O modo inglês também está resumido em [`README.en.md`](README.en.md). Controles customizados (pads, platter, waveforms e canvas do Master Output) têm `aria-label` descritivo, os controles principais são alcançáveis por Tab e há foco visível (`:focus-visible`).

## Versionamento

A versão oficial fica em [`VERSION`](VERSION) (fonte única). Os builds e empacotadores leem esse arquivo; instaladores com versão literal (Inno Setup, WiX, RPM spec) são atualizados pelo script:

```sh
python tools/bump_version.py --show
python tools/bump_version.py --check   # falha se algum arquivo divergir de VERSION
python tools/bump_version.py --set 1.4.0
```

O CI roda `--check` em todo push/PR. A escolha inicial foi **1.4.0** porque o conjunto de mudanças desde o 1.3.0 (OAuth, Beat Jump/loops, SYNC ±16/50, responsividade, i18n, update check, LAN) já justifica um minor novo.

## Licença

MIT — veja [`LICENSE`](LICENSE). Copyright (c) 2026 Vitor Yeso.
