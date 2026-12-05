#!/usr/bin/env bash
# Create and configure the isolated SOLIDWORKS 2026 prefix. Idempotent where possible.
# Logs to logs/setup-prefix-<timestamp>.log. No license data is touched here.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
mkdir -p "$HERE/logs"
LOG="$HERE/logs/setup-prefix-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

step() { printf '\n[%s] === %s ===\n' "$(date +%T)" "$*"; }
reg()  { "$W" wine reg add "$@" /f >/dev/null; }

step "Environment"
"$W" bash -c 'echo "WINEPREFIX=$WINEPREFIX"; wine --version; ls -l /dev/ntsync 2>&1 || true'

step "wineboot -i"
# No Wine-Mono (winetricks installs real .NET 4.8 and removes Mono anyway). Skip Gecko only if the runtime has no
# Gecko package — otherwise Wine would show an install dialog and wait for a click.
WB_OVR="mscoree="
"$W" bash -c 'for d in "$(dirname "$(command -v wine)")/../share/wine/gecko" /usr/share/wine/gecko; do ls "$d"/*.msi >/dev/null 2>&1 && exit 0; done; exit 1' \
  || WB_OVR="$WB_OVR;mshtml="
WINEDLLOVERRIDES="$WB_OVR" "$W" wineboot -i
"$W" wineserver -w

step "Windows 11"
"$W" winetricks -q win11
"$W" wineserver -w

step "VC++ runtimes: prefer the native DLLs the SOLIDWORKS prerequisites install"
for d in msvcr110 msvcp110 atl110 vcomp110 concrt140 msvcp140 msvcp140_1 msvcp140_2 \
         msvcp140_atomic_wait msvcp140_codecvt_ids vcruntime140 vcruntime140_1 vcomp140 \
         vccorlib140 vcamp140; do
  reg 'HKCU\Software\Wine\DllOverrides' /v "$d" /t REG_SZ /d native,builtin
done

step ".NET Framework 4.8 (long: 10-30 min)"
# Note: wine-mono also writes NDP\v4\Full\Release, so check winetricks' own log instead.
PFX="$("$W" bash -c 'echo $WINEPREFIX')"
if grep -qx dotnet48 "$PFX/winetricks.log" 2>/dev/null; then
  echo "already installed (winetricks.log)"
else
  "$W" winetricks -q dotnet48
  "$W" wineserver -w
fi
# installer checks for 4.8.1 (533320); 4.8 is functionally sufficient
for k in 'HKLM\Software\Microsoft\NET Framework Setup\NDP\v4\Full' \
         'HKLM\Software\Wow6432Node\Microsoft\NET Framework Setup\NDP\v4\Full'; do
  reg "$k" /v Release /t REG_DWORD /d 533320
done

step "corefonts, msxml6"
"$W" winetricks -q corefonts msxml6
"$W" wineserver -w

step "Re-assert Windows 11 (dotnet48 may reset the version)"
"$W" winetricks -q win11
"$W" wineserver -w

step "Graphics / UI registry"
reg 'HKCU\Software\Wine\X11 Driver' /v UseEGL /t REG_SZ /d N
# Wine's built-in visual style (aero.msstyles) draws SOLIDWORKS' checkboxes and radio buttons blank
# (e.g. Fillet: Tangent propagation, Full/Partial/No preview). Classic controls render correctly.
reg 'HKCU\Software\Microsoft\Windows\CurrentVersion\ThemeManager' /v ThemeActive /t REG_SZ /d 0
reg 'HKCU\Software\Wine\WineDbg' /v ShowCrashDialog /t REG_DWORD /d 0
for f in "Segoe UI" "Segoe UI Semibold" "Segoe UI Light" "Segoe UI Semilight" "Segoe UI Bold" "Segoe UI Historic"; do
  reg 'HKCU\Software\Wine\Fonts\Replacements' /v "$f" /t REG_SZ /d "Noto Sans"
done
reg 'HKCU\Software\Wine\Fonts\Replacements' /v "Segoe UI Symbol" /t REG_SZ /d "DejaVu Sans"

step "WebView2 (sldIM UI)"
reg 'HKCU\Software\Wine\AppDefaults\msedgewebview2.exe' /v Version /t REG_SZ /d win7
reg 'HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' /v '*' /t REG_SZ \
    /d '--no-sandbox --disable-gpu --disable-gpu-compositing'

step "SOLIDWORKS: disable Enhanced graphics performance up front (black viewport fix)"
reg 'HKCU\Software\SolidWorks\SOLIDWORKS 2026\Performance' /v 'Use Performance Pipeline 2020' /t REG_DWORD /d 0

"$W" wineserver -w
step "Done. Prefix: $("$W" bash -c 'echo $WINEPREFIX')"
