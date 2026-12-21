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
- `--lan` escuta em `0.0.0.0` e protege todas as rotas com token (`?t=<token>` ou cookie `gun_lan`); use `--token` ou `GUN_LAN_TOKEN` para fixar o token (sem isso é gerado e impresso no console). Libere a porta 8787 no firewall só na rede confiável; o tráfego não tem TLS.
- `GUN_UPDATE_CHECK=0` desliga a consulta a `GET /api/update` (cache ~6 h em `%LOCALAPPDATA%\gUn\update_cache.json`).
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

- `gUnSetup-1.6.0.exe` — instalador Inno Setup, por usuário (sem admin), com
  o **ícone cinza do instalador** (`installer/assets/icon.ico`), instala em
  `%LOCALAPPDATA%\Programs\gUn`, cria atalhos no Desktop e no Menu Iniciar
  (ícone escuro original do app) e registra desinstalador.
- `gUn-1.6.0.msi` — pacote Windows Installer x64 `perUser` via WiX, mesma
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
.\dist\installers\gUnSetup-1.6.0.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
msiexec /i .\dist\installers\gUn-1.6.0.msi /qn
```

São alternativas para o mesmo app: não instale os dois ao mesmo tempo (ambos
usam o mesmo diretório e os mesmos atalhos). A versão fica em `VERSION` na raiz
do repositório e é lida por `build.ps1`/`build_installers.ps1`; para mudar a
versão rode `python tools\bump_version.py --set X.Y.Z` (atualiza `gUn.iss` e
`gUn.wxs` e é validado por `--check` no CI).

### Assinatura de código (opcional, Windows)

O build padrão funciona sem certificado. Para assinar `gUn.exe`, o setup Inno
e o MSI com `signtool.exe` (Windows SDK), defina antes de rodar os scripts:

```powershell
$env:GUN_CERT_PFX = "C:\certs\gUn-codesign.pfx"
$env:GUN_CERT_PASSWORD = "senha-do-pfx"
# opcional (padrão: http://timestamp.digicert.com)
$env:GUN_TIMESTAMP_URL = "http://timestamp.digicert.com"
.\build.ps1
.\build_installers.ps1
```

`build.ps1` assina `dist\gUn.exe`; `build_installers.ps1` assina o `.exe` e o
`.msi` (o `signtool.exe` é procurado no `PATH` e no Windows Kits 10). Sem
`GUN_CERT_PFX` + `GUN_CERT_PASSWORD` os scripts seguem normalmente e imprimem
um aviso de que a assinatura foi ignorada.

Impacto no SmartScreen: um certificado de validação estendida (EV) ou um
certificado OV com reputação acumulada reduz muito o aviso “Windows protegeu
seu PC” (o SmartScreen aprende com o histórico de downloads). Certificados
self-signed servem só para teste local e não removem o aviso em outras
máquinas. O certificado deve ser emitido por uma CA confiável (DigiCert,
Sectigo, SSL.com etc.); o repositório não inclui nenhum certificado.

## Conta Google / playlists (OAuth 2.0)

O modal **Conta Google / YouTube Music** (ícone de usuário na topbar) faz login
oficial via OAuth 2.0 e lista suas playlists do YouTube Music com a YouTube Data
API v3:

1. Habilite a **YouTube Data API v3** no Google Cloud Console.
2. Crie um OAuth client ID **Desktop app**, baixe o JSON e salve como
   `%APPDATA%\gUn\google_client.json` (ou `~/.config/gun/google_client.json`),
   ou defina `GUN_GOOGLE_CLIENT_ID` e `GUN_GOOGLE_CLIENT_SECRET` no ambiente.
   Sem isso o backend usa o placeholder `COLE_SEU_CLIENT_ID.apps.googleusercontent.com`
   e o modal mostra **Login Google não configurado**.
3. Em Testing no OAuth consent screen, adicione os e-mails como test users (até
   100). Para distribuição pública, o app precisa de verificação do Google para
   o escopo `youtube.readonly`.
4. **Entrar com Google** chama `POST /api/account/login`: o backend abre um
   callback local `http://127.0.0.1:<porta>/oauth/callback`, gera PKCE S256 e
   abre `accounts.google.com` no navegador padrão. Após o consentimento, troca o
   code por tokens (incluindo refresh) e guarda em
   `%APPDATA%\gUn\oauth_token.json` (permissão restrita; nunca expõe tokens).
5. Com a conta conectada, a aba **Playlists** (busca vazia) chama
   `GET /api/account/playlists` (`playlists.list?mine=true`) e abre cada playlist
   em `GET /api/account/playlists/{id}` (`playlistItems.list` + `videos.list`
   para duração). O áudio continua no resolvedor InnerTube/`yt-dlp` — a Data API
   não entrega streams.
6. **Sair da conta Google** chama `POST /api/account/logout` e remove o token
   local. O modo anônimo continua funcionando em qualquer PC/rede que alcance o
   YouTube.

`GUN_RESOLVER=ytdlp` força o fallback `yt-dlp` (diagnóstico). Cookies de ambiente
seguem opcionais só para o resolvedor, sem UI: `GUN_COOKIES=C:\...\cookies.txt`
(Netscape) e `GUN_COOKIES_FROM_BROWSER=chrome:Default` (ou `firefox`, etc.).

## Estrutura

- `backend.py` — port fiel da API Ship: busca InnerTube (`WEB_REMIX`), biblioteca
  e browse (artista/álbum/playlist), resolução de áudio (`VISIONOS` +
  fallback `yt-dlp`), proxy `/api/audio` com `Range` limitado a 256 KB e proxy
  de thumbnails.
- `desktop_app.py` — sobe o servidor em `127.0.0.1` (porta livre por padrão; `--lan` muda para `0.0.0.0` com token) e
  abre a janela WebView2.
- `web/index.html` — UI com o redesign v2 (controladora, sidebar, A SEGUIR/sets,
  Master Output STFT/FFT/SCOPE com cores por deck — HEAT A vermelho/B aço com
  blend screen, FFT espelhado e SCOPE sobreposto — e mini-player duplo), waveform
  real com grade de beats, BPM analisado em Web Worker (cache IndexedDB
  `gun.analysis`), tempo fader com faixas ±8/16/50% e beat sync `SYNC`/`MASTER`
  (BPM + fase, com faixa ampliada automaticamente até ±50%),
  mantida em sincronia com `Page.html` do app Ship. Se a UI mudar, sincronize
  este arquivo novamente.
- `web/brand-gun.png` e `web/brand-wm.png` — logo e wordmark da topbar (servidos
  em `/brand-gun.png` e `/brand-wm.png` pelo backend desktop).
 - `requirements.txt` — dependências de runtime.
- `build.ps1` — build PyInstaller para Windows x64 (lê `VERSION` e embute no executável).
- `sign.ps1` — assinatura opcional via `signtool.exe` (`GUN_CERT_PFX`/`GUN_CERT_PASSWORD`).
- `build_installers.ps1` — compila `gUnSetup-1.6.0.exe` (Inno) e `gUn-1.6.0.msi` (WiX); instala as extensões WiX UI/Util em `~/.wix` se faltarem.
 - `installer\inno\gUn.iss` e `installer\wix\gUn.wxs` — definições dos instaladores; `installer\wix\license.rtf` contém o texto MIT exibido no wizard do MSI (o Inno usa a mesma licença MIT do `LICENSE`).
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
