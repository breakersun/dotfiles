param(
    [Parameter(Mandatory = $true)][string]$TargetHost,
    [Parameter(Mandatory = $true)][string]$TargetPort
)

$ErrorActionPreference = 'Stop'

# Locate Git for Windows connect.exe
$connectCandidates = @(
    'C:\Program Files\Git\mingw64\bin\connect.exe',
    (Join-Path $env:USERPROFILE 'scoop\apps\git\current\mingw64\bin\connect.exe')
)
$connect = $connectCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $connect) {
    $cmd = Get-Command connect.exe -ErrorAction SilentlyContinue
    if ($cmd) { $connect = $cmd.Source }
}
if (-not $connect) {
    [Console]::Error.WriteLine('ssh-proxy-cmd.ps1: connect.exe not found')
    exit 1
}

if ($env:SSH_PROXY_DIRECT -eq '1') {
    & $connect $TargetHost $TargetPort
    exit $LASTEXITCODE
}

# 1. Check proxy environment variables first
$proxyUrl = @(
    $env:ALL_PROXY, $env:all_proxy,
    $env:HTTPS_PROXY, $env:https_proxy,
    $env:HTTP_PROXY, $env:http_proxy
) | Where-Object { $_ -and $_.Trim() -ne '' } | Select-Object -First 1

if ($proxyUrl) {
    $p = $proxyUrl.Trim().TrimEnd('/')
    if ($p -match '^socks5h?://(.+)$') {
        & $connect -S $Matches[1] $TargetHost $TargetPort
        exit $LASTEXITCODE
    } elseif ($p -match '^https?://(.+)$') {
        & $connect -H $Matches[1] $TargetHost $TargetPort
        exit $LASTEXITCODE
    } else {
        & $connect -H $p $TargetHost $TargetPort
        exit $LASTEXITCODE
    }
}

# 2. Fall back to Windows System Proxy (WinINet registry)
try {
    $inet = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
    if ($inet.ProxyEnable -eq 1 -and $inet.ProxyServer) {
        $ps = $inet.ProxyServer.Trim()
        if ($ps -like '*=*') {
            $map = @{}
            foreach ($entry in ($ps -split ';')) {
                if ($entry -match '^\s*([^=]+)=(.+?)\s*$') {
                    $map[$Matches[1].ToLower()] = $Matches[2].Trim()
                }
            }
            if ($map.ContainsKey('socks')) {
                & $connect -S $map['socks'] $TargetHost $TargetPort
                exit $LASTEXITCODE
            } elseif ($map.ContainsKey('https')) {
                & $connect -H $map['https'] $TargetHost $TargetPort
                exit $LASTEXITCODE
            } elseif ($map.ContainsKey('http')) {
                & $connect -H $map['http'] $TargetHost $TargetPort
                exit $LASTEXITCODE
            }
        } else {
            & $connect -H $ps $TargetHost $TargetPort
            exit $LASTEXITCODE
        }
    }
} catch {
    # Ignore registry read errors and fall through to direct
}

# 3. Direct connection
& $connect $TargetHost $TargetPort
exit $LASTEXITCODE
