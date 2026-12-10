#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ID="netProcessMonitor"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins"
TARGET_PATH="$CONFIG_DIR/$PLUGIN_ID"

echo "==> Checking dependencies..."
if ! command -v python3 >/dev/null 2>&1; then
    echo "Error: python3 is required." >&2
    exit 1
fi

NETHOGS_BIN="$(command -v nethogs || true)"
for candidate in /usr/sbin/nethogs /usr/bin/nethogs /sbin/nethogs; do
    if [[ -z "$NETHOGS_BIN" && -x "$candidate" ]]; then
        NETHOGS_BIN="$candidate"
    fi
done

if [[ -z "$NETHOGS_BIN" ]]; then
    echo "Error: nethogs is not installed." >&2
    echo "Install it first:"
    echo "  Ubuntu/Debian: sudo apt install -y nethogs"
    echo "  Arch Linux:    sudo pacman -S nethogs"
    echo "  Fedora:        sudo dnf install -y nethogs"
    exit 1
fi

echo "==> Found nethogs at: $NETHOGS_BIN"
CURRENT_CAPS="$(getcap "$NETHOGS_BIN" 2>/dev/null || true)"
if [[ "$CURRENT_CAPS" != *"cap_net_admin"* || "$CURRENT_CAPS" != *"cap_net_raw"* || "$CURRENT_CAPS" != *"cap_dac_read_search"* || "$CURRENT_CAPS" != *"cap_sys_ptrace"* ]]; then
    echo "==> Granting packet capture & process lookup capabilities to $NETHOGS_BIN (requires sudo)..."
    sudo setcap "cap_net_admin,cap_net_raw,cap_dac_read_search,cap_sys_ptrace=eip" "$NETHOGS_BIN"
else
    echo "==> Capabilities already configured: $CURRENT_CAPS"
fi

echo "==> Linking plugin to $TARGET_PATH..."
mkdir -p "$CONFIG_DIR"
chmod +x "$REPO_DIR/scripts/nethogs_monitor.py"
ln -sfn "$REPO_DIR" "$TARGET_PATH"

if command -v dms >/dev/null 2>&1; then
    echo "==> Registering plugin with running DMS session..."
    dms ipc call plugin-scan scan >/dev/null 2>&1 || true
    dms ipc call plugin-scan rescan "$PLUGIN_ID" >/dev/null 2>&1 || true
    dms ipc call plugins enable "$PLUGIN_ID" >/dev/null 2>&1 || true
fi

echo ""
echo "Done! Add 'Network Monitor by App' (netProcessMonitor) to your DankBar in DMS Settings."
