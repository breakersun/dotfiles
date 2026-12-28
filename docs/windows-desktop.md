# Windows Desktop

All Windows GUI/desktop configs are ignored automatically on Linux via `.chezmoiignore`.

## Tiling Window Managers

Both **Komorebi** and **GlazeWM + YASB** configs are currently tracked in the repo:

- **Komorebi** (`komorebi.json`, `komorebi.bar.json`, `Startup/komorebi.lnk`, `Startup/komoswitch.lnk`):
  - Two monitors, 1 BSP workspace each, Cloak hiding, Ashes Base16 theme, 8px border.
  - Ignores `LightPeek.exe` and Eudic popup windows.
  - Controlled via Kanata's `komo` / `kshift` layers (`lalt` hold).
- **GlazeWM** (`dot_glzr/glazewm/config.yaml`) + **YASB** (`dot_config/yasb/`):
  - 4 workspaces split across monitors 1 & 2, Cloak hiding, `alt+h/j/k/l` focus, `alt+shift+h/j/k/l` move, `alt+r` resize mode, `alt+v` tiling direction.
  - Note: GlazeWM's `alt+v` intercepts terminal paste unless unbound or paused (see [Troubleshooting](troubleshooting.md)).
  - YASB top bar (`34px`, blur, GlazeWM workspaces/tiling direction, active window, clock, notifications, power menu).

## Keyboard Remapping (Kanata + Tray + OverKeys)

- **`dot_config/kanata/vim-layout.kbd`**:
  - Home-row mods: `s`/`d`/`f` (Alt/Ctrl/Shift) and `m`/`,`/`.`/`/` (Shift/Ctrl/Alt/Win).
  - `CapsLock`: tap toggles `vim` layer, hold momentarily enters `vim` layer (`h/j/k/l` arrows, `u/o` Home/End, `,/.` PgUp/PgDn, `bspc` Del, `t` launches `rexapp`).
  - `Left Alt` hold: `komo` layer for `komorebic` focus, stack, workspace, resize, float, monocle, pause. Holding `Shift` on top activates `kshift` (move, promote, retile, maximize, reload, and **`u`** to upload clipboard image via PicGo).
- **`dot_config/kanata/upload-clipboard-image.ps1`**: validates clipboard image/file drop, uploads via `picgo` CLI, copies returned URL back to clipboard, and displays a Toast notification.
- **`AppData/Roaming/kanata-tray/kanata-tray.toml`**: auto-starts the `main` preset with layer tray icons (`keyboard.ico` / `vim.ico`) and exposes Kanata TCP port `4039`.
- **`AppData/Roaming/Angelo Convento/OverKeys/overkeys_config.json`**: connects to Kanata on `127.0.0.1:4039` and renders on-screen `main` / `vim` layer overlays.

## AutoHotkey v2 (`dot_local/share/ahk_v2/main.ahk`)

Auto-elevates to Admin so hotkeys work inside elevated embedded IDEs.

- **Hotstrings**: `;date` (timestamp), `;ip` (all local IPs), `;br` (email sign-off).
- **App-specific mouse bindings**:
  - SEGGER Embedded Studio / Foxit PDF Reader: `XButton1/2` → `Alt+Left/Right`.
  - STV Debugger: `XButton1/2` → `Ctrl+Shift+Tab` / `Ctrl+Tab`.
  - Keil uVision: `XButton1/2` → `Ctrl+-` / `Ctrl+Shift+-`, `Ctrl+LButton` → `F12`.

## File Manager & CLI Apps

- **Yazi** (`AppData/Roaming/yazi/config/`): `y`/`x` yank/cut to system clipboard (`XYenon/clipboard`), `Ctrl+p` paste, `e` edit in Neovim, `g :` jump to drives (`Tyarel8/goto-drives`).
- **Lazygit** (`AppData/Local/lazygit/config.yml`): `delta` pager + `difft` external diff + `nvim` edit preset.
- **Glow** (`AppData/Local/glow/Config/glow.yml`): auto style, pager enabled, width 80.
- **Windows Terminal / PowerToys / Listary / Snipaste**: configs tracked under `AppData/Local/`, `AppData/Roaming/`, and `scoop/persist/`.
