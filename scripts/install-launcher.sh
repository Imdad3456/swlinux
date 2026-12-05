#!/usr/bin/env bash
# Install the SOLIDWORKS launcher next to the prefix and point desktop/menu entries and file
# associations at it (instead of the plain-`wine` entries winemenubuilder generated, which bypass
# the ntsync-hiding wrapper).
#   scripts/install-launcher.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
STATE="${SW_STATE:-$HOME/.local/share/solidworks-wine}"
BIN="$STATE/bin"
APPS="$HOME/.local/share/applications"
mkdir -p "$BIN" "$STATE/logs" "$APPS"

install -m 755 "$HERE/scripts/sw-env.sh" "$BIN/sw-env.sh"
cat > "$BIN/solidworks" <<'EOF'
#!/usr/bin/env bash
# SOLIDWORKS 2026 launcher (installed by install-launcher.sh).
#   solidworks [file ...]     SW_LOG=1 solidworks   -> log in ~/.local/share/solidworks-wine/logs
set -uo pipefail
BIN="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
W="$BIN/sw-env.sh"
EXE='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\SLDWORKS.exe'
args=()
for f in "$@"; do
  case "$f" in file://*) f="$(python3 -I -c 'import sys,urllib.parse;print(urllib.parse.unquote(sys.argv[1][7:]))' "$f")";; esac
  args+=("$("$W" winepath -w "$f")")
done
if [ "${SW_LOG:-0}" = 1 ]; then
  LOG="$(dirname "$BIN")/logs/solidworks-$(date +%Y%m%d-%H%M%S).log"
  WINEDEBUG="${WINEDEBUG:-err+all,warn+module}" exec "$W" wine "$EXE" "${args[@]}" >"$LOG" 2>&1
fi
exec "$W" wine "$EXE" "${args[@]}" >/dev/null 2>&1
EOF
chmod 755 "$BIN/solidworks"

ICON="$(ls "$HOME"/.local/share/icons/hicolor/256x256/apps/*_i386_SldWorks.0.png 2>/dev/null | head -1)"
ICON="${ICON:-$(ls "$HOME"/.local/share/icons/hicolor/*/apps/*_i386_SldWorks.0.png 2>/dev/null | tail -1)}"
ICON_NAME="$(basename "${ICON:-sldworks}" .png)"

# MIME types for SOLIDWORKS documents
mkdir -p "$HOME/.local/share/mime/packages"
cat > "$HOME/.local/share/mime/packages/solidworks-wine.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-solidworks-part"><comment>SOLIDWORKS Part</comment><glob pattern="*.sldprt" case-sensitive="false"/></mime-type>
  <mime-type type="application/x-solidworks-assembly"><comment>SOLIDWORKS Assembly</comment><glob pattern="*.sldasm" case-sensitive="false"/></mime-type>
  <mime-type type="application/x-solidworks-drawing"><comment>SOLIDWORKS Drawing</comment><glob pattern="*.slddrw" case-sensitive="false"/></mime-type>
</mime-info>
EOF
update-mime-database "$HOME/.local/share/mime" >/dev/null 2>&1 || true

DESKTOP_ENTRY="[Desktop Entry]
Type=Application
Name=SOLIDWORKS 2026
GenericName=3D CAD
Comment=SOLIDWORKS 2026 Student Edition (Wine)
Exec=$BIN/solidworks %F
Icon=$ICON_NAME
Terminal=false
Categories=Graphics;Engineering;3DGraphics;
MimeType=application/x-solidworks-part;application/x-solidworks-assembly;application/x-solidworks-drawing;
StartupWMClass=sldworks.exe
StartupNotify=true"
printf '%s\n' "$DESKTOP_ENTRY" > "$APPS/solidworks-2026.desktop"

# Replace winemenubuilder's plain-wine entries (originals kept in $STATE/winemenubuilder-backup)
BK="$STATE/winemenubuilder-backup"; mkdir -p "$BK"
for f in "$APPS"/wine-extension-sldprt.desktop "$APPS"/wine-extension-sldasm.desktop "$APPS"/wine-extension-slddrw.desktop \
         "$APPS/wine/Programs/SOLIDWORKS 2026/SOLIDWORKS Design 2026.desktop"; do
  [ -f "$f" ] && mv "$f" "$BK/" && echo "moved to backup: $(basename "$f")"
done
if [ -d "$HOME/Desktop" ]; then
  [ -f "$HOME/Desktop/SOLIDWORKS Design 2026.desktop" ] && mv "$HOME/Desktop/SOLIDWORKS Design 2026.desktop" "$BK/"
  printf '%s\n' "$DESKTOP_ENTRY" > "$HOME/Desktop/solidworks-2026.desktop"
  chmod 755 "$HOME/Desktop/solidworks-2026.desktop"
fi
for t in part assembly drawing; do
  xdg-mime default solidworks-2026.desktop "application/x-solidworks-$t" 2>/dev/null || true
done
update-desktop-database "$APPS" >/dev/null 2>&1 || true
echo "launcher: $BIN/solidworks"
echo "menu:     $APPS/solidworks-2026.desktop (icon: $ICON_NAME)"
