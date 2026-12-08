#!/usr/bin/env bash
# Install the fortnite-linux-stw helpers into ~/.local/bin (or $1).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="${1:-$HOME/.local/bin}"

mkdir -p "$DEST"

install -m 0755 "$HERE/src/fortnite-fix.sh"    "$DEST/fortnite-fix"
install -m 0755 "$HERE/src/fortnite-heroic.sh" "$DEST/fortnite-heroic"

echo "installed:"
echo "  $DEST/fortnite-fix"
echo "  $DEST/fortnite-heroic"

case ":$PATH:" in
  *":$DEST:"*) ;;
  *) echo "warning: $DEST is not in your PATH" >&2 ;;
esac
