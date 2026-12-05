#!/usr/bin/env bash
# Install SOLIDWORKS from the sldIM download folder directly with msiexec, working around the
# parts of the MSI that fail under Wine. Run AFTER sldIM has stored the serial and installed the
# prerequisites. Asks for the serial (visible input) unless SW_SERIAL is set; it is passed only on the
# msiexec command line and scrubbed from the logs.
#
# Usage: scripts/install-sw-msi.sh ["<download dir>/SOLIDWORKS 2026 SP05.2"]
# Env:   SW_FEATURES="A,B,C"  feature list (default: config/features.txt)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/scripts/sw-env.sh"
SRC="${1:-$HOME/Downloads/SOLIDWORKS Downloads/SOLIDWORKS 2026 SP05.2}"
DATA="$SRC/swwi/data"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
TOOLS="$PREFIX/drive_c/swtools"
INSTALLDIR_W='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'  # no trailing backslash: it escapes the closing quote in Wine's msiexec
INSTALLDIR_U="$PREFIX/drive_c/Program Files/SOLIDWORKS Corp/SOLIDWORKS"
# Ask for the serial first (before logging starts) so the rest runs unattended.
# SW_NO_SERIAL=1: maintenance run that only adds features to an existing install (the serial's registry
# component is already installed and is not rewritten).
if [ "${SW_NO_SERIAL:-0}" = 1 ]; then SW_SERIAL="NOSERIAL"; fi
if [ -z "${SW_SERIAL:-}" ]; then
  if [ "${SW_GUI:-0}" = 1 ] && command -v zenity >/dev/null; then
    SW_SERIAL="$(zenity --entry --width=420 --title='SOLIDWORKS serial number' \
      --text='Enter the serial number you used in the Installation Manager.\nIt is passed only to the installer and removed from logs.' 2>/dev/null)" || exit 1
  else
    read -rp "SOLIDWORKS serial number: " SW_SERIAL
  fi
fi
SW_SERIAL="$(tr -d ' -' <<<"$SW_SERIAL" | tr '[:lower:]' '[:upper:]')"
[ "$SW_SERIAL" = NOSERIAL ] || [[ "$SW_SERIAL" =~ ^[0-9A-Z]{24}$ ]] || { echo "serial must be 24 letters/digits (got ${#SW_SERIAL} chars)" >&2; exit 1; }
export SW_SERIAL
if [ "$SW_SERIAL" = NOSERIAL ]; then export SW_SERIAL_PROP=""; else export SW_SERIAL_PROP="SOLIDWORKSSERIALNUMBER=$SW_SERIAL"; fi
mkdir -p "$HERE/logs" "$TOOLS"
LOG="$HERE/logs/install-sw-msi-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1
step() { printf '\n[%s] === %s ===\n' "$(date +%T)" "$*"; }

[ -f "$DATA/solidworks.msi" ] || { echo "no solidworks.msi in $DATA" >&2; exit 1; }
if [ -f "$HERE/tools/bin/msisql.exe" ]; then cp "$HERE/tools/bin/msisql.exe" "$TOOLS/msisql.exe"   # prebuilt (release)
else x86_64-w64-mingw32-gcc -municode -O1 -o "$TOOLS/msisql.exe" "$HERE/tools/msisql.c" -lmsi; fi
SQL() { "$W" wine 'C:\swtools\msisql.exe' 'C:\swtools\sw.msi' "$@"; }

step "Patched copy of the MSI (cabinets are resolved from the original folder via SourceDir)"
cp "$DATA/solidworks.msi" "$TOOLS/sw.msi"
# Wine's msi.dll overflows a stack buffer on long '/'-style paths: always use C:\swtools\sw.msi
SQL "UPDATE \`InstallExecuteSequence\` SET \`Condition\`='0' WHERE \`Action\`='InstallSpatialIOP'"
for ca in SWRegistration SldToolboxUpdater UpdateBrowserData WriteToolboxStandardsXML; do
  t="$(SQL "SELECT \`Type\` FROM \`CustomAction\` WHERE \`Action\`='$ca'" 2>/dev/null | head -1 | tr -d '\r')"
  [ -n "$t" ] || { echo "  $ca: not found"; continue; }
  if (( (t & 64) == 0 )); then
    SQL "UPDATE \`CustomAction\` SET \`Type\`=$((t + 64)) WHERE \`Action\`='$ca'"
    echo "  $ca: type $t -> $((t + 64)) (continue on error)"
  fi
done
cp "$TOOLS/sw.msi" "$DATA/solidworks-wine.msi"

step "Feature list (+ ancestors and required descendants; Wine's msi does not add them)"
FEAT="${SW_FEATURES:-$(grep -v '^#' "$HERE/config/features.txt" | paste -sd,)}"
SQL "SELECT \`Feature\`,\`Feature_Parent\`,\`Attributes\`,\`Level\` FROM \`Feature\`" 2>/dev/null | tr -d '\r' > "$TOOLS/features.tsv"
ADDLOCAL="$(python3 -I - "$TOOLS/features.tsv" "$FEAT" <<'EOF'
import sys
rows = [l.rstrip('\n').split('\t') for l in open(sys.argv[1]) if l.strip()]
parent = {r[0]: (r[1] if len(r) > 1 else '') for r in rows}
attrs = {r[0]: int(r[2]) if len(r) > 2 and r[2].lstrip('-').isdigit() else 0 for r in rows}
level = {r[0]: int(r[3]) if len(r) > 3 and r[3].lstrip('-').isdigit() else 1 for r in rows}
children = {}
for f, p in parent.items():
    children.setdefault(p, []).append(f)
want = [f for f in sys.argv[2].split(',') if f]
missing = [f for f in want if f not in parent]
if missing: print('unknown features: ' + ','.join(missing), file=sys.stderr)
sel = set()
# Windows installs a feature's FollowParent (0x2) and UIDisallowAbsent (0x10, "required") children with it;
# Wine's msi does not. (0x2 covers e.g. TBData/FWProgramFiles/SimulationProgramFiles: without them the Toolbox,
# FeatureWorks, Routing, ScanTo3D... add-ins are not registered.)
def add_down(f):
    for c in children.get(f, []):
        if attrs.get(c, 0) & 0x12 and level.get(c, 1) > 0 and c not in sel:
            sel.add(c); add_down(c)
for f in want:
    if f not in parent: continue
    sel.add(f)
    p = parent[f]
    while p:
        sel.add(p); p = parent.get(p, '')
for f in list(sel):
    add_down(f)
print(','.join(sorted(sel)))
EOF
)"
echo "ADDLOCAL: $(tr ',' '\n' <<<"$ADDLOCAL" | wc -l) features"
echo "$ADDLOCAL" | tr ',' '\n' > "$TOOLS/addlocal.txt"

step "spatialiop.zip (replaces the InstallSpatialIOP custom action, which needs the shell zip API)"
mkdir -p "$INSTALLDIR_U/spiop/files"
7z x -y -o"$INSTALLDIR_U/spiop/files" "$DATA/spatialiop.zip" >/dev/null
du -sh "$INSTALLDIR_U/spiop/files"

step "msiexec"
# sldIM normally hands the serial over via IMTOKEN, which a direct install cannot use, so it is
# passed as SOLIDWORKSSERIALNUMBER. Wine's msiexec re-quotes argv entries containing spaces
# ("TRANSFORMS="C:\a b\x.mst"" -> "unbalanced quotes", exit 103), so the command line goes through
# a .bat. The .bat contains %SW_SERIAL%, expanded by cmd from the environment: the serial is never
# written to disk.
DATA_W="$("$W" winepath -w "$DATA")"
cat > "$TOOLS/install-sw.bat" <<EOF
@echo off
msiexec.exe /i "$DATA_W\\solidworks-wine.msi" TRANSFORMS="$DATA_W\\1033.mst" INSTALLDIR="$INSTALLDIR_W" ADDLOCAL=$ADDLOCAL %SW_SERIAL_PROP% SLDIM=1 REBOOT=ReallySuppress MSIRESTARTMANAGERCONTROL=Disable TOOLBOXFOLDER="C:\\SOLIDWORKS Data" OFFICEOPTION=3 ARPSYSTEMCOMPONENT=1 /qn /norestart /l*v "C:\\swtools\\solidworks-msi.log"
echo msiexec-exit=%ERRORLEVEL%
EOF
set +e
WINEDEBUG="${WINEDEBUG:-err+msi}" "$W" wine cmd /c 'C:\swtools\install-sw.bat' 2> "$TOOLS/solidworks-msi-wine.err" | tr -d '\r'
set -e
rm -f "$TOOLS/install-sw.bat"
# Scrub the exact serial first, then generic patterns
python3 -I - "$TOOLS/solidworks-msi.log" "$TOOLS/solidworks-msi-wine.err" <<'PY'
import os, sys
s = os.environ['SW_SERIAL']
for p in sys.argv[1:]:
    try: b = open(p, 'rb').read()
    except FileNotFoundError: continue
    for enc in ('utf-16-le', 'utf-8'):
        b = b.replace(s.encode(enc), '<SERIAL>'.encode(enc))
    open(p, 'wb').write(b)
PY
unset SW_SERIAL
python3 -I "$HERE/scripts/redact-log.py" "$TOOLS/solidworks-msi-wine.err" >/dev/null || true
if file "$TOOLS/solidworks-msi.log" | grep -q 'UTF-16'; then
  iconv -f utf-16 -t utf-8 "$TOOLS/solidworks-msi.log" > "$HERE/logs/solidworks-msi.log"
else
  cp "$TOOLS/solidworks-msi.log" "$HERE/logs/solidworks-msi.log"
fi
python3 -I "$HERE/scripts/redact-log.py" "$HERE/logs/solidworks-msi.log" >/dev/null || true

step "Result"
EXE="$(find "$INSTALLDIR_U" -maxdepth 1 -iname sldworks.exe | head -1)"
if [ -n "$EXE" ]; then echo "OK: $EXE"; else echo "MISSING: sldworks.exe (check feature list / logs/solidworks-msi.log)"; fi
grep -aE 'Product: .*(completed|failed)|Installation (success|failed)|return value 3' "$HERE/logs/solidworks-msi.log" 2>/dev/null | tr -d '\r' | head -20 || true

# Wine services started by the install (e.g. FlexNet) inherit stdout and would keep pipes open forever.
"$W" wineserver -k || true
