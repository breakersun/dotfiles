# Architecture

This repository is a standard [chezmoi](https://www.chezmoi.io/) source directory (typically `~/.local/share/chezmoi`). Target files are mapped using chezmoi naming prefixes (`dot_`, `private_`, `executable_`, `readonly_`) and optional `.tmpl` templates.

## Directory Layout

```text
.
├── .chezmoiignore            # OS- and host-conditional exclusion rules (uses TARGET paths)
├── README.md                 # Concise entry point (ignored on apply)
├── docs/                     # This documentation tree (ignored on apply)
├── install.sh                # Linux / WSL bootstrap script (ignored on apply)
├── install.ps1               # Windows bootstrap script (ignored on apply)
│
├── dot_bashrc                # Bash interactive config, proxy(), zoxide, atuin
├── dot_secrets.env.example   # Template for unmanaged ~/.secrets.env (Linux/WSL)
├── dot_profile               # Login shell PATH + Rex WSL env inheritance cache
├── dot_zshrc                 # Zsh config (openclaw, peekme, atuin)
├── dot_inputrc               # Readline + Clink Ctrl-PgUp zoxide popup
├── dot_tmux.conf             # tmux vi-mode, Dracula theme, TPM
├── dot_gitconfig.tmpl        # Git defaults, delta/difft, GitLab/GitHub credentials
├── dot_ssh/private_config.tmpl
├── dot_vimrc / dot_ideavimrc
├── dot_wslconfig             # WSL 2 mirrored networking & resource limits
├── dot_asoundrc              # WSLg PulseAudio bridge (WSL-only)
├── dot_atuin/private_config.toml
│
├── dot_config/
│   ├── chezmoi/chezmoi.toml.tmpl
│   ├── private_fish/config.fish
│   ├── starship.toml         # Gruvbox Dark Powerline prompt
│   ├── ccstatusline/settings.json
│   ├── opencode/opencode.json
│   ├── systemd/user/ssh-agent.service
│   ├── rex/                  # Linux/WSL Rex init.lua & axel-extra.lua
│   ├── kanata/               # vim-layout.kbd + PicGo clipboard uploader
│   ├── yasb/                 # YASB top bar config (Windows)
│   └── glzr/ (as dot_glzr/)  # GlazeWM config (Windows)
│
├── dot_pi/                   # Pi coding agent config, MCP, custom extensions
├── dot_picgo/                # PicGo config.json.example template (Windows)
├── dot_claude/               # Claude Code keybindings & output style
├── dot_gemini/               # Gemini MCP config
├── dot_local/
│   ├── bin/                  # ssh-proxy-cmd, ssh-proxy-cmd.ps1, restore-picgo-config.ps1
│   └── share/ahk_v2/         # AutoHotkey v2 context-sensitive hotkeys
│
├── Documents/PowerShell/     # PowerShell 7 profile (synced with OneDrive copy)
├── OneDrive/文档/PowerShell/ # Mirrored copy until OneDrive is retired
├── AppData/                  # Windows app configs (Clink, Rex, Yazi, Kanata-Tray, OverKeys, PowerToys, WT, Listary, Lazygit, Glow)
├── komorebi.json / komorebi.bar.json
├── scoop/persist/            # Snipaste & Scoop-persisted Windows Terminal configs
└── win-base-bundle.ubundle   # UniGetUI / winget baseline export
```

## OS Filtering (`.chezmoiignore`)

`.chezmoiignore` matches **target paths** (e.g. `.glzr/`, not `dot_glzr/`).

- **Always ignored**: `README.md`, `LICENSE`, `docs/`, `install.sh`, `install.ps1`, `*.deb`, `*.tar.gz`, `display_switch.exe`, `.picgo/config.json`, `.secrets.env`, `.gitconfig.local`, `.pi/agent/missions/`.
- **On Linux**: skips all Windows-only trees (`Documents`, `AppData/`, `OneDrive`, `.glzr/`, `komorebi*.json`, `.config/yasb/`, `.config/kanata/`, `.picgo/`, `.wslconfig`, `scoop`, `.ideavimrc`, `.local/bin/restore-picgo-config.ps1`, `.local/share/ahk_v2/`, `win-base-bundle.ubundle`, etc.). Also uses a deny-all allowlist under `.pi/agent/extensions/*` so only hand-written extensions (`brain.js`, `pi-tool-display/`, `subagent/`, `borderless-tables.ts`, `compact-codemode.ts`) are managed.
- **On Windows**: ignores `.ssh/*` except `!.ssh/config`, plus `.tmux.conf`, `.config/systemd/`, and `.config/rex/`.
- **WSL-only**: `.asoundrc` is applied only when `chezmoi.os == "linux"` and the kernel release contains `microsoft`.

## Secrets & Vault Flow

No plaintext API keys or private SSH keys are committed:

- **Bitwarden vault**: self-hosted at `https://nodewarden.888521.top` (MS Store Bitwarden Desktop + built-in SSH Agent on Windows; `bitwarden-cli` / `bw` pre-configured on both Linux and Windows). Chezmoi tracks only public `.pub` key nametags (`leosunsl.pub`, `sunlong.pub`, `id_rsa_qizhi.pub`).
- **Shell secrets**: `~/.secrets.env` (mode `600`, unmanaged, modeled by `dot_secrets.env.example`, backed up in Vaultwarden Secure Note `dotfiles-secrets.env`) is sourced by `dot_bashrc` and by MCP wrappers (e.g. `warden` in `dot_gemini/config/private_mcp_config.json`).
- **PicGo config**: `~/.picgo/config.json` (unmanaged, modeled by `dot_picgo/config.json.example`, backed up in Vaultwarden Secure Note `Personal / picgo-config.json`, restored on Windows via `restore-picgo-config.ps1`).
- **Git local overrides**: `dot_gitconfig.tmpl` includes `~/.gitconfig.local` (ignored by git if absent).
- **Clink secrets**: `AppData/Local/clink/clink_start.lua` reads `secrets.lua` beside it (modeled by `secrets.lua.template`, never committed).
- **Pi MCP tokens**: pulled from `SECOND_BRAIN_TOKEN` env or dynamically from `~/.pi/agent/auth.json` at runtime.
