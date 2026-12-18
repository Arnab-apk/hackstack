#!/usr/bin/env bash
# Install the `hack` command into ~/.local/bin (or a directory you pass).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-$HOME/.local/bin}"

mkdir -p "$TARGET"
chmod +x "$HERE/bin/hack" "$HERE/lib/board.py"
ln -sf "$HERE/bin/hack" "$TARGET/hack"

echo "Installed: $TARGET/hack -> $HERE/bin/hack"
case ":$PATH:" in
  *":$TARGET:"*) ;;
  *) echo "Note: $TARGET is not in your PATH. Add it: export PATH=\"$TARGET:\$PATH\"" ;;
esac
echo "Try: hack doctor"
