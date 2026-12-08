#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ID="io.github.malek1303.merkurocalendar"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$REPO_DIR/package"
PLASMOIDS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids"
TARGET_DIR="$PLASMOIDS_DIR/$PLUGIN_ID"

DEV_MODE=false
NO_DEPS=false
NO_RESTART=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Install or link the Merkuro Calendar Plasma 6 widget ($PLUGIN_ID).

Options:
  --dev         Symlink package/ directly into ~/.local/share/plasma/plasmoids/ for live development
  --no-deps     Skip checking/installing Arch Linux packages via pacman
  --no-restart  Skip restarting plasma-plasmashell.service after installation
  -h, --help    Show this help message
EOF
}

for arg in "$@"; do
    case "$arg" in
        --dev) DEV_MODE=true ;;
        --no-deps) NO_DEPS=true ;;
        --no-restart) NO_RESTART=true ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage; exit 1 ;;
    esac
done

check_deps() {
    if ! command -v pacman >/dev/null 2>&1; then
        echo "[setup] pacman not found; skipping Arch package check."
        return 0
    fi

    local required=(merkuro kdepim-addons akonadi-calendar-tools)
    local missing=()
    for pkg in "${required[@]}"; do
        if ! pacman -Q "$pkg" >/dev/null 2>&1; then
            missing+=("$pkg")
        fi
    done

    if [[ ${#missing[@]} -eq 0 ]]; then
        echo "[setup] All Arch dependencies already installed."
    else
        echo "[setup] Missing packages: ${missing[*]}"
        sudo pacman -S --needed "${missing[@]}"
    fi
}

ensure_akonadi() {
    if ! command -v akonadictl >/dev/null 2>&1; then
        echo "[setup] Warning: akonadictl not found in PATH."
        return 0
    fi

    if akonadictl status >/dev/null 2>&1; then
        echo "[setup] Akonadi server is already running."
    else
        echo "[setup] Starting Akonadi server..."
        akonadictl start || echo "[setup] Warning: failed to start Akonadi automatically."
    fi
}

install_plasmoid() {
    mkdir -p "$PLASMOIDS_DIR"

    if [[ "$DEV_MODE" == true ]]; then
        if [[ -e "$TARGET_DIR" && ! -L "$TARGET_DIR" ]]; then
            kpackagetool6 --type Plasma/Applet --remove "$PLUGIN_ID" >/dev/null 2>&1 || rm -rf "$TARGET_DIR"
        fi
        ln -sfn "$PKG_DIR" "$TARGET_DIR"
        echo "[setup] Linked development package: $TARGET_DIR -> $PKG_DIR"
    else
        if [[ -L "$TARGET_DIR" ]]; then
            rm -f "$TARGET_DIR"
        fi

        if kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
            echo "[setup] Upgrading existing widget $PLUGIN_ID..."
            kpackagetool6 --type Plasma/Applet --upgrade "$PKG_DIR"
        else
            echo "[setup] Installing widget $PLUGIN_ID..."
            kpackagetool6 --type Plasma/Applet --install "$PKG_DIR"
        fi
    fi
}

refresh_plasma() {
    if command -v kbuildsycoca6 >/dev/null 2>&1; then
        echo "[setup] Rebuilding KDE sycoca cache..."
        kbuildsycoca6 --noincremental >/dev/null 2>&1 || kbuildsycoca6 || true
    fi

    if [[ "$NO_RESTART" == true ]]; then
        echo "[setup] Skipping Plasma Shell restart (--no-restart)."
        return 0
    fi

    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell.service >/dev/null 2>&1; then
        echo "[setup] Restarting plasma-plasmashell.service..."
        systemctl --user restart plasma-plasmashell.service
    else
        echo "[setup] plasma-plasmashell.service is not active; skipping restart."
    fi
}

if [[ "$NO_DEPS" == false ]]; then
    check_deps
fi

ensure_akonadi
install_plasmoid
refresh_plasma

echo "[setup] Done! Verify with: kpackagetool6 --list --type Plasma/Applet | grep $PLUGIN_ID"
