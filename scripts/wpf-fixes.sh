#!/usr/bin/env bash
# WPF fixes for eDrawings/Visualize: install PresentationFramework.Aero2 (Windows ships it, winetricks dotnet48 does
# not; eDrawings throws FileNotFoundException for it). Taken from Microsoft's .NET 4.8 installer that winetricks
# cached (update KB4486153 inside it), so no extra download.
#   scripts/wpf-fixes.sh [--no-hw-accel]   (--no-hw-accel: HKCU Avalon.Graphics DisableHWAcceleration=1)
set -euo pipefail
W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
NDP="$HOME/.cache/winetricks/dotnet48/ndp48-x86-x64-allos-enu.exe"
[ -f "$NDP" ] || { echo "missing $NDP (run setup-prefix.sh first)" >&2; exit 1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
CAB=x64-Windows10.0-KB4486153-x64.cab
DLL=msil_presentationframework.aero2_31bf3856ad364e35_4.0.15744.161_none_c2ca91021c095a55/presentationframework.aero2.dll
7z x -y -o"$T" "$NDP" "$CAB" >/dev/null
7z x -y -o"$T" "$T/$CAB" "$DLL" >/dev/null
SRC="$T/$DLL"
[ "$(head -c2 "$SRC")" = MZ ] || { echo "extracted file is not a PE image" >&2; exit 1; }

NET="$PREFIX/drive_c/windows/Microsoft.NET"
for d in "$NET/assembly/GAC_MSIL/PresentationFramework.Aero2/v4.0_4.0.0.0__31bf3856ad364e35" \
         "$NET/Framework/v4.0.30319/WPF" "$NET/Framework64/v4.0.30319/WPF"; do
  mkdir -p "$d"; cp "$SRC" "$d/PresentationFramework.Aero2.dll"; echo "installed -> ${d#$PREFIX/drive_c/}"
done
if [ "${1:-}" = --no-hw-accel ]; then
  "$W" wine reg add 'HKCU\Software\Microsoft\Avalon.Graphics' /v DisableHWAcceleration /t REG_DWORD /d 1 /f >/dev/null
  echo "WPF hardware acceleration disabled"
fi
