$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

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
    --paths . --add-data "web;web" --collect-all webview `
    --distpath dist --workpath build --specpath . `
    desktop_app.py

Write-Host "Built: $PSScriptRoot\dist\gUn.exe"
