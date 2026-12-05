#!/usr/bin/env bash
# Unpack the SOLIDWORKS Installation Manager SFX into the prefix (C:\swdist\...) without
# running the WinZip GUI, then install the WebView2 runtime it bundles.
# Usage: scripts/stage-installer.sh [path/to/SolidWorksSetup.exe]
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
SFX="${1:-$HOME/Downloads/SolidWorksSetup.exe}"
mkdir -p "$HERE/logs"
LOG="$HERE/logs/stage-installer-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
[ -f "$SFX" ] || { echo "installer not found: $SFX" >&2; exit 1; }

# Read version from the bundled manifest
SUITE="$(unzip -p "$SFX" 'sldim?sldim.xml' | grep -oP '(?<=<SuiteName>)[^<]+' | head -1)"
echo "Suite: $SUITE"; sha256sum "$SFX"
TAG="$(echo "$SUITE" | sed -E 's/SOLIDWORKS ([0-9]+) SP0?([0-9.]+)/SOLIDWORKS_\1_sp0\2/')"
DEST="$PREFIX/drive_c/swdist/$TAG"
echo "Staging to $DEST"

if [ ! -f "$DEST/sldim/sldIM.exe" ]; then
  mkdir -p "$DEST"
  7z x -y -o"$DEST" "$SFX" >/dev/null
  # Entries stored as 'sldim\file' come out with literal backslashes: move them into sldim/
  shopt -s nullglob
  for f in "$DEST"/sldim\\*; do mv "$f" "$DEST/sldim/${f##*\\}"; done
fi
ls "$DEST/sldim" | head -20

step_wv2() {
  if "$W" wine reg query 'HKLM\Software\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' /v pv 2>/dev/null | grep -q pv; then
    echo "WebView2 already installed:"; "$W" wine reg query 'HKLM\Software\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' /v pv
    return
  fi
  echo "Installing bundled WebView2 runtime (silent)..."
  "$W" wine "$DEST/sldim/MicrosoftEdgeWebView2RuntimeInstallerX64.exe" /silent /install || echo "installer exit=$?"
  # NOTE: no `wineserver -w` here: the EdgeUpdate service never exits, so it would hang forever.
  "$W" wine reg query 'HKLM\Software\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' /v pv || echo "WebView2 registry key NOT found"
  ls "$PREFIX/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application" 2>/dev/null || true
}
step_wv2

# Stop Edge auto-update services (they never exit and try to update WebView2 under us)
for svc in edgeupdate edgeupdatem; do
  "$W" wine reg add "HKLM\\System\\CurrentControlSet\\Services\\$svc" /v Start /t REG_DWORD /d 4 /f >/dev/null 2>&1 || true
done

# The WebView2 installer can queue a delete-on-reboot; never run wineboot -r. Clear it.
"$W" wine reg delete 'HKLM\System\CurrentControlSet\Control\Session Manager' /v PendingFileRenameOperations /f 2>/dev/null || true
echo "sldIM: C:\\swdist\\$TAG\\sldim\\sldIM.exe"
"$W" wineserver -k
