# Dotfiles 🛠

Personal cross-platform dotfiles managed with [chezmoi](https://www.chezmoi.io/), covering **Windows**, **WSL 2**, and **Linux** (including headless servers).

## Quick Install

⚠ Review scripts before executing them.

### Windows (PowerShell as Administrator)

```powershell
iex ((New-Object Net.WebClient).DownloadString('https://git.io/JSSoD'))
```

### Linux / WSL

```bash
bash <(curl -s https://raw.githubusercontent.com/breakersun/dotfiles/main/install.sh)
```

### Chezmoi Direct

```bash
chezmoi init --apply --verbose https://github.com/breakersun/dotfiles.git
# OR
chezmoi init --apply --verbose git@github.com:breakersun/dotfiles.git
```

## Documentation Map

| Guide | What it covers |
|-------|----------------|
| [Architecture](docs/architecture.md) | Repo layout, OS filtering (`.chezmoiignore`), secrets & Bitwarden vault flow |
| [Bootstrap](docs/bootstrap.md) | `install.sh` (Linux/WSL) and `install.ps1` (Windows) walkthrough & post-install checks |
| [Shells & CLI](docs/shells-and-cli.md) | Bash, Zsh, Fish, PowerShell, Clink, `proxy()`, Starship, Atuin, tmux, Vim/IdeaVim |
| [Git & SSH](docs/git-and-ssh.md) | `.gitconfig`, delta/difft, SSH `.pub` nametags, dynamic `ProxyCommand`, `config.local` |
| [Windows Desktop](docs/windows-desktop.md) | Komorebi / GlazeWM+YASB, Kanata + Tray + OverKeys, AHK v2, Yazi, apps |
| [Rex Terminal](docs/rex.md) | `ctrl+b` leader keybinds, `quote_selection`, WSL bridges (`leaf`, `axel`, `fzf-url`) |
| [AI Agents](docs/ai-agents.md) | Pi coding agent (settings, extensions, MCP), Claude Code, `ccstatusline`, OpenCode, Gemini |
| [Troubleshooting](docs/troubleshooting.md) | Image paste, WSL mirrored-mode KEX RST, proxy ports, Rex/ConPTY notes |

## Platform Matrix

| Target | Primary Components |
|--------|--------------------|
| **Windows** | Scoop + `install.ps1`, PowerShell 7, Clink, Rex, Kanata + OverKeys, Komorebi / GlazeWM, Yazi, AutoHotkey v2 |
| **WSL 2** | `install.sh`, Bash, `.wslconfig`, `.asoundrc`, systemd `ssh-agent`, `wl-clipboard`, Rex server bridges |
| **Linux (server/desktop)** | `install.sh`, Bash, Starship, Atuin, tmux, Neovim, Docker + Lazydocker, Bitwarden CLI |

## License

[MIT](https://choosealicense.com/licenses/mit/)
