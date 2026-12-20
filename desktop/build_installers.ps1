$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$desktop = $PSScriptRoot
$repoRoot = Split-Path $desktop -Parent
$dist = Join-Path $desktop "dist"
$out = Join-Path $dist "installers"
$exe = Join-Path $dist "gUn.exe"

$versionFile = Join-Path $repoRoot "VERSION"
if (-not (Test-Path $versionFile)) {
    throw "VERSION não encontrado em $versionFile"
}
$version = (Get-Content $versionFile -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "VERSION inválido: '$version' (esperado X.Y.Z)"
}

$issPath = Join-Path $desktop "installer\inno\gUn.iss"
$wxsPath = Join-Path $desktop "installer\wix\gUn.wxs"
$issText = Get-Content $issPath -Raw
$wxsText = Get-Content $wxsPath -Raw
$escapedVersion = [regex]::Escape($version)
if ($issText -notmatch ('#define MyAppVersion "' + $escapedVersion + '"') -or
    $issText -notmatch ('VersionInfoVersion=' + $escapedVersion + '\.0')) {
    throw "gUn.iss está desatualizado (VERSION=$version). Rode: python tools/bump_version.py --set $version"
}
if ($wxsText -notmatch ('Version="' + $escapedVersion + '"')) {
    throw "gUn.wxs está desatualizado (VERSION=$version). Rode: python tools/bump_version.py --set $version"
}

if (-not (Test-Path $exe)) {
    Write-Host "dist\gUn.exe não encontrado; rodando build.ps1..."
    & (Join-Path $desktop "build.ps1")
}

if (-not (Test-Path $exe)) {
    throw "Falha: não foi possível gerar $exe"
}

. (Join-Path $desktop "sign.ps1")
Invoke-GunSign -Path $exe | Out-Null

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

Write-Host "Versão:     $version (VERSION)"
Write-Host "Inno Setup: $iscc"
Write-Host "WiX:        $wix"
Write-Host "gUn.exe:    $exe"

Write-Host "`n[1/2] Gerando gUnSetup-$version.exe (Inno Setup)..."
& $iscc $issPath
if ($LASTEXITCODE -ne 0) { throw "Inno Setup falhou (exit $LASTEXITCODE)" }
$setup = Join-Path $out "gUnSetup-$version.exe"
if (-not (Test-Path $setup)) { throw "Inno Setup não gerou $setup" }
Invoke-GunSign -Path $setup | Out-Null

Write-Host "`n[2/2] Gerando gUn-$version.msi (WiX)..."
$msi = Join-Path $out "gUn-$version.msi"
Push-Location (Join-Path $desktop "installer\wix")
try {
    $extensions = @(
        "WixToolset.UI.wixext",
        "WixToolset.Util.wixext"
    )
    $extArgs = @()
    foreach ($extId in $extensions) {
        $extVersion = "6.0.2"
        $extDll = Join-Path $env:USERPROFILE ".wix\extensions\$extId\$extVersion\wixext6\$extId.dll"
        if (-not (Test-Path $extDll)) {
            & $wix extension add -g "$extId/$extVersion" | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Falha ao obter extensão WiX $extId/$extVersion" }
        }
        if (-not (Test-Path $extDll)) { throw "Extensão WiX não encontrada: $extDll" }
        $extArgs += @("-ext", $extDll)
    }
    & $wix build "gUn.wxs" -arch x64 -culture pt-BR @extArgs -o $msi
    if ($LASTEXITCODE -ne 0) { throw "WiX falhou (exit $LASTEXITCODE)" }
} finally {
    Pop-Location
}
if (-not (Test-Path $msi)) { throw "WiX não gerou $msi" }
Invoke-GunSign -Path $msi | Out-Null

Write-Host "`nInstaladores gerados em $out :"
Get-ChildItem $out -Filter "gUn*" | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
