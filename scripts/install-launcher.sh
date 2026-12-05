#!/usr/bin/env bash
# Install the SOLIDWORKS launcher next to the prefix and point desktop/menu entries and file
# associations at it (instead of the plain-`wine` entries winemenubuilder generated, which bypass
# the ntsync-hiding wrapper).
#   scripts/install-launcher.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
STATE="${SW_HOME:-${SW_STATE:-$HOME/.local/share/solidworks-wine}}"; SW_STATE="$STATE"
BIN="$STATE/bin"
APPS="$HOME/.local/share/applications"
mkdir -p "$BIN" "$STATE/logs" "$APPS"

install -m 755 "$HERE/scripts/sw-env.sh" "$BIN/sw-env.sh"
install -m 755 "$HERE/scripts/session-reaper.sh" "$BIN/session-reaper"
# write to a new file and rename: a running launcher (bash reads scripts incrementally) keeps the old inode
cat > "$BIN/solidworks.new" <<'EOF'
#!/usr/bin/env bash
# SOLIDWORKS 2026 launcher (installed by install-launcher.sh).
#   solidworks [file ...]     SW_LOG=1 solidworks   -> log in ~/.local/share/solidworks-wine/logs
set -uo pipefail
BIN="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
W="$BIN/sw-env.sh"
EXE='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\SLDWORKS.exe'
args=()
# Single instance: hand files to a running SOLIDWORKS instead of starting another one.
if [ $# -gt 0 ] && [ -f "$("$W" bash -c 'echo $WINEPREFIX')/drive_c/swtools/swopen.exe" ]; then
  for p in $(pgrep -if 'SLDWORKS.exe' 2>/dev/null); do
    case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*)
      wargs=(); for f in "$@"; do case "$f" in file://*) f="$(python3 -I -c 'import sys,urllib.parse;print(urllib.parse.unquote(sys.argv[1][7:]))' "$f")";; esac; wargs+=("$("$W" winepath -w "$f")"); done
      "$W" wine 'C:\swtools\swopen.exe' "${wargs[@]}" >/dev/null 2>&1 && exit 0 ;;
    esac
  done
fi
for f in "$@"; do
  case "$f" in file://*) f="$(python3 -I -c 'import sys,urllib.parse;print(urllib.parse.unquote(sys.argv[1][7:]))' "$f")";; esac
  args+=("$("$W" winepath -w "$f")")
done
# Neutral working directory: Wine programs may write files (e.g. recent-document shortcuts) into the cwd;
# never let that be the user's home or a project folder.
cd "$("$W" bash -c 'echo $WINEPREFIX')/drive_c" 2>/dev/null || true
if [ "${SW_LOG:-0}" = 1 ]; then
  LOG="$(dirname "$BIN")/logs/solidworks-$(date +%Y%m%d-%H%M%S).log"
  WINEDEBUG="${WINEDEBUG:-err+all,warn+module}" "$W" wine "$EXE" "${args[@]}" >"$LOG" 2>&1
else
  "$W" wine "$EXE" "${args[@]}" >/dev/null 2>&1
fi
rc=$?
# SOLIDWORKS has exited: end the Wine session (services, network listeners) once nothing else runs in it.
[ -x "$BIN/session-reaper" ] && setsid -f "$BIN/session-reaper" >/dev/null 2>&1 </dev/null
exit $rc
EOF
chmod 755 "$BIN/solidworks.new"; mv -f "$BIN/solidworks.new" "$BIN/solidworks"
chmod 755 "$BIN/solidworks"

# Compile swopen.exe (single-instance file opening) inside the prefix when SOLIDWORKS is installed
PFX="$STATE/prefix"; SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
if [ -f "$PFX/drive_c/Program Files/SOLIDWORKS Corp/SOLIDWORKS/api/redist/SolidWorks.Interop.sldworks.dll" ]; then
  mkdir -p "$PFX/drive_c/swtools"; cp "$HERE/tools/swopen/swopen.cs" "$PFX/drive_c/swtools/"
  "$BIN/sw-env.sh" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtools\swopen.exe' \
    "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" \
    'C:\swtools\swopen.cs' >/dev/null 2>&1 && echo "swopen.exe built (single-instance file opening)"
fi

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

# Control panel / installer entry
APPDIR="$(cd "$(dirname "$0")/.." && pwd)"
[ -x "$SW_STATE/app/current/swlinux-gui" ] && APPDIR="$SW_STATE/app/current"
cat > "$APPS/solidworks-linux-setup.desktop" <<EOD
[Desktop Entry]
Type=Application
Name=SOLIDWORKS Linux Setup
Comment=Install, repair, configure and back up SOLIDWORKS on Linux
Exec=$APPDIR/swlinux-gui
Icon=$ICON_NAME
Terminal=false
Categories=Settings;Engineering;
EOD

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
