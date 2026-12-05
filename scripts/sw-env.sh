#!/usr/bin/env bash
# Run a command in the SOLIDWORKS Wine environment.
#   sw-env.sh wine <args>      sw-env.sh winetricks -q <verb>      sw-env.sh wineserver -k
# Every Wine process for SOLIDWORKS must go through this wrapper so they share one wineserver and one config.
#
# Layout (all overridable):
#   SW_HOME     data dir (runtimes, prefix, backups, logs)   default ~/.local/share/solidworks-wine
#   SW_PREFIX   Wine prefix                                     default $SW_HOME/prefix
#   settings    ~/.config/solidworks-linux/settings.conf (written by `swlinux settings`)
# Runtime: $SW_HOME/runtime-current -> runtimes/wine-<ver>-sw<rev> (pinned, patches compiled in). Without it the
# system Wine is used together with the per-file overlays from build-wine-patches.sh (legacy mode).
# SW_RUNTIME=system forces legacy mode; SW_RUNTIME=/path/to/runtime uses that runtime.
set -euo pipefail

SW_HOME="${SW_HOME:-${SW_STATE:-$HOME/.local/share/solidworks-wine}}"
SETTINGS="${SW_SETTINGS:-${XDG_CONFIG_HOME:-$HOME/.config}/solidworks-linux/settings.conf}"
# shellcheck disable=SC1090
[ -f "$SETTINGS" ] && . "$SETTINGS"
SW_PREFIX="${SW_PREFIX:-$SW_HOME/prefix}"

export WINEPREFIX="$SW_PREFIX"
export WINEARCH=win64
export WINEDEBUG="${WINEDEBUG:--all}"
# winemenubuilder: off, it creates plain-`wine` menu entries that bypass this wrapper
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}winemenubuilder.exe=d"
mkdir -p "$SW_HOME"

RUNTIME=""
if [ "${SW_RUNTIME:-}" = system ]; then :
elif [ -n "${SW_RUNTIME:-}" ] && [ -x "$SW_RUNTIME/bin/wine" ]; then RUNTIME="$SW_RUNTIME"
elif [ -x "$SW_HOME/runtime-current/bin/wine" ]; then RUNTIME="$(readlink -f "$SW_HOME/runtime-current")"; fi
if [ -n "$RUNTIME" ]; then
  export PATH="$RUNTIME/bin:$PATH"
  export WINESERVER="$RUNTIME/bin/wineserver" WINELOADER="$RUNTIME/bin/wine"
fi

# GPU selection (settings: SW_GPU=auto|integrated|discrete|nvidia)
case "${SW_GPU:-auto}" in
  discrete)   export DRI_PRIME=1 ;;
  nvidia)     export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only ;;
  integrated) export DRI_PRIME=0 ;;
esac

[ $# -ge 1 ] || { echo "usage: $0 <command> [args...]" >&2; exit 2; }

# bubblewrap namespace: hide /dev/ntsync unless SW_NTSYNC=1 (in-process ntsync asserted in wineserver under
# .NET load), and in legacy mode bind the patched unix libraries over the system copies.
if ! command -v bwrap >/dev/null; then
  [ "${SW_NTSYNC:-0}" = 1 ] || [ ! -e /dev/ntsync ] || echo "sw-env: bubblewrap missing; ntsync stays visible" >&2
  exec "$@"
fi
BW=(--dev-bind / / --die-with-parent)
if [ "${SW_NTSYNC:-0}" != 1 ] && [ -e /dev/ntsync ]; then
  NOSYNC="$SW_HOME/.no-ntsync"; [ -e "$NOSYNC" ] || { : > "$NOSYNC"; chmod 000 "$NOSYNC"; }
  BW+=(--bind "$NOSYNC" /dev/ntsync)
fi
if [ -z "$RUNTIME" ]; then
  for so in "$SW_HOME"/so/*.so; do
    [ -f "$so" ] || continue
    sys="/usr/lib/wine/x86_64-unix/$(basename "$so")"
    if [ -f "$sys" ] && [ "$(sha256sum "$sys" | cut -d' ' -f1)" = "$(cat "$so.base-sha256" 2>/dev/null)" ]; then
      BW+=(--ro-bind "$so" "$sys")
    else
      echo "sw-env: system $(basename "$so") changed since the patched build; run build-wine-patches.sh" >&2
    fi
  done
fi
exec bwrap "${BW[@]}" -- "$@"
