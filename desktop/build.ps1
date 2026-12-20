$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$repoRoot = Split-Path $PSScriptRoot -Parent
$versionFile = Join-Path $repoRoot "VERSION"
if (-not (Test-Path $versionFile)) {
    throw "VERSION não encontrado em $versionFile"
}
$version = (Get-Content $versionFile -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "VERSION inválido: '$version' (esperado X.Y.Z)"
}

if (-not (Test-Path ".venv\Scripts\python.exe")) {
    python -m venv .venv
}
.venv\Scripts\python.exe -m pip install --upgrade pip | Out-Null
.venv\Scripts\python.exe -m pip install -r requirements.txt pyinstaller | Out-Null

if (Test-Path "dist") { Remove-Item -Recurse -Force "dist" }
if (Test-Path "build") { Remove-Item -Recurse -Force "build" }
if (Test-Path "gUn.spec") { Remove-Item -Force "gUn.spec" }

.venv\Scripts\pyinstaller.exe `
    --noconfirm --clean --windowed --onefile --name gUn `
    --icon assets\icon.ico `
    --paths . --add-data "web;web" --add-data "..\VERSION;." --collect-all webview `
    --distpath dist --workpath build --specpath . `
    desktop_app.py

$exe = Join-Path $PSScriptRoot "dist\gUn.exe"
if (-not (Test-Path $exe)) {
    throw "Falha: $exe não foi gerado"
}

. (Join-Path $PSScriptRoot "sign.ps1")
Invoke-GunSign -Path $exe | Out-Null

Write-Host "Built: $exe (v$version)"
