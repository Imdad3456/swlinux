#!/usr/bin/env bash
# Launch SOLIDWORKS 2026 in the isolated prefix.
#   scripts/run-solidworks.sh [file.SLDPRT ...]
# Env: SW_LOG=1        write logs/solidworks-<ts>.log (WINEDEBUG=err+all,warn+module,+loaddll)
#      WINEDEBUG=...   override channels
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
EXE='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\SLDWORKS.exe'

args=()
for f in "$@"; do args+=("$("$W" winepath -w "$f")"); done

if [ "${SW_LOG:-0}" = 1 ]; then
  mkdir -p "$HERE/logs"
  LOG="$HERE/logs/solidworks-$(date +%Y%m%d-%H%M%S).log"
  echo "log: $LOG"
  WINEDEBUG="${WINEDEBUG:-err+all,warn+module,+loaddll}" exec "$W" wine "$EXE" "${args[@]}" >"$LOG" 2>&1
else
  exec "$W" wine "$EXE" "${args[@]}"
fi
