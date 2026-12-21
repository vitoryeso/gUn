# Atualiza a instalacao local do gUn a partir de desktop\dist\gUn.exe.
# Uso:
#   .\tools\update_local.ps1
#   .\tools\update_local.ps1 -Build
#   .\tools\update_local.ps1 -NoRestart
#   .\tools\update_local.ps1 -Source C:\caminho\gUn.exe

[CmdletBinding()]
param(
    [switch]$Build,
    [switch]$NoRestart,
    [string]$Source = "",
    [string]$InstallDir = "",
    [string]$DesktopExe = "",
    [string]$BackupDir = "",
    [string]$AppArgs = ""
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$VersionFile = Join-Path $RepoRoot "VERSION"

if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\gUn"
}
if ([string]::IsNullOrWhiteSpace($DesktopExe)) {
    $DesktopExe = Join-Path ([Environment]::GetFolderPath("Desktop")) "gUn.exe"
}
if ([string]::IsNullOrWhiteSpace($BackupDir)) {
    $BackupDir = Join-Path $env:LOCALAPPDATA "gUn\updates"
}
if ([string]::IsNullOrWhiteSpace($Source)) {
    $Source = Join-Path $RepoRoot "desktop\dist\gUn.exe"
}

$Target = Join-Path $InstallDir "gUn.exe"
$Target = [System.IO.Path]::GetFullPath($Target)
$Source = [System.IO.Path]::GetFullPath($Source)
$DesktopExe = [System.IO.Path]::GetFullPath($DesktopExe)
$BackupDir = [System.IO.Path]::GetFullPath($BackupDir)

function Get-Sha256([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            return ([BitConverter]::ToString($sha.ComputeHash($stream)).Replace("-", "").ToLowerInvariant())
        } finally {
            $stream.Dispose()
        }
    } finally {
        $sha.Dispose()
    }
}

function Stop-GunProcesses {
    $procs = @(Get-Process -Name "gUn" -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { return 0 }
    Write-Host "[update-local] encerrando $($procs.Count) processo(s) gUn..."
    foreach ($proc in $procs) {
        try {
            if ($proc.MainWindowHandle -ne 0) { [void]$proc.CloseMainWindow() }
        } catch { }
    }
    $deadline = (Get-Date).AddSeconds(5)
    while ((Get-Date) -lt $deadline) {
        $alive = @($procs | Where-Object {
            try { -not $_.HasExited } catch { $false }
        })
        if ($alive.Count -eq 0) { break }
        Start-Sleep -Milliseconds 200
    }
    foreach ($proc in $procs) {
        try {
            if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
        } catch { }
    }
    Start-Sleep -Milliseconds 300
    $left = @(Get-Process -Name "gUn" -ErrorAction SilentlyContinue)
    if ($left.Count -gt 0) {
        throw "Nao foi possivel encerrar todos os processos gUn (restam $($left.Count))."
    }
    return $procs.Count
}

function Install-FileAtomic([string]$Staged, [string]$Destination) {
    if (-not (Test-Path -LiteralPath $Destination)) {
        [System.IO.File]::Move($Staged, $Destination)
        return
    }
    $old = $Destination + ".old." + [Guid]::NewGuid().ToString("N")
    [System.IO.File]::Move($Destination, $old)
    try {
        [System.IO.File]::Move($Staged, $Destination)
    } catch {
        if (-not (Test-Path -LiteralPath $Destination) -and (Test-Path -LiteralPath $old)) {
            [System.IO.File]::Move($old, $Destination)
        }
        throw
    }
    Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
}

function Start-GunApp([string]$Exe, [string]$Arguments) {
    if ([string]::IsNullOrWhiteSpace($Arguments)) {
        return Start-Process -FilePath $Exe -PassThru
    }
    return Start-Process -FilePath $Exe -ArgumentList $Arguments -PassThru
}

function Test-Started([System.Diagnostics.Process]$Process) {
    Start-Sleep -Milliseconds 1200
    $Process.Refresh()
    if ($Process.HasExited) {
        throw "gUn encerrou logo apos iniciar (exit code $($Process.ExitCode))."
    }
}

$wasRunning = $false
$stopped = $false
$targetExisted = $false
$desktopExisted = $false
$targetChanged = $false
$desktopChanged = $false
$targetTemp = $null
$desktopTemp = $null
$backupTarget = Join-Path (Join-Path $BackupDir "previous") "gUn.exe"
$backupDesktop = Join-Path (Join-Path $BackupDir "previous") "desktop-gUn.exe"

try {
    if ($Source -eq $Target) {
        throw "Source e destino sao o mesmo arquivo: $Source"
    }

    $repoVersion = ""
    if (Test-Path -LiteralPath $VersionFile) {
        $repoVersion = (Get-Content -LiteralPath $VersionFile -Raw).Trim()
    }

    if ($Build) {
        $wasRunning = @(Get-Process -Name "gUn" -ErrorAction SilentlyContinue).Count -gt 0
        Stop-GunProcesses | Out-Null
        $stopped = $true
        Write-Host "[update-local] rodando desktop\build.ps1..."
        $buildScript = Join-Path $RepoRoot "desktop\build.ps1"
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $buildScript
        if ($LASTEXITCODE -ne 0) {
            throw "build.ps1 falhou (exit $LASTEXITCODE)."
        }
    }

    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        throw "Fonte nao encontrada: $Source"
    }
    if ((Get-Item -LiteralPath $Source).Length -le 0) {
        throw "Fonte vazia: $Source"
    }

    $sourceHash = Get-Sha256 $Source
    Write-Host "[update-local] fonte: $Source"
    if ($repoVersion) { Write-Host "[update-local] versao do repo: $repoVersion" }
    Write-Host "[update-local] sha256 fonte: $sourceHash"
    Write-Host "[update-local] destino: $Target"

    if (-not $Build) {
        $wasRunning = @(Get-Process -Name "gUn" -ErrorAction SilentlyContinue).Count -gt 0
        Stop-GunProcesses | Out-Null
        $stopped = $true
    }

    if (-not (Test-Path -LiteralPath $InstallDir -PathType Container)) {
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    }
    $targetExisted = Test-Path -LiteralPath $Target -PathType Leaf
    $desktopExisted = (-not [string]::IsNullOrWhiteSpace($DesktopExe)) -and (Test-Path -LiteralPath $DesktopExe -PathType Leaf)
    if (-not $desktopExisted) {
        Write-Host "[update-local] copia do Desktop nao encontrada; ignorando."
    }

    $backupDirFull = Split-Path -Parent $backupTarget
    New-Item -ItemType Directory -Force -Path $backupDirFull | Out-Null

    if ($targetExisted) {
        Copy-Item -LiteralPath $Target -Destination $backupTarget -Force
        $backupInfo = [ordered]@{
            replaced_at = (Get-Date).ToString("o")
            source = $Source
            source_sha256 = $sourceHash
            previous_sha256 = (Get-Sha256 $backupTarget)
            previous_size = (Get-Item -LiteralPath $backupTarget).Length
            repo_version = $repoVersion
        }
        $backupInfo | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backupDirFull "previous.json") -Encoding UTF8
        Write-Host "[update-local] backup instalado: $backupTarget"
    }
    if ($desktopExisted) {
        Copy-Item -LiteralPath $DesktopExe -Destination $backupDesktop -Force
    }

    $targetTemp = Join-Path $InstallDir (".gUn.exe." + [Guid]::NewGuid().ToString("N") + ".tmp")
    Copy-Item -LiteralPath $Source -Destination $targetTemp -Force
    if ($desktopExisted) {
        $desktopDir = Split-Path -Parent $DesktopExe
        $desktopTemp = Join-Path $desktopDir (".gUn.exe." + [Guid]::NewGuid().ToString("N") + ".tmp")
        Copy-Item -LiteralPath $Source -Destination $desktopTemp -Force
    }

    Install-FileAtomic $targetTemp $Target
    $targetTemp = $null
    $targetChanged = $true
    Write-Host "[update-local] gUn instalado atualizado."

    if ($desktopExisted) {
        Install-FileAtomic $desktopTemp $DesktopExe
        $desktopTemp = $null
        $desktopChanged = $true
        Write-Host "[update-local] copia do Desktop atualizada."
    }

    $targetHash = Get-Sha256 $Target
    if ($targetHash -ne $sourceHash) {
        throw "SHA-256 do instalado nao confere com a fonte."
    }
    if ($desktopExisted) {
        $desktopHash = Get-Sha256 $DesktopExe
        if ($desktopHash -ne $sourceHash) {
            throw "SHA-256 da copia do Desktop nao confere com a fonte."
        }
    }
    Write-Host "[update-local] sha256 instalado: $targetHash"

    if ($NoRestart) {
        Write-Host "[update-local] concluido (-NoRestart)."
    } else {
        $proc = Start-GunApp $Target $AppArgs
        Test-Started $proc
        Write-Host "[update-local] gUn relancado (PID $($proc.Id))."
        Write-Host "[update-local] concluido."
    }
    exit 0
} catch {
    $message = $_.Exception.Message
    Write-Host "[update-local] ERRO: $message"

    try {
        if ($desktopChanged -and $desktopExisted -and (Test-Path -LiteralPath $backupDesktop)) {
            Copy-Item -LiteralPath $backupDesktop -Destination $DesktopExe -Force
            Write-Host "[update-local] copia do Desktop restaurada do backup."
        }
        if ($targetChanged) {
            if ($targetExisted -and (Test-Path -LiteralPath $backupTarget)) {
                Copy-Item -LiteralPath $backupTarget -Destination $Target -Force
                Write-Host "[update-local] gUn instalado restaurado do backup."
            } elseif (-not $targetExisted -and (Test-Path -LiteralPath $Target)) {
                Remove-Item -LiteralPath $Target -Force
                Write-Host "[update-local] instalado removido (nao existia antes)."
            }
        }
        if ($stopped -and $wasRunning -and -not $NoRestart -and (Test-Path -LiteralPath $Target)) {
            $old = Start-Process -FilePath $Target -PassThru
            Write-Host "[update-local] versao anterior relancada (PID $($old.Id))."
        }
    } catch {
        Write-Host "[update-local] falha ao restaurar backup: $($_.Exception.Message)"
    }

    if ($targetTemp -and (Test-Path -LiteralPath $targetTemp)) { Remove-Item -LiteralPath $targetTemp -Force -ErrorAction SilentlyContinue }
    if ($desktopTemp -and (Test-Path -LiteralPath $desktopTemp)) { Remove-Item -LiteralPath $desktopTemp -Force -ErrorAction SilentlyContinue }
    exit 1
}
