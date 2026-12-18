$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$desktop = $PSScriptRoot
$dist = Join-Path $desktop "dist"
$out = Join-Path $dist "installers"
$exe = Join-Path $dist "gUn.exe"
$version = "1.0.0"

if (-not (Test-Path $exe)) {
    Write-Host "dist\gUn.exe não encontrado; rodando build.ps1..."
    & (Join-Path $desktop "build.ps1")
}

if (-not (Test-Path $exe)) {
    throw "Falha: não foi possível gerar $exe"
}

New-Item -ItemType Directory -Force $out | Out-Null

$isccCandidates = @(
    (Get-Command iscc.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
    (Join-Path $env:LOCALAPPDATA "Programs\Inno\ISCC.exe"),
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
    (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
    (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe")
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

if (-not $isccCandidates) {
    throw "ISCC.exe (Inno Setup 6) não encontrado. Instale com: winget install JRSoftware.InnoSetup"
}
$iscc = $isccCandidates

$wix = (Get-Command wix.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
if (-not $wix) {
    $wix = Join-Path $env:USERPROFILE ".dotnet\tools\wix.exe"
}
if (-not (Test-Path $wix)) {
    throw "wix.exe (WiX Toolset) não encontrado. Instale com: dotnet tool install --global wix"
}

Write-Host "Inno Setup: $iscc"
Write-Host "WiX:        $wix"
Write-Host "gUn.exe:    $exe"

Write-Host "`n[1/2] Gerando gUnSetup-$version.exe (Inno Setup)..."
& $iscc (Join-Path $desktop "installer\inno\gUn.iss")
if ($LASTEXITCODE -ne 0) { throw "Inno Setup falhou (exit $LASTEXITCODE)" }

Write-Host "`n[2/2] Gerando gUn-$version.msi (WiX)..."
$msi = Join-Path $out "gUn-$version.msi"
Push-Location (Join-Path $desktop "installer\wix")
try {
    & $wix build "gUn.wxs" -arch x64 -o $msi
    if ($LASTEXITCODE -ne 0) { throw "WiX falhou (exit $LASTEXITCODE)" }
} finally {
    Pop-Location
}

Write-Host "`nInstaladores gerados em $out :"
Get-ChildItem $out -Filter "gUn*" | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
