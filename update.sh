#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ID="io.github.malek1303.merkurocalendar"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$REPO_DIR/package"
PLASMOIDS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids"
TARGET_DIR="$PLASMOIDS_DIR/$PLUGIN_ID"

NO_PULL=false
NO_RESTART=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Pull updates, run unit tests, upgrade $PLUGIN_ID, and reload Plasma Shell
while preserving existing Plasmoid.configuration settings.

Options:
  --no-pull     Skip git pull --ff-only
  --no-restart  Skip restarting plasma-plasmashell.service
  -h, --help    Show this help message
EOF
}

for arg in "$@"; do
    case "$arg" in
        --no-pull) NO_PULL=true ;;
        --no-restart) NO_RESTART=true ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage; exit 1 ;;
    esac
done

cd "$REPO_DIR"

if [[ "$NO_PULL" == false ]] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
        if [[ -z "$(git status --porcelain)" ]]; then
            echo "[update] Pulling latest commits..."
            git pull --ff-only
        else
            echo "[update] Working tree has local changes; skipping git pull."
        fi
    else
        echo "[update] No Git upstream configured; skipping git pull."
    fi
fi

echo "[update] Running unit tests..."
python3 -m unittest discover -s tests -v

if [[ -L "$TARGET_DIR" ]]; then
    echo "[update] Dev symlink active at $TARGET_DIR; preserving symlink."
elif kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
    echo "[update] Upgrading $PLUGIN_ID..."
    kpackagetool6 --type Plasma/Applet --upgrade "$PKG_DIR"
else
    echo "[update] Widget not installed yet; installing $PLUGIN_ID..."
    kpackagetool6 --type Plasma/Applet --install "$PKG_DIR"
fi

if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || kbuildsycoca6 || true
fi

if [[ "$NO_RESTART" == false ]] && command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell.service >/dev/null 2>&1; then
    echo "[update] Restarting plasma-plasmashell.service..."
    systemctl --user restart plasma-plasmashell.service
fi

echo "[update] Update complete."
