#!/usr/bin/env bash
# Start the SOLIDWORKS Installation Manager in the isolated prefix with logging.
# Usage: scripts/run-sldim.sh [path-to-sldIM.exe-inside-prefix]
# Logs: logs/sldim-<ts>.log (WINEDEBUG=err+all,warn+module). Serial numbers typed into the
# GUI are not written by Wine's err channel, but review before sharing logs anyway.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
mkdir -p "$HERE/logs"
LOG="$HERE/logs/sldim-$(date +%Y%m%d-%H%M%S).log"
EXE="${1:-C:\\swdist\\SOLIDWORKS_2026_sp05.2\\sldim\\sldIM.exe}"

"$W" wine reg delete 'HKLM\System\CurrentControlSet\Control\Session Manager' /v PendingFileRenameOperations /f >/dev/null 2>&1 || true
echo "log: $LOG"
WINEDEBUG="${WINEDEBUG:-err+all,warn+module}" "$W" wine "$EXE" >"$LOG" 2>&1 &
echo "pid: $!"
