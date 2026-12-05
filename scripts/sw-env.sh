#!/usr/bin/env bash
# Run a command in the SOLIDWORKS Wine environment.
#   scripts/sw-env.sh wine <args>      scripts/sw-env.sh winetricks -q <verb>
# - Isolated prefix (default ~/.local/share/solidworks-wine/prefix, override SW_PREFIX)
# - Hides /dev/ntsync inside a bubblewrap namespace (Wine falls back to server-side
#   sync; ntsync asserted under .NET load per solidworks-wine FIXES.md).
#   Set SW_NTSYNC=1 to keep ntsync.
# Every command (including `wineserver -k`) must go through this wrapper so all
# processes share the same wineserver.
set -euo pipefail

SW_PREFIX="${SW_PREFIX:-$HOME/.local/share/solidworks-wine/prefix}"
SW_STATE="$(dirname "$SW_PREFIX")"
export WINEPREFIX="$SW_PREFIX"
export WINEARCH=win64
export WINEDEBUG="${WINEDEBUG:--all}"
# winemenubuilder: off, it creates plain-`wine` menu entries that bypass this wrapper
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}winemenubuilder.exe=d"
mkdir -p "$SW_STATE"

[ $# -ge 1 ] || { echo "usage: $0 <command> [args...]" >&2; exit 2; }

if [ "${SW_NTSYNC:-0}" = 1 ] || [ ! -e /dev/ntsync ]; then
  exec "$@"
fi

NOSYNC="$SW_STATE/.no-ntsync"
[ -e "$NOSYNC" ] || { : > "$NOSYNC"; chmod 000 "$NOSYNC"; }

# Patched unix-side libraries (scripts/build-wine-patches.sh), bind-mounted over the system copies
# inside this namespace only. Skipped if the system file changed since the build (Wine update).
BINDS=()
for so in "$SW_STATE"/so/*.so; do
  [ -f "$so" ] || continue
  sys="/usr/lib/wine/x86_64-unix/$(basename "$so")"
  if [ -f "$sys" ] && [ "$(sha256sum "$sys" | cut -d' ' -f1)" = "$(cat "$so.base-sha256" 2>/dev/null)" ]; then
    BINDS+=(--ro-bind "$so" "$sys")
  else
    echo "sw-env: system $(basename "$so") changed since the patched build; run scripts/build-wine-patches.sh" >&2
  fi
done

exec bwrap --dev-bind / / --bind "$NOSYNC" /dev/ntsync "${BINDS[@]}" --die-with-parent -- "$@"
