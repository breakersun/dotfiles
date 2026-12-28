# Shells & CLI

## Bash (`dot_bashrc`, `dot_profile`)

- **History & basics**: `HISTCONTROL=ignoredups:ignorespace`, `histappend`, case-insensitive completion, `ll/la/l` aliases.
- **`proxy()` switcher**: unified HTTP/SOCKS5 proxy toggle with port health checks and WSL vs native Linux awareness:
  - `proxy 7890` / `proxy home` — Home / OIX FlClash (`7890` HTTP + SOCKS5).
  - `proxy 52345` / `proxy office` (WSL) — Windows v2rayA (`52345` HTTP + `52306` SOCKS5).
  - `proxy 20172` / `proxy office` (Linux) — Linux v2rayA shunt HTTP (`20172`).
  - `proxy 20171` — v2rayA global (`20171` HTTP + `20170` SOCKS5).
  - `proxy off` / `proxy status`.
  - Auto-detects `7890` then `52345` on WSL when `http_proxy` is unset (e.g. inside SSH/tmux sessions).
  - Sets `no_proxy` for loopback, RFC1918 subnets, `.lan`, `.local`, and `.tonlyele.com`.
- **Node & Brew**: `NODE_USE_ENV_PROXY=1` (so Node `fetch` honors proxy env), `HOMEBREW_BUNDLE_DUMP_NO_WINGET=1`, `HOMEBREW_BUNDLE_CLEANUP_NO_WINGET=1`.
- **SSH agent**: points `SSH_AUTH_SOCK` to `$XDG_RUNTIME_DIR/ssh-agent.socket` (managed by `dot_config/systemd/user/ssh-agent.service`).
- **Prompt & nav**: Starship, fzf, `spf()` (superfile cd-on-exit), zoxide, atuin.
- **Aliases & wrappers**: `superclaude` (`claude --dangerously-skip-permissions`), `peekme` wrapper functions for `claude`, `codex`, `copilot`, `kiro-cli`.
- **Rex WSL env bridge (`dot_profile`)**: when Rex spawns a shell from systemd instead of `wsl.exe`, it queries `wsl.exe` once per boot, caches `WSL_DISTRO_NAME` and Windows `PATH` in `$XDG_RUNTIME_DIR/wsl-env`, and merges missing folders into `PATH`.

## Zsh (`dot_zshrc`) & Fish (`dot_config/private_fish/config.fish`)

- **Zsh**: OpenClaw completion, `~/.local/bin` and `gemini-api-cli` on `PATH`, `peekme` wrappers, atuin.
- **Fish**: Starship, `~/.local/bin`, zoxide, atuin (interactive only).

## PowerShell 7

Two identical copies are kept in sync:
- `Documents/PowerShell/Microsoft.PowerShell_profile.ps1`
- `OneDrive/文档/PowerShell/Microsoft.PowerShell_profile.ps1` *(kept in sync until OneDrive is retired)*

Features: UTF-8 Python encoding, `PSFzf`, `posh-git`, `Terminal-Icons`, PSReadLine ListView predictions, Starship, `sfsu hook`, `zoxide init powershell --cmd cd`, `tcmd` (Total Commander launcher with `-RightPane`), `y` (Yazi cd-on-exit), and `superclaude`.

## Clink / cmd.exe (`AppData/Local/clink/`)

- `clink_start.lua`: sets `CLAUDE_CODE_NEW_INIT=1`, loads `secrets.lua` for `MCP_OCR_*` env vars, and intercepts `superclaude` to launch `claude --dangerously-skip-permissions`.
- `executable_clink_start.cmd`: sets `PYTHONIOENCODING=UTF-8` and `doskey y=yazi-y.cmd $*`.
- `sfsu_scoop_interceptor.lua`: rewrites `scoop search` / `scoop list` to `sfsu` automatically.
- `starship.lua`, `zoxide.lua`, `fzf.lua`: prompt, directory jumping, and fuzzy completion.
- `dot_inputrc`: binds `Ctrl-PgUp` to `zoxide_dir_popup` under Clink.

## Prompt, History & Multiplexer

- **Starship** (`dot_config/starship.toml`): Gruvbox Dark Powerline theme with OS icon, user, directory, git branch/status/state/metrics, language runtimes, docker/conda/k8s contexts, duration, and vim-mode character indicator.
- **Atuin** (`dot_atuin/private_config.toml`): `daemon-fuzzy` search mode, `bind_up_arrow = false`, `enter_accept = true`, `show_numeric_shortcuts = false`, daemon autostart enabled, `[threads] capture = true`, and `[ai] enabled = true`.
- **tmux** (`dot_tmux.conf`): true-color + clipboard + passthrough enabled, vi copy-mode, `h/j/k/l` pane navigation, `Alt+h/l` window switching, 1-indexed windows/panes with `renumber-windows on`, TPM plugins (`tmux-sensible`, `dracula/tmux`, `tmux-which-key`).

## Editors

- **Neovim**: main config lives in external repo `breakersun/starter`.
- **Vim** (`dot_vimrc`): `vim-plug`, `coc.nvim`, `tokyonight-vim`, `fzf.vim`, `vim-airline`, `vim-which-key`, `vim-floaterm`, `vim-commentary`, `vim-sandwich`.
- **IdeaVim** (`dot_ideavimrc`): Space leader, system clipboard, relative line numbers, `which-key`, `highlightedyank`, `multiple-cursors`, `commentary`, `NERDTree`, `easymotion`, `surround`.
