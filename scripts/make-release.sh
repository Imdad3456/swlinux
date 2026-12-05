#!/usr/bin/env bash
# Build the distributable release: application (scripts, tools, tests, docs, patches) + pinned runtime tarball.
# Contains only redistributable material: this project's code (see LICENSE), Wine runtime (LGPL-2.1+, with its
# patches and source references), Wine Gecko (MPL). No SOLIDWORKS/Microsoft binaries, no serials, no logs.
#   scripts/make-release.sh [runtime-tarball]      -> $SW_HOME/dist/solidworks-linux-<version>.tar.gz
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"; . "$HERE/config/runtime.conf"
STATE="${SW_HOME:-${SW_STATE:-$HOME/.local/share/solidworks-wine}}"
VER="$(cat "$HERE/VERSION")"; NAME="solidworks-linux-$VER"
RT="${1:-$STATE/dist/wine-$WINE_VERSION-sw$RUNTIME_REV-x86_64.tar.xz}"
OUT="$STATE/dist"; STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/$NAME/runtime" "$OUT"
git -C "$HERE" archive --format=tar HEAD | tar -C "$STAGE/$NAME" -xf -          # committed files only
[ -f "$RT" ] && cp "$RT" "$STAGE/$NAME/runtime/" || echo "warning: no runtime tarball ($RT); swlinux will build from source"
cat > "$STAGE/$NAME/runtime/SOURCES.md" <<EOF
# Runtime sources (LGPL-2.1-or-later)
- Wine: $WINE_GIT tag $WINE_TAG
- wine-staging: $STAGING_GIT tag $STAGING_TAG (all patchsets, patchinstall.py --all)
- This project's patches: patches/ (also inside the runtime at share/sw-patches)
- Build recipe: scripts/build-runtime.sh, config/runtime.conf
- Wine Gecko $( . "$HERE/config/runtime.conf"; echo 2.47.4 ): https://dl.winehq.org/wine/wine-gecko/ (MPL-2.0)
EOF
# sanity: no proprietary or personal material
if find "$STAGE/$NAME" -iname 'sldworks*' -o -iname '*.sldprt' -o -iname '*.msi' -o -iname 'SolidWorksSetup*' | grep -q .; then
  echo "refusing: proprietary file in release tree" >&2; exit 1; fi
if grep -rIlE '\b[0-9A-Z]{4}( ?[0-9A-Z]{4}){5}\b' "$STAGE/$NAME" --exclude-dir=runtime --exclude='*.patch' | grep -q .; then
  echo "warning: serial-like strings found (review):"; grep -rIlE '\b[0-9A-Z]{4}( ?[0-9A-Z]{4}){5}\b' "$STAGE/$NAME" --exclude-dir=runtime | head; fi
tar -C "$STAGE" -czf "$OUT/$NAME.tar.gz" "$NAME"
( cd "$OUT" && sha256sum "$NAME.tar.gz" > "$NAME.tar.gz.sha256" )
ls -la "$OUT/$NAME.tar.gz"; cat "$OUT/$NAME.tar.gz.sha256"
