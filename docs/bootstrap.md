# Bootstrap

Two standalone scripts provision fresh machines: `install.sh` for Linux/WSL and `install.ps1` for Windows.

## Linux / WSL (`install.sh`)

Designed for Ubuntu/Debian (including Tencent Cloud images and WSL 2). Safe to re-run.

### Steps performed

1. **APT packages**: `openssh-server`, `curl`, `git`, `ripgrep`, `jq`, `tmux`, `build-essential`, `unzip`, `fd-find`, `git-delta`, `gh`, `git-lfs` (plus `wl-clipboard` on WSL or `xclip` on desktop Linux).
   - Automatically falls back from `mirrors.tencentyun.com` to `mirrors.cloud.tencent.com` if the internal mirror returns NXDOMAIN.
2. **Node.js 24 LTS**: installed via NodeSource APT repo (switches `npm` registry from `mirrors.tencentyun.com` to `registry.npmmirror.com` if needed).
3. **Homebrew (Linuxbrew) + CLI toolchain**: installs `brew` non-interactively, then installs `neovim`, `fzf`, `starship`, `zoxide`, `trzsz-go`, `difftastic`, `chezmoi`, `lazydocker`, `bitwarden-cli`, `zsuroy/ctty/ctty`, and `oven-sh/bun/bun`, and sets `bw config server https://nodewarden.888521.top`.
4. **Atuin**: installs `~/.atuin/bin/{atuin,env}` non-interactively.
5. **Neovim & Chezmoi dotfiles**: clones `breakersun/starter` and runs `chezmoi init --apply --force` over HTTPS (zero prompts; uses `--source "$GITHUB_WORKSPACE"` in CI).
6. **AI & editor tooling**: installs `@earendil-works/pi-coding-agent`, `ccstatusline`, and `vim-plug`.
7. **Containers**: installs Docker if missing (uses Aliyun mirror only on CN mirror hosts).

## Windows (`install.ps1`)

Requires **PowerShell 7+** (exits early with download links on Windows PowerShell 5.1).

### Steps performed

1. **Scoop**: sets `RemoteSigned` for `CurrentUser`, installs Scoop, adds Defender exclusion for `~/scoop`.
2. **Buckets**: adds `extras`, `nerd-fonts`, and custom `my-utils` (`https://github.com/breakersun/utils-bucket.git`).
3. **Apps**: installs CLI/dev/desktop tools from `$Apps`, including `terminal-icons`, `psreadline`, `zoxide`, `psfzf`, `bat`, `bitwarden-cli`, `chezmoi`, `fd`, `fzf`, `neovim`, `ripgrep`, `rclone`, `starship`, `lazygit`, `FiraCode-NF`, `Maple-Mono-NF-CN`, `vscode`, `nodejs`, `bun`, `sfsu`, `clink`, `sshs`, `trzsz`, `kanata`, `komorebi`, and `my-utils/{komoswitch,argus,ctty,kanata-tray}`, and points `bw` to `https://nodewarden.888521.top`.
4. **Yazi plugins**: runs `ya pkg install` (reads `package.toml`).
5. **Chezmoi**: runs `chezmoi init --apply breakersun`.
6. **External hotkey/editor repos**: clones `autohotkey_script`, `ViATc-English`, and `breakersun/starter` (Neovim config into `%LOCALAPPDATA%\nvim`).
7. **Global JS tools**: installs `picgo` and `hunkdiff` via `npm`, and `ccstatusline` via `bun`.
8. **Manual follow-ups**: opens reference pages and, if `~/.picgo/config.json` is missing, prints the `restore-picgo-config.ps1` reminder.

## Baseline Winget Bundle

`win-base-bundle.ubundle` is a UniGetUI export capturing core winget/MS Store apps (Snipaste, AutoHotkey v1, Bitwarden, Listary, Git, OpenSSH Beta, PowerShell 7, SSHFS-Win, WinFsp, Beyond Compare 5, WeType, TortoiseGit, PowerToys, LeePanel, Yazi).

## Post-Install Checklist

- **Linux/WSL**: restore `~/.secrets.env` from Vaultwarden Secure Note `dotfiles-secrets.env` (creates mode `600` from the first byte):
  ```bash
  bw login   # first time only (install.sh already configures https://nodewarden.888521.top)
  export BW_SESSION="$(bw unlock --raw)"
  (umask 077 && bw get notes "dotfiles-secrets.env" > ~/.secrets.env)
  bw lock && unset BW_SESSION
  ```
  (Or populate manually from `~/.secrets.env.example`: `cp ~/.secrets.env.example ~/.secrets.env && chmod 600 ~/.secrets.env`.) On servers needing unattended SSH access, add a machine-scoped deploy key in `~/.ssh/config.local`.
- **Windows**:
  - Restore `~/.picgo/config.json` from Vaultwarden Secure Note `Personal / picgo-config.json` (writes UTF-8 without BOM and restricts ACL to current user):
    ```powershell
    restore-picgo-config.ps1
    ```
    (Or copy `~/.picgo/config.json.example` → `~/.picgo/config.json` and fill in `accessKeyId` / `accessKeySecret` manually.)
  - Copy `AppData/Local/clink/secrets.lua.template` → `secrets.lua` and fill `ocr`.
