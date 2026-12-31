#!/bin/bash

set -e          # Exit on error
set -o pipefail # curl|bash-style pipes must not fail silently

cd "$HOME" || exit
echo -e "BEEP BOOP. Setting up..."
set -x # Log executions

# ── 1. APT packages (run before Homebrew: brew needs curl, git, build-essential) ──
# npm deliberately NOT in APT_PKGS: distro npm drags node 18.x (pi needs >=22.19).
# node comes from NodeSource below; its deb Conflicts/Provides distro npm.
# git-delta/gh/git-lfs: referenced by the applied .gitconfig — absent = git log/diff break.
APT_PKGS=(openssh-server curl git ripgrep jq \
          tmux build-essential \
          unzip fd-find git-delta gh git-lfs)

# Clipboard tooling is environment-specific:
# - WSL: wl-clipboard only (WSLg bridges the Windows clipboard via Wayland;
#   pi uses wl-paste as its primary read path)
# - desktop Linux (DISPLAY present): xclip
# - headless servers: neither — nothing to clip into
if grep -qi microsoft /proc/version 2>/dev/null || [ -n "${WSL_DISTRO_NAME:-}" ] || [ -n "${WSL_INTEROP:-}" ]; then
    APT_PKGS+=(wl-clipboard)
elif [ -n "${DISPLAY:-}" ]; then
    APT_PKGS+=(xclip)
fi

# Tencent Cloud images point apt at mirrors.tencentyun.com — an internal-only
# name that returns NXDOMAIN when transparent-proxy DNS hijack is active
# (queries leave the internal resolver). Fall back to the public mirror.
IS_CN_MIRROR=0
if grep -rqE "tencentyun\.com|tencent\.com|aliyun\.com|tuna\.tsinghua\.edu\.cn" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null; then
    IS_CN_MIRROR=1
fi
if grep -rq "mirrors.tencentyun.com" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null \
   && ! getent hosts mirrors.tencentyun.com >/dev/null 2>&1; then
    echo "mirrors.tencentyun.com unreachable — switching apt to mirrors.cloud.tencent.com"
    sudo sed -i.bak "s|mirrors.tencentyun.com|mirrors.cloud.tencent.com|g" \
        /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources 2>/dev/null || true
fi
sudo apt update
sudo apt install "${APT_PKGS[@]}" -y

# ── 2. Node.js 24 LTS via NodeSource apt repo (pi requires >=22.19) ──
if ! command -v node >/dev/null 2>&1 || \
   [ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null)" -lt 24 ]; then
    sudo install -dm 755 /etc/apt/keyrings
    curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
        | sudo gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
    echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_24.x nodistro main" \
        | sudo tee /etc/apt/sources.list.d/nodesource.list >/dev/null
    sudo apt update
    sudo apt install -y nodejs
fi

# Tencent images seed ~/.npmrc with the internal-only mirrors.tencentyun.com registry.
if npm config get registry 2>/dev/null | grep -q tencentyun; then
    npm config set registry https://registry.npmmirror.com
    sudo npm config set registry https://registry.npmmirror.com
fi

# ── 3. Homebrew (Linuxbrew) + CLI toolchain ──
if ! command -v brew >/dev/null 2>&1; then
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

BREW_BIN="$(command -v brew || true)"
if [ -z "$BREW_BIN" ]; then
    for candidate in /home/linuxbrew/.linuxbrew/bin/brew /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [ -x "$candidate" ]; then
            BREW_BIN="$candidate"
            break
        fi
    done
fi
if [ -z "$BREW_BIN" ]; then
    echo "Homebrew installation failed" >&2
    exit 1
fi
eval "$("$BREW_BIN" shellenv)"

"$BREW_BIN" install \
    neovim \
    fzf \
    starship \
    zoxide \
    trzsz-go \
    difftastic \
    chezmoi \
    lazydocker \
    bitwarden-cli \
    zsuroy/ctty/ctty \
    oven-sh/bun/bun

# Point Bitwarden CLI to self-hosted vault when not yet configured
if [ "$(bw config server 2>/dev/null || true)" != "https://nodewarden.888521.top" ]; then
    bw config server https://nodewarden.888521.top
fi

# ── 4. Atuin (standalone installer creates ~/.atuin/bin/{atuin,env} sourced by .bashrc/.profile) ──
if [ ! -x "$HOME/.atuin/bin/atuin" ]; then
    curl --proto '=https' --tlsv1.2 -LsSf https://setup.atuin.sh | sh -s -- --non-interactive
fi

# ── 5. Neovim config & Chezmoi dotfiles (both repos are public -> HTTPS, zero SSH key prompts) ──
[ -d "$HOME/.config/nvim" ] || git clone https://github.com/breakersun/starter.git "$HOME/.config/nvim"

if [ "${CI:-}" = "true" ] && [ -n "${GITHUB_WORKSPACE:-}" ]; then
    chezmoi init --apply --force --source "$GITHUB_WORKSPACE"
else
    if [ -d "$HOME/.local/share/chezmoi/.git" ]; then
        git -C "$HOME/.local/share/chezmoi" pull --ff-only \
            || { echo "FATAL: dotfiles pull failed — refusing to apply stale dotfiles" >&2; exit 1; }
    fi
    chezmoi init --apply --force https://github.com/breakersun/dotfiles.git
fi

# ── 6. AI agents & editor plugins ──
if ! command -v pi >/dev/null 2>&1; then
    sudo npm install -g @earendil-works/pi-coding-agent
fi

bun install -g ccstatusline

curl -fLo ~/.vim/autoload/plug.vim --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim

# ── 7. Docker (skip where already present) ──
if ! command -v docker >/dev/null 2>&1; then
    curl -fsSL https://get.docker.com -o get-docker.sh
    if [ "$IS_CN_MIRROR" = "1" ]; then
        sh get-docker.sh --mirror Aliyun
    else
        sh get-docker.sh
    fi
    rm -f get-docker.sh
fi

# ── 8. Post-install reminder (zero-prompt; skipped in CI or when ~/.secrets.env exists) ──
set +x
if [ "${CI:-}" != "true" ] && [ ! -s "$HOME/.secrets.env" ]; then
    cat <<'EOF'

==> Next step: restore ~/.secrets.env from Vaultwarden (Secure Note: dotfiles-secrets.env)
    bw login   # first time only (server already set to https://nodewarden.888521.top)
    export BW_SESSION="$(bw unlock --raw)"
    (umask 077 && bw get notes "dotfiles-secrets.env" > ~/.secrets.env)
    bw lock && unset BW_SESSION
    # Or populate manually from ~/.secrets.env.example
EOF
fi
