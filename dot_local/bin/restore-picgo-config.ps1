<#
.SYNOPSIS
    Restore ~/.picgo/config.json from self-hosted Vaultwarden via Bitwarden CLI (bw).
.DESCRIPTION
    Fetches the Secure Note "picgo-config.json" (Personal folder) from Vaultwarden,
    validates JSON syntax, writes UTF-8 (no BOM) to $HOME\.picgo\config.json,
    and restricts ACL to the current user.
.EXAMPLE
    restore-picgo-config.ps1
.EXAMPLE
    restore-picgo-config.ps1 -Force
#>
[CmdletBinding()]
param(
    [string]$NoteName = 'picgo-config.json',
    [string]$TargetPath = (Join-Path $HOME '.picgo\config.json'),
    [string]$Server = 'https://nodewarden.888521.top',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command bw -ErrorAction SilentlyContinue)) {
    throw "Bitwarden CLI ('bw') not found in PATH. Install via 'scoop install bitwarden-cli' or 'winget install Bitwarden.CLI'."
}

if ((Test-Path -LiteralPath $TargetPath) -and ((Get-Item -LiteralPath $TargetPath).Length -gt 0) -and (-not $Force)) {
    Write-Host "Target already exists: $TargetPath" -ForegroundColor Yellow
    Write-Host "Re-run with -Force to overwrite it from Vaultwarden." -ForegroundColor Yellow
    exit 0
}

$currentServer = ((bw config server --nointeraction 2>$null) | Out-String).Trim()
if ($currentServer -ne $Server) {
    Write-Host "Setting Bitwarden CLI server to $Server ..." -ForegroundColor Cyan
    bw config server $Server --nointeraction | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to set Bitwarden CLI server to $Server."
    }
}

$statusJson = (bw status --nointeraction 2>$null | Out-String).Trim()
$status = if ($statusJson) { $statusJson | ConvertFrom-Json } else { $null }

if (-not $status -or $status.status -eq 'unauthenticated') {
    Write-Host "Not logged in to Bitwarden CLI; launching 'bw login'..." -ForegroundColor Cyan
    bw login
    if ($LASTEXITCODE -ne 0) {
        throw "bw login failed."
    }
    $statusJson = (bw status --nointeraction 2>$null | Out-String).Trim()
    $status = if ($statusJson) { $statusJson | ConvertFrom-Json } else { $null }
}

$createdSession = $false
if (-not $env:BW_SESSION -or ($status -and $status.status -ne 'unlocked')) {
    Write-Host "Unlocking Bitwarden vault..." -ForegroundColor Cyan
    $session = (bw unlock --raw)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($session)) {
        throw "bw unlock failed."
    }
    $env:BW_SESSION = $session.Trim()
    $createdSession = $true
}

try {
    bw sync --nointeraction | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "bw sync failed."
    }

    $noteContent = (bw get notes $NoteName --nointeraction)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($noteContent | Out-String))) {
        throw "Secure Note '$NoteName' not found or empty in Vaultwarden."
    }

    $jsonText = ($noteContent -join "`n").Trim()
    try {
        $null = $jsonText | ConvertFrom-Json
    } catch {
        throw "Retrieved note '$NoteName' is not valid JSON: $($_.Exception.Message)"
    }

    $targetDir = Split-Path -Path $TargetPath -Parent
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

    # Write UTF-8 without BOM so Node.js / PicGo JSON.parse never chokes
    [System.IO.File]::WriteAllText($TargetPath, $jsonText + "`n", [System.Text.UTF8Encoding]::new($false))

    # Restrict ACL to current user only
    & icacls $TargetPath /inheritance:r /grant:r "${env:USERNAME}:(R,W)" | Out-Null

    Write-Host "Restored PicGo config to $TargetPath" -ForegroundColor Green
} finally {
    if ($createdSession) {
        bw lock --nointeraction | Out-Null
        Remove-Item Env:BW_SESSION -ErrorAction SilentlyContinue
    }
}
