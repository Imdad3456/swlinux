#!/usr/bin/env bash
# Build and run the SOLIDWORKS API tests against a running SOLIDWORKS (started if needed).
#   tests/swtest/run.sh            results in logs/swtest-<ts>.txt and C:\swtests\
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
W="$HERE/scripts/sw-env.sh"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
OUT="$PREFIX/drive_c/swtests"; mkdir -p "$OUT" "$HERE/logs"
SW='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
CSC='C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
cp "$HERE/tests/swtest/swtest.cs" "$OUT/swtest.cs"

"$W" wine "$CSC" /nologo /platform:x64 /target:exe /out:'C:\swtests\swtest.exe' \
  /link:"$SW\\api\\redist\\SolidWorks.Interop.sldworks.dll" /link:"$SW\\api\\redist\\SolidWorks.Interop.swconst.dll" \
  'C:\swtests\swtest.cs' 2>/dev/null | tr -d '\r' | grep -vE '^\s*$' || true
[ -f "$OUT/swtest.exe" ] || { echo "compile failed"; exit 2; }

if [ "${SW_TEST_NO_LAUNCH:-0}" != 1 ] && ! pgrep -f 'SOLIDWORKS Corp.SOLIDWORKS.SLDWORKS.exe' >/dev/null; then
  echo "starting SOLIDWORKS..."; ("$HOME/.local/share/solidworks-wine/bin/solidworks" &); sleep 60
fi

LOG="$HERE/logs/swtest-$(date +%Y%m%d-%H%M%S).txt"
WINEDEBUG=-all timeout 900 "$W" wine 'C:\swtests\swtest.exe' "$@" 2>/dev/null | tr -d '\r' | tee "$LOG"
rc=${PIPESTATUS[0]}

# Viewport image: fail if (almost) uniform, e.g. a black 3D view
if [ -f "$OUT/block-iso.png" ]; then
  python3 -I "$HERE/tests/swtest/check-export.py" "$OUT/block-iso.png" | tee -a "$LOG"
fi
echo "log: $LOG"
exit $rc
