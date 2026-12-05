#!/usr/bin/env bash
# Install an additional SOLIDWORKS product MSI from the sldIM download folder (CAM, eDrawings, Flow Simulation,
# Plastics, Visualize, ...) directly with msiexec, with the same Wine workarounds as install-sw-msi.sh:
#   - deferred custom actions that would abort the install are set to continue on error (+64)
#   - command line passed through a .bat (Wine's msiexec re-quotes argv with spaces)
#   - all features (ADDLOCAL=ALL; Wine's msi does not add FollowParent/required children on its own)
# Usage: [SW_INSTALLDIR='C:\Program Files\SOLIDWORKS Corp\<Product>'] scripts/install-extra-msi.sh "<dir>/<product>.msi" [PROP=VALUE ...]
#        (no trailing backslash on SW_INSTALLDIR: it would escape the closing quote)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
MSI="$1"; shift
[ -f "$MSI" ] || { echo "no such MSI: $MSI" >&2; exit 1; }
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"; TOOLS="$PREFIX/drive_c/swtools"
NAME="$(basename "$MSI" .msi | tr ' ' '_')"
mkdir -p "$HERE/logs" "$TOOLS"
LOG="$HERE/logs/install-extra-$NAME-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1
step() { printf '\n[%s] === %s ===\n' "$(date +%T)" "$*"; }

if [ -f "$HERE/tools/bin/msisql.exe" ]; then cp "$HERE/tools/bin/msisql.exe" "$TOOLS/msisql.exe"   # prebuilt (release)
else x86_64-w64-mingw32-gcc -municode -O1 -o "$TOOLS/msisql.exe" "$HERE/tools/msisql.c" -lmsi; fi
SQL() { "$W" wine 'C:\swtools\msisql.exe' 'C:\swtools\extra.msi' "$@" 2>/dev/null | tr -d '\r'; }

step "Patched copy: $(basename "$MSI")"
cp "$MSI" "$TOOLS/extra.msi"
SQL "SELECT \`Action\`,\`Type\` FROM \`CustomAction\`" | while IFS=$'\t' read -r a t; do
  [ -n "$t" ] || continue
  if (( (t & 0x400) && !(t & 64) )); then
    SQL "UPDATE \`CustomAction\` SET \`Type\`=$((t + 64)) WHERE \`Action\`='$a'" >/dev/null
    echo "  $a: $t -> $((t + 64))"
  fi
done
# Optional INSTALLDIR (what sldIM passes). With it, skip InstallShield's WISetCorrectINSTALLDIR, which otherwise
# derives a folder itself and (Flow Simulation) aborts with "A SOLIDWORKS Simulation installation already exists".
if [ -n "${SW_INSTALLDIR:-}" ]; then
  SQL "UPDATE \`InstallExecuteSequence\` SET \`Condition\`='0' WHERE \`Action\`='WISetCorrectINSTALLDIR'" >/dev/null || true
  SQL "UPDATE \`InstallUISequence\` SET \`Condition\`='0' WHERE \`Action\`='WISetCorrectINSTALLDIR'" >/dev/null || true
  echo "  INSTALLDIR=$SW_INSTALLDIR (WISetCorrectINSTALLDIR disabled)"
fi
WMSI="$(dirname "$MSI")/$(basename "$MSI" .msi)-wine.msi"   # next to the original so its cabinets resolve
cp "$TOOLS/extra.msi" "$WMSI"

step "msiexec"
WMSI_W="$("$W" winepath -w "$WMSI")"
cat > "$TOOLS/install-extra.bat" <<EOF
@echo off
msiexec.exe /i "$WMSI_W" ${SW_INSTALLDIR:+INSTALLDIR=\"$SW_INSTALLDIR\"} ADDLOCAL=ALL SLDIM=1 REBOOT=ReallySuppress MSIRESTARTMANAGERCONTROL=Disable ARPSYSTEMCOMPONENT=1 $* /qn /norestart /l*v "C:\\swtools\\$NAME-msi.log"
echo msiexec-exit=%ERRORLEVEL%
EOF
WINEDEBUG="${WINEDEBUG:-err+msi}" "$W" wine cmd /c 'C:\swtools\install-extra.bat' 2> "$TOOLS/$NAME-msi-wine.err" | tr -d '\r' || true
rm -f "$TOOLS/install-extra.bat"
cp "$TOOLS/$NAME-msi.log" "$HERE/logs/" 2>/dev/null && python3 -I "$HERE/scripts/redact-log.py" "$HERE/logs/$NAME-msi.log" >/dev/null || true
grep -aE 'Product: .*|Installation (success|failed)' "$HERE/logs/$NAME-msi.log" 2>/dev/null | tail -2 || true
"$W" wine reg query 'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall' /s /v DisplayName 2>/dev/null \
  | grep -aiE "DisplayName.*$(basename "$MSI" .msi | cut -d' ' -f2-)" | sed 's/ *DisplayName *REG_SZ */registered: /' || true

# Wine services started by the install inherit stdout and would keep pipes open forever.
"$W" wineserver -k || true
