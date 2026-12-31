<#
.SYNOPSIS
    Setup the environment for the development
.DESCRIPTION
    Used for one-line PC setup. Includes package installs, profile download, etc.

    Perform the following steps:
    1. Install and configure Scoop (https://scoop.sh/)
    2. Install defined Scoop packages
    3. Install yazi plugins
    4. Initialize Chezmoi to download and keep dotfiles up to date
#>

[CmdletBinding()]
param (
    [String[]]$Apps = @(
        'terminal-icons'
        'psreadline'
        'zoxide'
        'psfzf'
        'gcc'
        'bat'
        'bitwarden-cli'
        'chezmoi'
        'fd'
        'fzf'
        'neovim'
        'ripgrep'
        'rclone'
        'rclone-browser'
        'starship'
        'sumatrapdf'
        '7zip'
        'listary'
        'mobaxterm'
        'msys2'
        'make'
        'notepadplusplus'
        'gsudo'
        'lazygit'
        'FiraCode-NF'
        'Maple-Mono-NF-CN'
        'ditto'
        'vscode'
        'nodejs'
        'bun'
        'global'
        'bincalc'
        'simplyserial'
        'diff-pdf'
        'adb'
        'typora'
        'sfsu'
        'clink'
        'sshs'
        'trzsz'
        'kanata'
        'komorebi'
        'my-utils/komoswitch'
        'my-utils/argus'
        'my-utils/ctty'
        'my-utils/kanata-tray'
    )
)

function Test-ScoopApp {
    param (
        [Parameter(Mandatory)]
        [String]$App
    )
    Process {
        return Test-Path -Path "~\scoop\apps\$App\current"
    }
}

if ($PSVersionTable.PSVersion.Major -lt 7) {
    Start-Process "https://github.com/PowerShell/powershell/releases"
    Start-Process "https://github.com/microsoft/winget-cli/releases"
    write-host 'Please install latest Powershell, such as winget install powershell' -ForegroundColor Magenta
    write-host 'Abort' -ForegroundColor Magenta
    break
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)

write-host 'Configuring Scoop...' -ForegroundColor Magenta
if (-not (Get-Command -Name scoop -ErrorAction SilentlyContinue)) {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Force -Verbose -Scope CurrentUser
    if ($isAdmin) {
        Invoke-Expression "& {$(Invoke-RestMethod -Uri https://get.scoop.sh)} -RunAsAdmin"
    } else {
        Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
    }
    if ($isAdmin) {
        $scoopPath = [System.IO.Path]::Combine($env:USERPROFILE, 'scoop')
        Add-MpPreference -ExclusionPath $scoopPath
    }
}

scoop bucket add extras
scoop bucket add nerd-fonts
scoop bucket add my-utils https://github.com/breakersun/utils-bucket.git

foreach ($app in $Apps) {
    scoop install $app
}

# for sshfs : 'net use X: \\sshfs\sunlong@10.84.130.211; net use X: /delete'
if ($env:CI -eq 'true' -and $env:GITHUB_WORKSPACE) {
    chezmoi init --apply --source $env:GITHUB_WORKSPACE
} else {
    chezmoi init --apply breakersun
}

$hotkeys_dir="$HOME\.local\share\autohotkey_script"
if (-not (Test-Path $hotkeys_dir)) {
    git clone 'https://github.com/breakersun/autohotkey_script' $hotkeys_dir
}
$StartUp = Join-Path $Env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup"
$autohotLnk = Join-Path $StartUp "autohot.lnk"
if (-not (Test-Path -LiteralPath $autohotLnk)) {
    if ($isAdmin) {
        New-Item -ItemType SymbolicLink -Path $StartUp -Name "autohot.lnk" -Value "$hotkeys_dir\startup.ahk" | Out-Null
    } else {
        gsudo New-Item -ItemType SymbolicLink -Path $StartUp -Name "autohot.lnk" -Value "$hotkeys_dir\startup.ahk"
    }
}
$viatc_dir="$HOME\.local\share\viatc"
if (-not (Test-Path $viatc_dir)) {
    git clone 'https://github.com/breakersun/ViATc-English.git' $viatc_dir --depth=1
}

$nvimDir = Join-Path $env:LOCALAPPDATA "nvim"
if (-not (Test-Path $nvimDir)) {
    git -C $env:LOCALAPPDATA clone https://github.com/breakersun/starter.git ./nvim
}

$env:Path = [System.Environment]::GetEnvironmentVariable("Path","User") + ";" + [System.Environment]::GetEnvironmentVariable("Path","Machine")

# Point Bitwarden CLI to self-hosted vault when not yet configured
if (Get-Command bw -ErrorAction SilentlyContinue) {
    $bwServer = ((bw config server --nointeraction 2>$null) | Out-String).Trim()
    if ($bwServer -ne 'https://nodewarden.888521.top') {
        bw config server https://nodewarden.888521.top --nointeraction | Out-Null
    }
}

# yazi plugins (reads %APPDATA%\yazi\config\package.toml managed by chezmoi)
if (Get-Command ya -ErrorAction SilentlyContinue) {
    ya pkg install
} else {
    Write-Warning "ya not found (install sxyazi.yazi via winget / win-base-bundle.ubundle, then run 'ya pkg install')"
}

npm install picgo hunkdiff -g
picgo --version

# Claude Code statusLine + hooks run via bunx (see ~/.claude/settings.json).
# bunx would auto-fetch on first use, but pre-install so first paint works
# even offline and without the cold-start lag. Config: ~/.config/ccstatusline/
bun install -g ccstatusline
if ($env:CI -ne 'true') {
    Start-Process "https://www.notion.so/hitme/ba9d263f7f6b40f4a317eb9c6719e508"
    $picgoConfig = Join-Path $HOME '.picgo\config.json'
    if (-not (Test-Path -LiteralPath $picgoConfig)) {
        New-Item -ItemType Directory -Force -Path "$HOME\.picgo" | Out-Null
        Write-Host ""
        Write-Host "==> Next step: restore ~/.picgo/config.json from Vaultwarden (Personal / picgo-config.json)" -ForegroundColor Magenta
        Write-Host "    restore-picgo-config.ps1" -ForegroundColor Cyan
        Write-Host "    # Or populate manually from ~/.picgo/config.json.example" -ForegroundColor DarkGray
    }

    # activate
    Start-Process "https://github.com/TGSAN/CMWTAT_Digital_Edition/releases"
    Start-Process "https://www.listary.com/download-completion?version=stable"
    Start-Process "http://iyoung.ysepan.com/?xzpd=1"
}
