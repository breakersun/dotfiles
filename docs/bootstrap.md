# Bootstrap

Two standalone scripts provision fresh machines: `install.sh` for Linux/WSL and `install.ps1` for Windows.

## Linux / WSL (`install.sh`)

Designed for Ubuntu/Debian (including Tencent Cloud images and WSL 2). Safe to re-run.

### Steps performed

1. **Homebrew (Linuxbrew)**: installs `brew`, adds `brew shellenv` to `~/.bashrc`, installs `neovim`.
2. **APT packages**: `openssh-server`, `curl`, `git`, `ripgrep`, `tmux`, `build-essential`, `unzip`, `fd-find`, `keepassxc`, `git-delta`, `gh`, `git-lfs`.
   - Clipboard tool is environment-aware: `wl-clipboard` on WSL, `xclip` on desktop Linux (`DISPLAY` set), neither on headless servers.
   - Automatically falls back from `mirrors.tencentyun.com` to `mirrors.cloud.tencent.com` if the internal mirror returns NXDOMAIN (e.g. under transparent proxy DNS hijack).
3. **Node.js 24 LTS**: installed via NodeSource APT repo (distro `npm` is intentionally avoided because it pulls Node 18, below Pi's >=22.19 requirement).
   - Switches `npm` registry away from `mirrors.tencentyun.com` to `registry.npmmirror.com` if needed.
4. **Vault-first GitHub identity**:
   - Prompts for WebDAV password (with `set +x` and `curl -K -` so the password never hits `ps`).
   - Downloads `~/.config/keepassxc/keepass-xc.kdbx` and checks the KeePass magic header (`03d9a29a`).
   - Exports `leosunsl` and `sunlong` keypairs to `~/.ssh/` (mode `600`).
   - Starts `ssh-agent`, adds `leosunsl`, and verifies `ssh -T git@github.com` succeeds before cloning anything.
5. **Neovim & Homebrew CLI tools**: clones `breakersun/starter` to `~/.config/nvim`, then installs `fzf`, `starship`, `zoxide`, `trzsz-go`, `difftastic`, and `zsuroy/ctty/ctty`.
6. **Chezmoi apply**: pulls existing repo if present, then runs `chezmoi init --apply git@github.com:breakersun/dotfiles.git`.
7. **AI & editor tooling**: installs `@earendil-works/pi-coding-agent` globally via `sudo npm`, `bun` + `ccstatusline`, and `vim-plug`.
8. **Containers**: installs Docker (via Aliyun mirror if missing) and `lazydocker`.

## Windows (`install.ps1`)

Requires **PowerShell 7+** (exits early with download links on Windows PowerShell 5.1).

### Steps performed

1. **Scoop**: sets `RemoteSigned` for `CurrentUser`, installs Scoop, adds Defender exclusion for `~/scoop`.
2. **Buckets**: adds `extras`, `nerd-fonts`, and custom `my-utils` (`https://github.com/breakersun/utils-bucket.git`).
3. **Apps**: installs CLI/dev/desktop tools from `$Apps`, including `terminal-icons`, `psreadline`, `zoxide`, `psfzf`, `bat`, `chezmoi`, `fd`, `fzf`, `neovim`, `ripgrep`, `rclone`, `starship`, `lazygit`, `FiraCode-NF`, `Maple-Mono-NF-CN`, `vscode`, `keepassxc`, `nodejs`, `bun`, `sfsu`, `clink`, `sshs`, `trzsz`, `kanata`, `komorebi`, and `my-utils/{komoswitch,argus,ctty,kanata-tray}`.
4. **Yazi plugins**: runs `ya pkg install` (reads `package.toml`).
5. **Chezmoi**: runs `chezmoi init --apply breakersun`.
6. **External hotkey/editor repos**: clones `autohotkey_script`, `ViATc-English`, and `breakersun/starter` (Neovim config into `%LOCALAPPDATA%\nvim`).
7. **Global JS tools**: installs `picgo` and `hunkdiff` via `npm`, and `ccstatusline` via `bun`.
8. **Manual follow-ups**: opens reference pages and `~/.picgo` so local configs can be placed.

## Baseline Winget Bundle

`win-base-bundle.ubundle` is a UniGetUI export capturing core winget/MS Store apps (Snipaste, AutoHotkey v1, Listary, Git, OpenSSH Beta, PowerShell 7, SSHFS-Win, WinFsp, Beyond Compare 5, WeType, TortoiseGit, PowerToys, LeePanel, Yazi).

## Post-Install Checklist

- **Linux/WSL**: run `kpx-load` to populate `~/.secrets.env` (e.g. `SECOND_BRAIN_TOKEN`), then enable `systemctl --user enable --now ssh-agent.service`.
- **Windows**: copy `AppData/Local/clink/secrets.lua.template` → `secrets.lua` and fill `ocr`; place `~/.picgo/config.json`.
