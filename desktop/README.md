# gUn Desktop (Windows)

Aplicativo desktop nativo para Windows baseado em WebView2 (via `pywebview`) +
backend Python que porta a API do app Ship (`apps/gUn/g-un.sexp`).
A interface é o mesmo `index.html` autocontido do app Ship, servido em
`127.0.0.1` por uma porta livre.

## Rodar em desenvolvimento

Requer Python 3.10+ no Windows (testado com Python 3.14) e o runtime
Microsoft Edge WebView2 (já presente no Windows 10/11 com Edge atualizado).

```powershell
cd desktop
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe desktop_app.py
```

- Abre a janela nativa `gUn — DJ Console`.
- `--no-window --port 8787` sobe só o backend HTTP para testar no navegador.
- `--debug` liga logs do backend e devtools do WebView2.
- O backend usa `C:\Users\<você>\AppData\Local\gUn\webview` como
  `storage_path`, portanto favoritos, recentes e cache de URLs persistem entre
  execuções.

## Gerar o executável (`gUn.exe`)

```powershell
cd desktop
.\build.ps1
```

O build usa PyInstaller (`--onefile --windowed`) e gera
`desktop\dist\gUn.exe` (~21 MB) com Python, `webview`, `requests`, `yt-dlp` e o
`web/index.html` embutidos. O `.exe` não precisa de Python instalado; precisa
do WebView2 Runtime e de acesso à rede.

## Instaladores (Inno Setup e WiX MSI)

Requer `ISCC.exe` (Inno Setup 6) e `wix.exe` (WiX Toolset v6) no PATH. O
script gera os dois formatos a partir do `dist\gUn.exe`:

```powershell
cd desktop
.\build_installers.ps1
```

Saídas em `desktop\dist\installers\`:

- `gUnSetup-1.3.0.exe` — instalador Inno Setup, por usuário (sem admin), com
  o **ícone cinza do instalador** (`installer/assets/icon.ico`), instala em
  `%LOCALAPPDATA%\Programs\gUn`, cria atalhos no Desktop e no Menu Iniciar
  (ícone escuro original do app) e registra desinstalador.
- `gUn-1.3.0.msi` — pacote Windows Installer x64 `perUser` via WiX, mesma
  pasta de instalação e atalhos (ícone escuro), `MajorUpgrade` com upgrade de
  mesma versão; `ARPPRODUCTICON` usa o ícone cinza (`InstallerIcon.ico`).
  Tem wizard em português (`WixUI_InstallDir`): boas-vindas, aviso/licença,
  pasta de destino, pronto e tela final **“Concluído”** com o checkbox
  **“Iniciar gUn”** marcado que abre o app ao clicar em **Concluir**.
- O ícone do **arquivo** `.msi` no Explorer não é controlável pelo pacote
  (Windows mostra o ícone genérico de MSI); o Inno setup EXE carrega o cinza
  embutido, e o ARP/desinstalador do MSI também usa o cinza.

Ambos preservam `%LOCALAPPDATA%\gUn\webview` (favoritos/cache) ao desinstalar
e podem ser instalados silenciosamente:

```powershell
.\dist\installers\gUnSetup-1.3.0.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
msiexec /i .\dist\installers\gUn-1.3.0.msi /qn
```

São alternativas para o mesmo app: não instale os dois ao mesmo tempo (ambos
usam o mesmo diretório e os mesmos atalhos). Ao subir a versão, atualize
`installer\inno\gUn.iss`, `installer\wix\gUn.wxs` e `build_installers.ps1`.

## Cookies / login do YouTube Music (opcional)

Mesma semântica do backend Ship, adaptada para Windows:

1. `GUN_COOKIES=C:\caminho\cookies.txt` (Netscape); ou
2. `%APPDATA%\gUn\cookies.txt`; ou
3. `%USERPROFILE%\.config\gun\cookies.txt`.
4. `GUN_COOKIES_FROM_BROWSER=chrome:Default` (ou `firefox`, etc.) para o
   fallback `yt-dlp`.

`GUN_RESOLVER=ytdlp` força a resolução pelo fallback `yt-dlp` (útil para
diagnóstico; o padrão tenta InnerTube primeiro).

Na janela do app, o botão de **Conta** (ícone de usuário na topbar) abre o modal
de cookies locais:

- **Importar cookies.txt** — lê no frontend e envia `POST /api/account/cookies`
  (`{cookies: "<Netscape>"}`, até 2 MB). O backend aceita apenas linhas de
  `youtube.com`/`google.com`, descarta o resto e grava de forma atômica em
  `%APPDATA%\gUn\cookies.txt`; depois invalida caches locais de URL/visitor.
- **Testar conexão** — `POST /api/account/test` resolve a faixa de teste via
  InnerTube/yt-dlp com os cookies atuais e devolve `{ok, source, cookies}`.
- **Desconectar** — `POST /api/account/disconnect` remove o arquivo gerenciado.
  Se `GUN_COOKIES` estiver definido no ambiente, importação e remoção pelo modal
  ficam bloqueadas (o ambiente controla o arquivo).
- Status em `GET /api/account/status`: modo (`anonymous`/`cookies`), contagem de
  cookies válidos, origem (`file`/`env`) e caminho local — nunca os valores dos
  cookies. O fallback `GUN_COOKIES_FROM_BROWSER` continua disponível pelo
  ambiente, não pelo modal.

O modo anônimo continua sendo o padrão e funciona sem login em qualquer PC/rede
que alcance o YouTube; cookies são necessários só se o IP for desafiado
(`Sign in to confirm you're not a bot`) ou para conteúdo que exija conta.

## Estrutura

- `backend.py` — port fiel da API Ship: busca InnerTube (`WEB_REMIX`), biblioteca
  e browse (artista/álbum/playlist), resolução de áudio (`VISIONOS` +
  fallback `yt-dlp`), proxy `/api/audio` com `Range` limitado a 256 KB e proxy
  de thumbnails.
- `desktop_app.py` — sobe o servidor em `127.0.0.1` (porta livre por padrão) e
  abre a janela WebView2.
- `web/index.html` — UI com o redesign v2 (controladora, sidebar, A SEGUIR/sets,
  Master Output STFT/FFT/SCOPE com cores por deck — HEAT A vermelho/B aço com
  blend screen, FFT espelhado e SCOPE sobreposto — e mini-player duplo), waveform
  real com grade de beats, BPM analisado em Web Worker (cache IndexedDB
  `gun.analysis`), tempo fader ±8% e beat sync `SYNC`/`MASTER` (BPM + fase),
  mantida em sincronia com `Page.html` do app Ship. Se a UI mudar, sincronize
  este arquivo novamente.
- `web/brand-gun.png` e `web/brand-wm.png` — logo e wordmark da topbar (servidos
  em `/brand-gun.png` e `/brand-wm.png` pelo backend desktop).
- `requirements.txt` — dependências de runtime.
- `build.ps1` — build PyInstaller para Windows x64.
- `build_installers.ps1` — compila `gUnSetup-1.3.0.exe` (Inno) e `gUn-1.3.0.msi` (WiX); instala as extensões WiX UI/Util em `~/.wix` se faltarem.
- `installer\inno\gUn.iss` e `installer\wix\gUn.wxs` — definições dos instaladores; `installer\wix\license.rtf` é o aviso/licença exibido no wizard do MSI.
- `assets/icon.svg`, `assets/icon.png`, `assets/icon.ico` — ícone do app: uma
  Desert Eagle enferrujada em SVG vetorial (design gerado pelo subagente agy
  Helium), com PNG 512 px e ICO multi-tamanho (16–256 px); `web/icon.png` e
  `web/favicon.ico` são as cópias servidas como favicon.
- `installer/assets/icon.svg`, `icon.png`, `icon.ico` — variante do ícone com
  fundo cinza metálico para diferenciar os instaladores do `gUn.exe`/atalhos
  (usada pelo setup Inno e pelo `ARPPRODUCTICON` do MSI).

## Limitações conhecidas

- O port Windows mantém as mesmas limitações do app Ship (ver README raiz):
  uso pessoal, sem paginação além do lote do YouTube Music, proxy de áudio em
  256 KB por range, sem efeitos além de EQ, PFL pré-fader etc.
- `navigator.mediaDevices.enumerateDevices()` / `setSinkId()` dependem do
  WebView2; o botão **HABILITAR** em `SAÍDAS` pede permissão para listar as
  saídas. Teste de duas saídas físicas precisa ser validado na máquina alvo.
- `GUN_COOKIES` com cookies de conta pode ser necessário se o IP for desafiado
  pelo YouTube (`Sign in to confirm you're not a bot`).
