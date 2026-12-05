<#
.SYNOPSIS
    Setup the environment for the development
.DESCRIPTION
    Used for one-line PC setup. Includes package installs, profile download, etc.

    Perform the following steps:
    1. Install and configure Scoop (https://scoop.sh/)
    2. Install defined Scoop packages
    3. Install PSDepend for PowerShell modules management
    4. Download requiremetns.psd1 from the repo
    5. Install & import modules from step #4
    6. Initialize Chezmoi to download and keep dotfiles up to date
#>

[CmdletBinding()]
param (
    [System.Uri]$ModuleUri = 'https://raw.githubusercontent.com/breakersun/dotfiles/main/dot_config/requirements.psd1',
    [System.IO.FileInfo]$ModuleFilePath = "$env:HOMEDRIVE\$env:HOMEPATH\.config",

    [String[]]$Apps = @(
        'terminal-icons'
        'psreadline'
        'carapace-bin'
        'zoxide'
        'psfzf'
        'gcc'
        'bat'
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
        'obsidian'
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
        'lsd'
        'keepassxc'
        'nodejs'
        'bun'
        'global'
        'bincalc'
        'glow'
        'simplyserial'
        'tokei'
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

write-host 'Configuring Scoop...' -ForegroundColor Magenta
if (-not (Get-Command -Name scoop -ErrorAction SilentlyContinue)) {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Force -Verbose  -Scope CurrentUser
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
    $scoopPath = [System.IO.Path]::Combine($env:USERPROFILE, 'scoop')
    Add-MpPreference -ExclusionPath $scoopPath
}

scoop bucket add extras
scoop bucket add twpayne https://github.com/twpayne/scoop-bucket
scoop bucket add nerd-fonts
scoop bucket add my-utils https://github.com/breakersun/utils-bucket.git

foreach ($app in $Apps) {
    scoop install $app
}

# install this for kanata-tray
scoop bucket add gdm257_scoop-257 https://github.com/gdm257/scoop-257
scoop install gdm257_scoop-257/kanata-tray

# ctty (lazyssh replacement; not in main/extras buckets)
scoop bucket add kkzzhizhou_scoop-apps https://github.com/kkzzhizhou/scoop-apps
scoop install kkzzhizhou_scoop-apps/ctty

# yazi plugins (reads ~/.config/yazi/package.toml managed by chezmoi)
ya pkg install

# for sshfs : 'net use X: \\sshfs\sunlong@10.84.130.211; net use X: /delete'
chezmoi init --apply breakersun

$hotkeys_dir="$HOME\.local\share\autohotkey_script"
if (-not (Test-Path $hotkeys_dir)) {
    git clone 'https://github.com/breakersun/autohotkey_script' $hotkeys_dir
}
$StartUp="$Env:USERPROFILE\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup"
$Startup = $Startup -replace ' ', '` '
$autohotLnk = Join-Path $StartUp "autohot.lnk"
if (-not (Test-Path $autohotLnk)) {
    gsudo New-Item -ItemType SymbolicLink -Path $StartUp -Name "autohot.lnk" -Value "$hotkeys_dir\startup.ahk"
}
$viatc_dir="$HOME\.local\share\viatc"
if (-not (Test-Path $viatc_dir)) {
    git clone 'https://github.com/breakersun/ViATc-English.git' $viatc_dir --depth=1
}

$nvimDir = Join-Path $env:LOCALAPPDATA "nvim"
if (-not (Test-Path $nvimDir)) {
    git -C $env:LOCALAPPDATA clone git@github.com:breakersun/starter ./nvim
}

$env:Path = [System.Environment]::GetEnvironmentVariable("Path","User") + ";" + [System.Environment]::GetEnvironmentVariable("Path","Machine")
npm install picgo hunkdiff -g
picgo --version

# Claude Code statusLine + hooks run via bunx (see ~/.claude/settings.json).
# bunx would auto-fetch on first use, but pre-install so first paint works
# even offline and without the cold-start lag. Config: ~/.config/ccstatusline/
bun install -g ccstatusline
Start-Process "https://www.notion.so/hitme/ba9d263f7f6b40f4a317eb9c6719e508"
write-host 'Please replace $home\.picgo\config.json' -ForegroundColor Magenta
ii -path $home\.picgo

# activate
Start-Process "https://github.com/TGSAN/CMWTAT_Digital_Edition/releases"
Start-Process "https://www.listary.com/download-completion?version=stable"
Start-Process "http://iyoung.ysepan.com/?xzpd=1"

# restore key files from keepassxc cli
# keepassxc-cli attachment-export \
#     "%USERPROFILE%\OneDrive\keepass_data\keepass-xc.kdbx" \
#     android adbkey.pub \
#     "%USERPROFILE%\.android\adbkey.pub"
#
# keepassxc-cli attachment-export \
#     "%USERPROFILE%\OneDrive\keepass_data\keepass-xc.kdbx" \
#     android adbkey \
#     "%USERPROFILE%\.android\adbkey"
#
# $env:GH_TOKEN = keepassxc-cli show C:\Users\leosu\OneDrive\keepass_data\keepass-xc.kdbx "github" -a "GH_TOKEN"
