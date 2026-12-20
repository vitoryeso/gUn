# Optional Windows code signing for gUn artifacts.
# Dot-source this file from build.ps1 / build_installers.ps1.
#
# Activate by setting:
#   $env:GUN_CERT_PFX      = "C:\certs\gun.pfx"
#   $env:GUN_CERT_PASSWORD = "senha-do-pfx"
#   $env:GUN_TIMESTAMP_URL = "http://timestamp.digicert.com"  # opcional
# Without GUN_CERT_PFX + GUN_CERT_PASSWORD every build continues unsigned.

function Find-GunSigntool {
    $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $roots = @(
        (Join-Path ${env:ProgramFiles(x86)} "Windows Kits\10\bin"),
        (Join-Path $env:ProgramFiles "Windows Kits\10\bin")
    ) | Where-Object { $_ -and (Test-Path $_) }
    foreach ($root in $roots) {
        $found = Get-ChildItem $root -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
            Sort-Object FullName -Descending |
            Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    return $null
}

function Invoke-GunSign {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path $Path)) {
        throw "Arquivo para assinar não encontrado: $Path"
    }
    $pfx = $env:GUN_CERT_PFX
    $password = $env:GUN_CERT_PASSWORD
    if ([string]::IsNullOrWhiteSpace($pfx) -or [string]::IsNullOrWhiteSpace($password)) {
        Write-Warning "Assinatura ignorada para $([IO.Path]::GetFileName($Path)): defina GUN_CERT_PFX e GUN_CERT_PASSWORD para assinar."
        return $false
    }
    if (-not (Test-Path $pfx)) {
        throw "GUN_CERT_PFX não encontrado: $pfx"
    }
    $signtool = Find-GunSigntool
    if (-not $signtool) {
        throw "signtool.exe não encontrado (instale o Windows SDK) para assinar $Path"
    }
    $timestamp = $env:GUN_TIMESTAMP_URL
    if ([string]::IsNullOrWhiteSpace($timestamp)) {
        $timestamp = "http://timestamp.digicert.com"
    }
    Write-Host "Assinando: $Path"
    & $signtool sign /fd SHA256 /f $pfx /p $password /tr $timestamp /td SHA256 $Path
    if ($LASTEXITCODE -ne 0) {
        throw "signtool sign falhou (exit $LASTEXITCODE) em $Path"
    }
    & $signtool verify /pa $Path
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "signtool verify retornou $LASTEXITCODE em $([IO.Path]::GetFileName($Path)) (certificado pode não estar na cadeia de confiança local)."
    }
    return $true
}
