#!/usr/bin/env bash
# Run the extended feature tests against a running SOLIDWORKS, with a watchdog: if the run exceeds the limit,
# the SOLIDWORKS session is force-closed (a stuck API call otherwise leaves "SOLIDWORKS is busy" on screen).
#   tests/swtest/features.sh [--experimental]      SW_FEATURES_TIMEOUT=600
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
P="$("$W" bash -c 'echo $WINEPREFIX')"; SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
mkdir -p "$P/drive_c/swtests"; cp "$HERE/tests/swtest/features.cs" "$P/drive_c/swtests/"
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\features.exe' \
  /r:Microsoft.CSharp.dll /r:System.Core.dll "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\features.cs' >/dev/null 2>&1
mkdir -p "$HERE/logs"; LOG="$HERE/logs/features-$(date +%Y%m%d-%H%M%S).txt"
WINEDEBUG=-all timeout "${SW_FEATURES_TIMEOUT:-600}" "$W" wine 'C:\swtests\features.exe' "$@" 2>/dev/null | tr -d '\r' | tee "$LOG"
rc=${PIPESTATUS[0]}
if [ "$rc" = 124 ]; then echo "WATCHDOG: feature tests exceeded the time limit; closing the SOLIDWORKS session"; "$W" wineserver -k; fi
echo "log: $LOG"; exit $rc
