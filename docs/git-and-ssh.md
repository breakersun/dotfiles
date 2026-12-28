# Git & SSH

## Git (`dot_gitconfig.tmpl`)

- **Local overrides**: includes `~/.gitconfig.local` (ignored if absent) for per-machine proxy or identity overrides.
- **Diff & paging**: `core.pager = delta` (side-by-side + navigation), `interactive.diffFilter = delta --color-only`, `diff.external = difft` (difftastic), `diff.tool = nvimdiff`.
- **Workflow defaults**: `core.autocrlf = false`, `core.symlinks = true`, `fetch.prune = true`, `rebase.updateRefs = true`, `push.autoSetupRemote = true`, `maintenance.auto = true` (incremental), branch sort by `-committerdate`, tag sort by `-version:refname`.
- **LFS**: configured with `git-lfs filter-process`.
- **Credentials**: GitHub & Gist use `!gh auth git-credential`; internal GitLab instances use `provider = gitlab` / `generic`.
- **Windows-specific**: sets `core.sshCommand = C:/Windows/System32/OpenSSH/ssh.exe`.
- **Note**: `http.sslVerify = false` is set globally for internal self-signed GitLab instances.

## SSH (`dot_ssh/private_config.tmpl`)

- **Global defaults (`Host *`)**: `AddKeysToAgent yes`, `ServerAliveInterval 15`, `ServerAliveCountMax 4`, and `KexAlgorithms -sntrup761x25519-sha512@openssh.com` (workaround for Clash TUN RSTing post-quantum KEX replies).
- **Host groups**:
  - **Personal / home / VPS**: `mc2`, `home-huizhou`, `oldhome-d1` (via FRP), `tianyi`, `tencent-gmail` / `omnigent`, `RackNerd`.
  - **Office / lab / VMs**: `Office-D2`, `workhorse`, `symphony` (forwards ports `8000` & `8001`), `gbrain`, `vm`, `office-redmi-router`, `lab-ubuntu`, `hiwonder`.
  - **Qizhi bastion hosts**: `10.84.4.67`, `10.84.4.80`, `10.84.130.212` (routed through bastion `10.0.1.115` with `id_rsa_qizhi`).
  - **GitHub**: `github.com` (personal `leosunsl`) and `github.work` (`sunlong`), both using dynamic `ProxyCommand` wrappers.

## Dynamic SSH ProxyCommand Wrappers

Both wrappers follow the active shell/system proxy automatically and fall back to direct connections when no proxy is up:

| Platform | Script | Lookup order |
|----------|--------|--------------|
| Linux / WSL | `~/.local/bin/ssh-proxy-cmd` | `SSH_PROXY_DIRECT=1` → `ALL_PROXY/HTTPS_PROXY/HTTP_PROXY` → probe `7890`, `52306`, `52345`, `20170`, `20172` → direct `nc` |
| Windows | `~/.local/bin/ssh-proxy-cmd.ps1` | `SSH_PROXY_DIRECT=1` → proxy env vars → WinINet registry (`HKCU\...\Internet Settings`) → direct `connect.exe` |

## Key Separation & Public Nametags

Chezmoi tracks only public `.pub` key nametags (`leosunsl.pub` for personal `breakersun` + personal servers, `sunlong.pub` for company `LeoSunTL` + internal VMs, and `id_rsa_qizhi.pub` for Qizhi bastion). On Windows, Bitwarden Desktop's SSH Agent supplies the private keys directly; on Linux servers needing unattended access, machine-local deploy keys go in unmanaged `~/.ssh/config.local` (included at the bottom of `~/.ssh/config`).

## systemd User Service

`dot_config/systemd/user/ssh-agent.service` runs a persistent `ssh-agent` bound to `%t/ssh-agent.socket`, matching `SSH_AUTH_SOCK` in `dot_bashrc`.
