# Rex Terminal

Rex is the primary Windows terminal client with WSL/SSH remote session support.

- **Windows client**: `AppData/Local/Superlogical/Rex/config.ini` *(note: upstream warns this file is transitional and moving to Lua/JSON)* — `Maple Mono NF CN`, `default_shell = wsl`, `neon_arcade` dark palette, acrylic backdrop, `0.70` opacity, `alt+\` visibility toggle, `ctrl+'` session picker, `ctrl+,` tab picker, `ctrl+.` activity toggle.
- **Windows Lua config**: `AppData/Roaming/rex/init.lua` + `actions/` + `plugins/`.
- **Linux/WSL Lua config**: `dot_config/rex/init.lua` + `dot_config/rex/axel-extra.lua` (ignored on Windows).

## Prefix Keybindings (`Ctrl+B`)

Mirrors tmux muscle memory:

| Binding | Action |
|---------|--------|
| `Ctrl+B` → `Ctrl+B` | Send literal `Ctrl+B` |
| `Ctrl+B` → `b` | Toggle sidebar |
| `Ctrl+B` → `c` | New tab (shell picker: WSL, cmd, pwsh, PowerShell, Git Bash + optional name) |
| `Ctrl+B` → `[` / `]` | Previous / next tab |
| `Ctrl+B` → `1..9`, `0` | Jump to tab 1–10 |
| `Ctrl+Tab` | Toggle between the two most recently used tabs in current session |
| `Ctrl+B` → `r` | Rename tab |
| `Ctrl+B` → `Enter` | Dwindle auto-split (alternates right / down) |
| `Ctrl+B` → `h/j/k/l` | Focus pane left/down/up/right |
| `Ctrl+B` → `Shift+h/j/k/l` | Move/swap pane |
| `Ctrl+B` → `f` / `x` / `m` | Zoom / close / minimize pane |
| `Ctrl+;` | Pane picker |
| `Ctrl+/` | Toggle persistent floating `scratch` shell (no leader) |
| `Ctrl+B` → `g` / `y` | Floating `lazygit` / `yazi` in pane CWD |
| `Ctrl+B` → `a` | Agent quick-open palette |
| `Ctrl+B` → `d` | Axel diff pane for current thread |
| `Ctrl+B` → `v` | Enter copy mode |
| `Ctrl+B` → `q` / `copy/q` | **Quote selection** + optional comment into prompt (see below) |
| `Ctrl+B` → `u` | **fzf-url** picker across screen/OSC-8 hyperlinks |
| `Ctrl+B` → `s` | Enter one-shot **session mode** (`c` new, `x` close, `r` rename, `s` switch, `[`/`]` prev/next, `q`/`Ctrl+C` cancel) |

`F1` is unbound so TUIs like `yazi` receive it directly.

## Agent Citation: `quote_selection`

`AppData/Roaming/rex/actions/quote_selection.lua` lets you quote terminal output directly into an agent TUI input box **without submitting**:

- **Trigger**: `Ctrl+B` → `q` (active selection or clipboard), `q` in copy mode, or Command Palette `Citation: Quote Selection into Prompt`.
- Uses windowless `rexclip.exe` (compiled from `rexclip.cs`) so reading/writing clipboard never flashes a console window.
- Prompts via `rex.ui.input` for an optional comment, formats the quoted text as Markdown blockquotes (`> ...`), computes a smart blank-line separator from screen content up to the cursor, and pastes line-by-line so Claude Code doesn't collapse ≥3 lines into a paste chip.
- Restores your previous plain-text clipboard if the quote came from an active selection.

## WSL Bridges & Plugins

- **Leaf** (`AppData/Roaming/rex/plugins/leaf/init.lua`): invokes WSL's `leaf` binary inside a ConPTY pane (avoiding Windows Terminal popups). Provides `leaf_open`, `leaf_board`, `leaf_diff`, `leaf_review_staged`, `leaf_review_branch`, `leaf_review_plan`, `leaf_review_changes`, `leaf_pr`, `leaf_agent`, `leaf_ask`, and TTS controls.
- **Axel diff** (`dot_config/rex/axel-extra.lua` on Linux/WSL, inline in `AppData/Roaming/rex/init.lua` on Windows): opens an `axel thread diff` overlay pane for the current window's thread (Linux version includes a thread picker fallback).
- **fzf-url** (`AppData/Roaming/rex/plugins/fzf-url/init.lua`): extracts HTTP/HTTPS/FTP/file URLs, OSC-8 hyperlinks, `rex://` links, `git@` URLs, `localhost:port`, `www.`, and smart IP matches into a floating `fzf` picker across Windows, WSL, and remote SSH.
