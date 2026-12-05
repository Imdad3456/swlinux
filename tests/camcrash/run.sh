#!/usr/bin/env bash
# Reproduce the CAM add-in load crash with exception tracing. Uses $SW_PREFIX (default: the experiment clone).
#   tests/camcrash/run.sh [--nodoc]
set -u
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
export SW_PREFIX="${SW_PREFIX:-$HOME/.local/share/solidworks-wine/prefix-rt}"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'; P="$SW_PREFIX"
mkdir -p "$HERE/logs"; LOG="$HERE/logs/camcrash-$(date +%Y%m%d-%H%M%S).log"
cp "$HERE/tests/camcrash/cam.cs" "$P/drive_c/swtests/"
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\cam.exe' \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\cam.cs' >/dev/null 2>&1
swpid() { for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1; }
"$W" wineserver -k 2>/dev/null; sleep 2
cd "$P/drive_c"
WINEDEBUG="${WINEDEBUG:-err+all,+seh,warn+module}" "$W" wine "$SWD\\SLDWORKS.exe" >"$LOG" 2>&1 &
for i in $(seq 1 40); do sleep 3; [ -n "$(swpid)" ] && break; done; sleep 45
echo "SOLIDWORKS pid $(swpid)"
WINEDEBUG=-all timeout 300 "$W" wine 'C:\swtests\cam.exe' "$@" 2>&1 | tr -d '\r'
echo "cam.exe rc=$?"; sleep 30
echo "alive after 30 s: $( [ -n "$(swpid)" ] && echo yes || echo NO )"
echo "windows:"; timeout 30 "$W" wine "$HERE/tools/bin/winlist.exe" 2>/dev/null | tr -d '\r' | sed 's/^/  /'
echo "log: $LOG ($(wc -c <"$LOG") bytes)"
