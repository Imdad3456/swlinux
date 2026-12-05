#!/usr/bin/env bash
# Write the SOLIDWORKS add-in list entries (HKLM\Software\SolidWorks\AddIns\{CLSID}) that the installer's
# registration step leaves out under Wine. This is SOLIDWORKS' documented add-in registration; it does
# not touch licensing (each add-in still checks its own license when it loads).
#   scripts/register-addins.sh
set -euo pipefail
W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'

add() {  # progid title
  local clsid
  clsid="$("$W" wine reg query "HKCR\\$1\\CLSID" /ve 2>/dev/null | grep -oE '\{[0-9A-Fa-f-]+\}' || true)"
  if [ -z "$clsid" ]; then echo "  $2: ProgID $1 not registered (feature not installed?)"; return; fi
  local k="HKLM\\Software\\SolidWorks\\AddIns\\$clsid"
  "$W" wine reg add "$k" /ve /t REG_DWORD /d 0 /f >/dev/null
  "$W" wine reg add "$k" /v Title /t REG_SZ /d "$2" /f >/dev/null
  "$W" wine reg add "$k" /v Description /t REG_SZ /d "$2" /f >/dev/null
  echo "  $2: $clsid"
}

# Simulation's COM registration (cwreg.dll) must be able to find its dependencies in the install dir.
WINEPATH="$SWD;$SWD\\Simulation" "$W" wine regsvr32 /s /i "$SWD\\Simulation\\cwreg.dll" 2>/dev/null || true
echo "add-in entries:"
add SldWorks.Simulation "SOLIDWORKS Simulation"
