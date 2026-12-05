#!/usr/bin/env bash
# Bisect which add-in makes document opening hang: clean SOLIDWORKS per add-in, 120 s limit per run.
set -u
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
P="$("$W" bash -c 'echo $WINEPREFIX')"; cp "$HERE/tests/addin-hang/hang.cs" "$P/drive_c/swtests/"
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\hang.exe' \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" 'C:\swtests\hang.cs' >/dev/null 2>&1
alive() { pgrep -if 'C:.Program Files.SOLIDWORKS Corp.SOLIDWORKS.SLDWORKS.exe' >/dev/null; }
start() { "$W" wineserver -k 2>/dev/null; sleep 2; ("$HOME/.local/share/solidworks-wine/bin/solidworks" &)
          for i in $(seq 1 60); do sleep 3; alive && break; done; sleep 60; }
swpid() { for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1; }
LIST=("${@:-}")
[ $# -gt 0 ] || LIST=("" 'Simulation\cosworks.dll' 'cmotionsw.dll' 'sldutils\SwLoaderSw.dll' 'SwAddinTolAnalyst.dll' 'sldCostingAddinu.dll' \
           'toolbox\swbrowser.dll' 'toolbox\swtoolbox.dll' 'fworks\fworks.dll' 'sldrtadd.dll' 'ScanTo3D\Addin\swngre.dll')
for dll in "${LIST[@]}"; do
  start
  name="${dll:-<none>}"; echo "### $name"
  if [ -n "$dll" ]; then out=$(WINEDEBUG=-all timeout 120 "$W" wine 'C:\swtests\hang.exe' "$SWD\\$dll" 2>/dev/null | tr -d '\r')
  else out=$(WINEDEBUG=-all timeout 120 "$W" wine 'C:\swtests\hang.exe' 2>/dev/null | tr -d '\r'); fi
  rc=$?; echo "$out" | sed 's/^/   /'
  # The freeze starts *after* the last document closes (WM_MDIACTIVATE -> sldanimateu list walk), so wait,
  # then sample the main thread's CPU (thread id == pid).
  sleep 20
  p=$(swpid); cpu=""
  if [ -n "$p" ]; then
    t1=$(awk '{print $14+$15}' /proc/$p/task/$p/stat); sleep 5; t2=$(awk '{print $14+$15}' /proc/$p/task/$p/stat)
    cpu=$(( (t2 - t1) * 100 / (5 * $(getconf CLK_TCK)) ))
  fi
  if [ $rc = 124 ]; then echo "   RESULT: HANG (timeout), main thread ${cpu:-?}%"
  elif ! alive; then echo "   RESULT: SOLIDWORKS DIED"
  elif [ "${cpu:-0}" -ge 80 ]; then echo "   RESULT: SPINNING after close (main thread ${cpu}%)"
  else echo "   RESULT: ok (main thread ${cpu}% after close)"; fi
done
"$W" wineserver -k
