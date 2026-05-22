#!/bin/bash
set -e

DOMAIN="nstsdc.org"

echo "→ Installing cloudflared..."

OS=$(uname -s)
ARCH=$(uname -m)

if [[ "$OS" == "Darwin" ]]; then
    if command -v brew &>/dev/null; then
        brew install cloudflared
    else
        echo "Homebrew not found. Install it from https://brew.sh first."
        exit 1
    fi
elif [[ "$OS" == "Linux" ]]; then
    if [[ "$ARCH" == "x86_64" ]]; then
        curl -fsSL https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb -o /tmp/cloudflared.deb
        sudo dpkg -i /tmp/cloudflared.deb
        rm /tmp/cloudflared.deb
    elif [[ "$ARCH" == "aarch64" ]]; then
        curl -fsSL https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64.deb -o /tmp/cloudflared.deb
        sudo dpkg -i /tmp/cloudflared.deb
        rm /tmp/cloudflared.deb
    else
        echo "Unsupported architecture: $ARCH"
        exit 1
    fi
else
    echo "Unsupported OS: $OS"
    echo "Download cloudflared manually from https://github.com/cloudflare/cloudflared/releases"
    exit 1
fi

echo "→ Configuring SSH..."

SSH_CONFIG="$HOME/.ssh/config"
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

# Check if entry already exists
if grep -q "$DOMAIN" "$SSH_CONFIG" 2>/dev/null; then
    echo "  SSH config already has $DOMAIN entry, skipping."
else
    cat >> "$SSH_CONFIG" <<EOF

# NST Workshop boxes
Host *.$DOMAIN
    ProxyCommand cloudflared access ssh --hostname %h
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    ServerAliveInterval 30
    ServerAliveCountMax 3
EOF
    chmod 600 "$SSH_CONFIG"
    echo "  SSH config updated."
fi

echo ""
echo "Done! You can now connect with:"
echo "  ssh <your-username>@<your-username>.$DOMAIN"

