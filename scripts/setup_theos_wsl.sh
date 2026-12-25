#!/usr/bin/env bash
set -euo pipefail

# Cài đặt Theos + iOS 16.5 SDK + ldid vào ~/theos trong WSL Ubuntu
if [ ! -d "$HOME/theos" ]; then
    echo "[1/3] Cloning Theos into $HOME/theos..."
    git clone --recursive https://github.com/theos/theos.git "$HOME/theos"
else
    echo "[1/3] Theos already exists at $HOME/theos"
fi

if ! command -v ldid >/dev/null 2>&1 && [ ! -x "$HOME/theos/toolchain/linux/iphone/bin/ldid" ]; then
    echo "[2/3] Installing ldid & toolchain dependencies..."
    sudo apt-get update
    sudo apt-get install -y fakeroot ldid xz-utils zip curl
fi

SDK_DIR="$HOME/theos/sdks/iPhoneOS16.5.sdk"
if [ ! -d "$SDK_DIR" ]; then
    echo "[3/3] Downloading iPhoneOS16.5.sdk into $HOME/theos/sdks/..."
    mkdir -p "$HOME/theos/sdks"
    curl -L "https://github.com/theos/sdks/releases/latest/download/iPhoneOS16.5.sdk.tar.xz" -o /tmp/iPhoneOS16.5.sdk.tar.xz
    tar -xf /tmp/iPhoneOS16.5.sdk.tar.xz -C "$HOME/theos/sdks"
    rm -f /tmp/iPhoneOS16.5.sdk.tar.xz
else
    echo "[3/3] iPhoneOS16.5.sdk already present."
fi

echo ""
echo "[OK] Theos setup complete! Add to ~/.bashrc if needed:"
echo "  export THEOS=$HOME/theos"
