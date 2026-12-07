#!/bin/bash
# Construit Netflix Desktop et l'installe dans /Applications (sans laisser de copie ailleurs).
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
rm -rf "$ROOT/build"

bash "$ROOT/scripts/build-app.sh" "$WORK" "$1" "$2"

echo "→ Installation dans Applications…"
pkill -x CineMac 2>/dev/null || true
pkill -x NetflixAPP 2>/dev/null || true
pkill -x NetflixDesktop 2>/dev/null || true
rm -rf "/Applications/CineMac.app" "/Applications/Netflix APP.app" "/Applications/Netflix Desktop.app"
ditto "$WORK/Netflix Desktop.app" "/Applications/Netflix Desktop.app"
xattr -dr com.apple.quarantine "/Applications/Netflix Desktop.app" 2>/dev/null || true
touch "/Applications/Netflix Desktop.app"

echo "✅ Netflix Desktop est installé. Ouverture…"
open "/Applications/Netflix Desktop.app"
