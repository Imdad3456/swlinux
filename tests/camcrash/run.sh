#!/usr/bin/env bash
# Reproduce the CAM add-in load crash with exception tracing. Uses $SW_PREFIX (default: the experiment clone).
#   tests/camcrash/run.sh [--nodoc]
set -u
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
export SW_PREFIX="${SW_PREFIX:-$HOME/.local/share/solidworks-wine/prefix-rt}"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'; P="$SW_PREFIX"
. "$HERE/tests/headless.sh" || exit 1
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
WL() { timeout 30 "$W" wine "$HERE/tools/bin/winlist.exe" "$@" 2>/dev/null | tr -d '\r'; }
# LoadAddIn blocks while SOLIDWORKS shows a prompt, so run it in the background and answer known prompts.
( WINEDEBUG=-all timeout 400 "$W" wine 'C:\swtests\cam.exe' "$@" 2>&1 | tr -d '\r' | sed 's/^/  cam: /'; echo "  cam: exited" ) &
CAMJOB=$!
for i in $(seq 1 60); do
  sleep 5
  [ -n "$(swpid)" ] || { echo "SOLIDWORKS GONE after $((i*5)) s"; break; }
  out="$(WL -v)"
  h=$(echo "$out" | awk '/class=#32770/{h=$1} /problems the last time you loaded/{print h; exit}')
  if [ -n "$h" ]; then echo "answering 'problems last time' prompt ($h)"; WL -press "$h" "&Yes, continue to load SOLIDWORKS CAM 2026"; fi
  kill -0 $CAMJOB 2>/dev/null || break
  if [ $i = 18 ] && command -v perf >/dev/null; then   # still loading after 90 s: profile it
    echo "LoadAddIn still running after 90 s - profiling 15 s"; "$HERE/tools/profile-hotspots.sh" 15 "$(swpid)" 2>&1 | sed -n '/== threads/,$p' | head -60
  fi
done
wait $CAMJOB 2>/dev/null
for t in 30 60 120; do
  sleep 30
  echo "== $t s after load: alive=$( [ -n "$(swpid)" ] && echo yes || echo NO )"
  [ -n "$(swpid)" ] || break
  WL -v | grep -v swBalloonTip | sed 's/^/  /'
done
echo "log: $LOG ($(wc -c <"$LOG") bytes)"
