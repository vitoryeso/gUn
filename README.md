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
</p>
<p align="center"><sub>Windows: <code>.exe</code> (Inno) e <code>.msi</code> · Linux: <code>.deb</code>, <code>.rpm</code> e <code>.tar.gz</code></sub></p>

Console DJ para YouTube Music escrito em [Ship](https://ship-lang.dev/).

Dois decks com capa/platter, pads de hot cue e loop, waveform real com grade de beats, BPM detectado em Web Worker, tempo fader ±8%, **beat sync** (SYNC + MASTER com alinhamento de fase), mixer com faders, crossfader equal-power, master, saídas independentes MASTER + FONE (PFL) e equalizador Web Audio por canal/master com medidores reais, além de uma biblioteca completa de YouTube Music (músicas, artistas, álbuns, EPs, playlists, recentes e favoritos) com páginas ricas de artista.

A interface **redesign v2** (_controladora_) traz barra lateral de navegação e sets, palco central com os dois decks, painel direito com abas **BIBLIOTECA / A SEGUIR**, rack inferior de **MASTER EQ + SAÍDAS**, visualizador **MASTER OUTPUT** (HEAT/FFT/SCOPE) e barra inferior de mini-player dupla. A paleta é preta/cinza com vermelho e aço apenas para estado (progresso, PFL, deck A/B).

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

## Linux (pacotes `.deb` e `.rpm`)

Instaladores nativos para as principais distros, ambos com o app no menu, ícones hicolor, `/usr/bin/gUn` e `/usr/bin/gUn-launcher` (que sobe o servidor em background e abre `http://127.0.0.1:8787/` no navegador):

```sh
ship build apps/gUn@live --release -o build/gUn
bash linux/build_linux_packages.sh --version 1.3.0
# saídas em dist/linux/
sudo apt install ./dist/linux/gun_1.3.0_amd64.deb       # Ubuntu/Debian/Mint/Pop!
sudo dnf install ./dist/linux/gun-1.3.0-1.x86_64.rpm    # Fedora/RHEL/openSUSE
```
 
- `.deb`: `gun_1.3.0_amd64.deb` (depende de `libc6 >= 2.34` e `bash`; recomenda `yt-dlp`, `xdg-utils`, `chromium | firefox`).
- `.rpm`: `gun-1.3.0-1.x86_64.rpm` (mesmos `Requires`/`Recommends`).
- Para rebuildar: requer `dpkg-deb` (e `fakeroot` se a versão não tiver `--root-owner-group`) para o `.deb`; para o `.rpm` usa `rpmbuild` se instalado, senão Docker com `linux/Dockerfile.rpm`.
- Instala `/usr/libexec/gUn/gUn`, `/usr/bin/gUn` (symlink), `/usr/bin/gUn-launcher`, `/usr/share/applications/gUn.desktop`, ícones em `/usr/share/icons/hicolor/.../apps/gUn.*` e docs em `/usr/share/doc/gun/`.
- Instale `yt-dlp` recente (recomendado via pip/pipx em `~/.local/bin`, que o launcher inclui no `PATH`) e um navegador compatível.
- Pacotes de arquivo `.deb`/`.rpm` em si não têm ícone customizável no gerenciador de arquivos (o ícone de tipo é do desktop/MIME); o app instalado, atalhos e menu usam o ícone do gUn.

## Desktop Windows

Há um app desktop Windows independente do toolchain Ship em [`desktop/`](desktop/README.md). Instaladores e pacotes estão na página de [releases](https://github.com/vitoryeso/gUn/releases):
WebView2 + backend Python com port da API (`search`, `library`, `browse`, `stream`, proxy de áudio/thumb).

```powershell
cd desktop
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe desktop_app.py   # janela nativa
.\build.ps1                               # gera desktop\dist\gUn.exe
.\build_installers.ps1                    # gera desktop\dist\installers\gUnSetup-1.3.0.exe e gUn-1.3.0.msi
```

O executável embute Python, `requests`, `yt-dlp` e a UI redesign v2 (`desktop/web/index.html`, mantida em sincronia com `Page.html` do app Ship); requer WebView2 Runtime (padrão no Windows 10/11). Cookies opcionais: `GUN_COOKIES`, `%APPDATA%\gUn\cookies.txt` ou `%USERPROFILE%\.config\gun\cookies.txt`; fallback `yt-dlp` forçável com `GUN_RESOLVER=ytdlp`.

Os instaladores usam uma variante cinza do ícone (`desktop/installer/assets/icon.*`) para diferenciar o instalador do `gUn.exe`/atalhos (ícone escuro original). O MSI tem wizard em português com tela final **“Concluído”** e checkbox **“Iniciar gUn”** marcado (abre o app ao clicar em Concluir). O MSI não controla o ícone do arquivo `.msi` no Explorer (Windows usa o ícone genérico de pacote MSI); o cinza aparece no ARP e o setup Inno usa o ícone cinza embutido.

## Interface (redesign v2)

| Região | Conteúdo |
|---|---|
| Topbar | Hamburger (recolhe/expande a lateral), logo gUn, busca, status, **PROVA** e botão de **Conta** (cookies locais) |
| Sidebar | **Controladora**, **Explorar**, **Biblioteca**, botão **+ Novo set** e atalhos Favoritos/Recentes + sets salvos |
| Controladora | Deck A · mixer estreito (EQ 3 bandas por deck embutido, faders, crossfader) · Deck B; abaixo **MASTER OUTPUT** e rack **MASTER EQ + SAÍDAS** |
| Painel direito | Abas **BIBLIOTECA** (busca e listas) e **A SEGUIR** (fila de preparação, contador no badge) |
| Barra inferior | Mini-decks A/B clicáveis (selecionam o deck ativo), capa, título/artista, tempo e progresso de cada deck + crossfader espelhado |

- **A SEGUIR**: o botão `＋` em cada faixa enfileira a música (`localStorage gun.queue.v1`, até 100, sem duplicar). A aba permite carregar em `A`/`B`, remover item ou `LIMPAR` a fila.
- **Sets**: `+ Novo set` abre um modal próprio (sem `prompt` nativo, compatível com WebView2) e salva uma cópia da fila A SEGUIR em `localStorage gun.sets.v1` (até 30 sets). Clicar num set recarrega suas faixas em A SEGUIR; `×` abre confirmação para remover.
- **Explorar / páginas**: abrir artista, álbum ou playlist substitui o console por uma página completa (hero grande + seções em tela cheia); o playback continua na barra inferior. `←` volta para a tela anterior (pilha) ou para a biblioteca.
- **Master Output**: identidade por deck usando os taps `AnalyserNode` pós-EQ/fader/crossfader de A e B; o `masterAnalyser` continua só para nível/dB total e `−∞ dB` em silêncio. **HEAT** = STFT waterfall log com duas camadas aditivas/screen: A vermelho `#e52d3b`, B aço `#c7c7cc`; quando ambos tocam, as colunas misturam as cores (vermelho+aço → rosa/claro). **FFT** = 64 bandas espelhadas A para cima (vermelho) e B para baixo (aço), cada uma com peak-hold na sua cor. **SCOPE** = sobreposição dos traços de tempo dos decks ativos (A vermelho, B aço) em screen. Alterna modos pelos botões ou clique no canvas.
- **Conta (desktop)**: botão de usuário na topbar abre o modal **Conta YouTube Music**. Mostra `Modo anônimo` ou `Cookies locais conectados (N)`, importa direto os cookies do **Chrome**, **Edge** ou **Firefox** locais (ou um `cookies.txt` Netscape exportado), testa a resolução de áudio e desconecta. Sem login Google/OAuth/senha; cookies ficam só no computador.
- **Master EQ + SAÍDAS** ficam no rack inferior; **EQ A/B** ficam dentro do mixer. Todos os IDs/controles de áudio continuam os mesmos.

## Biblioteca

Painel direito fixo (328–380 px conforme a largura, ocupa a altura da janela, rolagem própria) com abas, chips e cards:

| Aba | Conteúdo | Ação |
|---|---|---|
| **Músicas** | Resultados de música do YouTube Music com artista, álbum e duração | Estrela (favoritar) e botões `A`/`B` para **carregar** no deck; duplo clique carrega no deck ativo |
| **Artistas** | Cards com foto, nome e ouvintes mensais | Clique abre a página do artista |
| **Álbuns** | Cards de álbuns, EPs e singles | Clique abre o álbum com a lista de faixas |
| **EPs** | Só resultados do tipo `EP` (busca com viés `"<termo> ep"` e filtro pelo subtipo) | Clique abre o EP |
| **Playlists** | Cards de playlists da comunidade | Clique abre a playlist |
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
| TEMPO | Fader de pitch ±8% (`playbackRate = 1 + slider × 0.08`; duplo clique → 0%); o rótulo mostra o % e o **BPM efetivo** (`BPM detectado × rate`). O display do deck (`— BPM`) mostra o BPM analisado. |
| SYNC / MASTER | `SYNC` no deck escravo iguala o BPM efetivo ao outro deck (que vira **MASTER**) dentro de ±8% e alinha a fase das batidas; se precisar de mais de ±8% o SYNC é recusado. O botão do master mostra `MASTER` e clicar nele inverte os papéis. Mexer no fader do escravo solta o SYNC; mexer no fader do master atualiza o escravo em tempo real. Enquanto os dois tocam, o tick corrige deriva de fase acima de ~15 ms. |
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

## Cookies (opcional, para contornar bloqueio do YouTube)

Quando o IP é desafiado com `Sign in to confirm you're not a bot`, o gUn aceita cookies de uma conta YouTube logada sem precisar reiniciar o servidor:

| Configuração | Uso |
|---|---|
| `GUN_COOKIES=/caminho/cookies.txt` | Arquivo em formato Netscape; lido a cada resolução e enviado no header `Cookie` do player InnerTube e ao fallback `yt-dlp` |
| `%APPDATA%\gUn\cookies.txt` | Arquivo gerenciado pelo botão **Conta** do app desktop (importação pelo modal). Tem prioridade sobre `~/.config/gun` no Windows. |
| `~/.config/gun/cookies.txt` | Mesmo arquivo, caminho padrão quando `GUN_COOKIES` não está definido |
| `GUN_COOKIES_FROM_BROWSER=chrome:Default` | Opcional, só para o fallback `yt-dlp` (ex.: `chrome`, `firefox`, `chrome:Profile 2`) |

- O arquivo **não é alterado**: o fallback copia os cookies para `/tmp/gun-ytdlp-cookies.txt` a cada tentativa e executa `yt-dlp --cookies /tmp/gun-ytdlp-cookies.txt`, porque o `yt-dlp` reescreve o cookie jar ao finalizar.
- O parser envia apenas cookies de domínios `youtube.com` e `google.com`; linhas `#HttpOnly_` são aceitas.
- Para exportar do navegador: extensão "Get cookies.txt LOCALLY" (com a aba `music.youtube.com` aberta e logada), ou `yt-dlp --cookies-from-browser chrome --cookies cookies.txt --skip-download "<url>"` em uma máquina onde o navegador esteja logado.
- O caminho direto (InnerTube) continua priorizado; se o arquivo existir mas for rejeitado, o fallback `yt-dlp` tenta resolver com os mesmos cookies. Sem arquivo, o gUn usa o caminho anônimo normal.
- No **app desktop**, o botão de conta (ícone de usuário na topbar) abre o modal para importar o arquivo: o backend valida linhas Netscape de domínios `youtube.com`/`google.com`, grava de forma atômica em `%APPDATA%\gUn\cookies.txt` e invalida o cache de URLs/visitor; **Testar conexão** resolve uma faixa de teste com os cookies atuais e **Desconectar** remove o arquivo gerenciado. Se `GUN_COOKIES` estiver definido no ambiente, a importação/remoção pelo modal fica bloqueada (o arquivo é gerenciado por você). No servidor Ship web o botão existe mas o gerenciamento fica indisponível (modo anônimo).
- Os botões **Importar do Chrome / Edge / Firefox** chamam `yt-dlp` para ler o cookie jar local do navegador (mesmo mecanismo do `--cookies-from-browser`), filtram apenas domínios `youtube.com`/`google.com` e gravam em `%APPDATA%\gUn\cookies.txt` sem depender de exportação manual. **Limitações:** o navegador precisa estar fechado se o banco de cookies estiver bloqueado; versões atuais de Chrome/Edge no Windows podem usar criptografia App-Bound (cookies `v20`), que não pode ser lida por ferramentas externas — nesse caso o modal mostra um erro explicativo e você deve exportar `cookies.txt` ou usar o Firefox. O `GUN_COOKIES` no ambiente continua tendo prioridade e bloqueando a importação automática.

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
| `GET /api/account/status` | **Desktop:** modo da conta (`anonymous`/`cookies`), contagem de cookies válidos, origem e caminho local (sem expor valores) |
| `POST /api/account/cookies` | **Desktop:** importa `{cookies: "<texto Netscape>"}`; aceita só `youtube.com`/`google.com`, até 2 MB, grava atômico em `%APPDATA%\gUn\cookies.txt` |
| `POST /api/account/import-browser` | **Desktop:** importa cookies locais do navegador `{browser: "chrome" \| "edge" \| "firefox" \| "chromium" \| "brave" \| "opera" \| "vivaldi" \| "auto"}` via `yt_dlp.cookies` e grava no mesmo arquivo |
| `POST /api/account/test` | **Desktop:** resolve uma faixa de teste para validar a conexão/cookies atuais (`{ok, source, cookies}`) |
| `POST /api/account/disconnect` | **Desktop:** remove o arquivo gerenciado de cookies; recusa se `GUN_COOKIES` estiver definido |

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

- Uso pessoal/local, um único usuário; login é apenas por **cookies.txt local** no app desktop (modal de Conta), sem login Google/OAuth/senha, sem playlists próprias ou biblioteca no servidor. No Ship web o modal informa que o gerenciamento está indisponível e mantém o modo anônimo (cookies por `GUN_COOKIES` continuam suportados).
- Sets, A SEGUIR, favoritos e recentes são locais do navegador; não sincronizam entre máquinas.
- Os cookies importados pelo desktop ficam em `%APPDATA%\gUn\cookies.txt` (somente `youtube.com`/`google.com`); quem tiver acesso ao seu usuário Windows pode lê-los. Use **Desconectar** ao terminar em máquina compartilhada.
- **Master Output** colorido por deck usa os analisadores de A/B **antes do merger** (pós-EQ do deck, fader e crossfader), com escala compartilhada; o `masterAnalyser` continua a única fonte do dB/ nível total. O EQ master fica depois dos taps, então as camadas A/B refletem o áudio antes do EQ master (o total em dB reflete o EQ master). Os traços do `SCOPE` de A/B vêm de analisadores independentes e não são alinhados em fase; cancelamentos entre decks só aparecem no dB/forma de onda do master. Não há tentativa de separar A/B a partir do sinal somado (matematicamente subdeterminado). A cor por deck no master é uma extensão própria do gUn — Serato/rekordbox/Traktor/VirtualDJ/Mixxx usam waveform por frequência ou cor de deck nos decks e level meter no master.
- Sem paginação além do lote que o YouTube Music fornece (top músicas 100, discografia 56 álbuns/27 singles, buscadores ~20 itens).
- A aba **EPs** enviesa a consulta com `" ep"` e mantém só subtipo `EP`; resultados podem incluir karaokês/epônimos devolvidos pelo YouTube Music.
- Thumbnails passam pelo backend (custo de latência extra para 84+ imagens por página de artista; carregamento é lazy e em cache por 1 dia no navegador).
- O áudio trafega pelo backend Ship (proxy) para o Web Audio API; cada range é limitado a 256 KB.
- Mixer sem efeitos além do EQ (sem delay/reverb/flanger).
- PFL manda o áudio bruto do deck (pré-fader/pré-EQ) para a saída FONE; a sincronização do `cueAudio` busca acompanhar o deck principal (correções de posição em saltos > 120 ms). `PFL DLY` é um atraso manual (0 por padrão); `AUTO` usa a latência reportada pelo navegador (não faz loopback físico nem mede o atraso acústico/DAC real), e `TESTE` serve para conferir/ajustar de ouvido.
- A waveform dos decks usa análise real do áudio em janela de 8 s; a grade de beats assume compasso 4/4 (não há detecção de downbeat) e a posição do primeiro beat é uma estimativa por energia do onset. O **MASTER OUTPUT** usa o sinal real dos `AnalyserNode`s de A/B (HEAT/FFT/SCOPE) e do master para o dB total.
- A análise baixa o arquivo de áudio inteiro do proxy; faixas longas ou CDN lento atrasam a exibição do BPM/waveform (a reprodução não espera pela análise). Ainda não há detecção de tonalidade, waveform variável/zoom configurável ou scratch com som (o arrasto do platter/waveform faz seek). O SYNC usa BPM/fase da análise estimada (sem detecção de downbeat) e aceita apenas a diferença que cabe no fader de ±8%.
- Tempo/pitch altera `playbackRate` (sem time-stretch/keylock de qualidade DJ).
- A versão do cliente InnerTube usada está fixa em `Search.search_context` (`clientVersion`); se o YouTube mudar, atualize.
