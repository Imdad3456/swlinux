#!/usr/bin/env bash
# Write the SOLIDWORKS add-in list entries (HKLM\Software\SolidWorks\AddIns\{CLSID}) that the installer's
# registration step leaves out under Wine. This is SOLIDWORKS' documented add-in registration; it does
# not touch licensing (each add-in still checks its own license when it loads).
#   scripts/register-addins.sh
set -euo pipefail
W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'

add() {  # progid-or-{clsid} title
  local clsid
  case "$1" in
    \{*) clsid="$1"; "$W" wine reg query "HKCR\\CLSID\\$clsid\\InprocServer32" /ve >/dev/null 2>&1 || clsid="";;
    *) clsid="$("$W" wine reg query "HKCR\\$1\\CLSID" /ve 2>/dev/null | grep -oE '\{[0-9A-Fa-f-]+\}' || true)";;
  esac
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
add '{AAA617DC-B47F-4C15-94D4-268597EF8534}' "SOLIDWORKS Motion"            # cmotionsw.dll
add '{F80FA0F1-B13D-11d4-944A-000629992CFE}' "SOLIDWORKS Utilities"         # SwLoaderSw.dll
add '{EDC6832A-71BF-41F3-B1C9-38742EC78988}' "TolAnalyst"                   # SwAddinTolAnalyst.dll
add '{C306A4E5-6CAB-4401-A6D1-76C48BA8987C}' "SOLIDWORKS Costing"          # sldCostingAddinu.dll
add '{F7637CA4-2DAC-4129-84AF-F9AF2BFB0BF6}' "SOLIDWORKS Analysis Tools"   # sldanalysistoolsu.dll
# Toolbox Library/Utilities, FeatureWorks, Routing and the CAD translators need no entry here: SOLIDWORKS finds them
# through Software\SolidWorks\Applications\<name> (written by the MSI) once their FollowParent sub-features
# (TBData, FWProgramFiles, PNProgramFiles, ...) are installed — see install-sw-msi.sh. ScanTo3D registers itself.
# Motion and Simulation are listed above because their Applications keys use [CMCLSID]/[CWCLSID] placeholders.

# Heavy add-ins must not load at every SOLIDWORKS start (CAM shows prompts that block the UI and the API until
# answered; Visualize/Costing/TolAnalyst cost startup time). Users enable them in Tools > Add-Ins when needed.
# SOLIDWORKS rewrites this list on exit, so only change it while SOLIDWORKS is closed.
for c in '{CCAC6208-0E19-6455-2022-2026CEB541FA}' '{8fc35696-5c94-4093-ab24-77641f0f507f}' \
         '{C306A4E5-6CAB-4401-A6D1-76C48BA8987C}' '{EDC6832A-71BF-41F3-B1C9-38742EC78988}'; do
  "$W" wine reg add "HKCU\\Software\\SolidWorks\\AddInsStartup\\$c" /ve /t REG_DWORD /d 0 /f >/dev/null
done
echo "startup add-ins: CAM, Visualize, Costing, TolAnalyst set to off (Tools > Add-Ins to enable)"

# Network services that listen on all interfaces under Wine and are not needed for local work:
#  - Flow Simulation Remote Solver (ports 8034/30950 range): lets other computers run solver jobs here, no
#    authentication by design. Local Flow calculations do not use it.
#  - Visualize Queue Server (port 8034): batch "Send to Queue" rendering only; normal rendering does not use it.
# Set to manual start. Re-enable with: wine reg add <key> /v Start /t REG_DWORD /d 2 /f
for svc in RemoteSolverDispatcher SWVisualize2026.Queue.Server; do
  if "$W" wine reg query "HKLM\\System\\CurrentControlSet\\Services\\$svc" /v Start >/dev/null 2>&1 </dev/null; then
    "$W" wine reg add "HKLM\\System\\CurrentControlSet\\Services\\$svc" /v Start /t REG_DWORD /d 3 /f >/dev/null </dev/null
    echo "service $svc: manual start (no network listener)"
  fi
done
