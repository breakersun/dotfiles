# Troubleshooting

## Pi image paste (`Alt+V` / `Ctrl+V`) not working

- **Check window manager / global hotkeys first**: GlazeWM (and YASB, PowerToys, AutoHotkey, IMEs) can intercept `Alt+<letter>` before it reaches the terminal. GlazeWM binds `alt+v` to `toggle-tiling-direction`.
- **Diagnose**: run `cat -v` in the terminal and press `Alt+V`. No output means Windows intercepted it; `^[v` means it arrived.
- **Current setup**: Windows Terminal releases `Ctrl+V`, and `~/.pi/agent/keybindings.json` binds `["ctrl+v", "alt+v"]`.
- **WSL clipboard chain**: `wl-paste` (`wl-clipboard`, installed on WSL by `install.sh`) → `xclip` → PowerShell `Get-Clipboard`. Node processes need `NODE_USE_ENV_PROXY=1` (set in `dot_bashrc`).

## SSH connections RST under FlClash / Clash TUN

- Large post-quantum KEX replies (`sntrup761x25519-sha512@openssh.com`) can be RST by Clash TUN.
- Workaround applied globally in `dot_ssh/private_config.tmpl` via `KexAlgorithms -sntrup761x25519-sha512@openssh.com`.

## Proxy port reference

| Command | Env / Ports | Notes |
|---------|-------------|-------|
| `proxy home` / `proxy 7890` | HTTP + SOCKS5 `127.0.0.1:7890` | FlClash mixed port |
| `proxy office` (WSL) / `proxy 52345` | HTTP `52345`, SOCKS5 `52306` | Windows v2rayA |
| `proxy office` (Linux) / `proxy 20172` | HTTP `20172` | Linux v2rayA shunt port |
| `proxy 20171` | HTTP `20171`, SOCKS5 `20170` | Linux v2rayA global port |

## Rex on Windows + WSL

- **Console flash on clipboard access**: `quote_selection.lua` calls `rexclip.exe` (compiled with `/target:winexe`) instead of PowerShell/cmd so no console window flashes.
- **Windows Terminal popping up when launching WSL tools**: `plugins/leaf/init.lua` always invokes `wsl.exe` inside a Rex ConPTY pane/layer instead of `rex.exec`.
- **Missing `WSL_DISTRO_NAME` / Windows `PATH` inside Rex WSL shells**: handled by the cached `wsl.exe` lookup in `dot_profile`.
