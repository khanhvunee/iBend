#!/usr/bin/env bash
set -euo pipefail

export THEOS="${THEOS:-$HOME/theos}"
if [ ! -d "$THEOS" ]; then
    echo "[ERROR] THEOS not found at $THEOS. Run ./scripts/setup_theos_wsl.sh first."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

echo "[iBend] Building Rootless .deb (iOS 15-16 arm64)..."
make clean
make package FINALPACKAGE=1

echo ""
echo "[OK] Package generated under: $PROJECT_DIR/packages/"
ls -la "$PROJECT_DIR/packages/"
