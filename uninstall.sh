#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ID="io.github.malek1303.merkurocalendar"
PLASMOIDS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids"
TARGET_DIR="$PLASMOIDS_DIR/$PLUGIN_ID"
NO_RESTART=false

for arg in "$@"; do
    case "$arg" in
        --no-restart) NO_RESTART=true ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--no-restart]"
            exit 0
            ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

if [[ -L "$TARGET_DIR" ]]; then
    rm -f "$TARGET_DIR"
    echo "[uninstall] Removed symlink $TARGET_DIR."
elif kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Applet --remove "$PLUGIN_ID"
    echo "[uninstall] Removed $PLUGIN_ID via kpackagetool6."
elif [[ -d "$TARGET_DIR" ]]; then
    rm -rf "$TARGET_DIR"
    echo "[uninstall] Removed directory $TARGET_DIR."
else
    echo "[uninstall] $PLUGIN_ID is not currently installed."
fi

if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || kbuildsycoca6 || true
fi

if [[ "$NO_RESTART" == false ]] && command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell.service >/dev/null 2>&1; then
    echo "[uninstall] Restarting plasma-plasmashell.service..."
    systemctl --user restart plasma-plasmashell.service
fi

echo "[uninstall] Done."
