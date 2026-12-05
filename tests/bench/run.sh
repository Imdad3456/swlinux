#!/usr/bin/env bash
# Benchmark: cold start (after wineserver -k) and warm start, then API metrics, plus SLDWORKS RSS/CPU.
#   tests/bench/run.sh [label]     -> logs/bench-<label>-<ts>.txt   (env passed through: SW_NTSYNC, SW_PREFIX, ...)
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
LABEL="${1:-run}"; OUT="$HERE/logs/bench-$LABEL-$(date +%Y%m%d-%H%M%S).txt"; mkdir -p "$HERE/logs"
P="$("$W" bash -c 'echo $WINEPREFIX')"; SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
mkdir -p "$P/drive_c/swtests"; cp "$HERE/tests/bench/bench.cs" "$P/drive_c/swtests/"
"$W" wine 'C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe' /nologo /platform:x64 '/out:C:\swtests\bench.exe' \
  "/link:$SWD\\api\\redist\\SolidWorks.Interop.sldworks.dll" "/link:$SWD\\api\\redist\\SolidWorks.Interop.swconst.dll" \
  'C:\swtests\bench.cs' >/dev/null 2>&1
swpid() { for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1; }
start_and_time() {  # launch SOLIDWORKS through the wrapper, time until the API answers
  local t0=$(date +%s%N)
  ("$W" wine "$SWD\\SLDWORKS.exe" >/dev/null 2>&1 &)
  until WINEDEBUG=-all timeout 30 "$W" wine 'C:\swtests\bench.exe' --ping >/dev/null 2>&1 && [ -n "$(swpid)" ]; do
    sleep 1; [ $(( ($(date +%s%N) - t0) / 1000000000 )) -gt 400 ] && { echo "start timeout"; return 1; }
  done
  local ms=$(( ($(date +%s%N) - t0) / 1000000 )); printf '%d.%03d' $((ms / 1000)) $((ms % 1000))
}
{
  echo "label=$LABEL  date=$(date -Is)  ntsync=${SW_NTSYNC:-0}  wine=$("$W" wine --version 2>/dev/null)"
  "$W" wineserver -k 2>/dev/null; sleep 2
  echo "METRIC cold_start_to_api $(start_and_time) s"
  WINEDEBUG=-all timeout 900 "$W" wine 'C:\swtests\bench.exe' 2>/dev/null | tr -d '\r'
  p=$(swpid)
  if [ -n "$p" ]; then
    echo "METRIC sldworks_rss $(( $(awk '/VmRSS/{print $2}' /proc/$p/status) / 1024 )) MB"
    echo "METRIC sldworks_cpu_time $(( ($(awk '{print $14+$15}' /proc/$p/stat)) / $(getconf CLK_TCK) )) s"
    t1=$(awk '{print $14+$15}' /proc/$p/stat); sleep 10; t2=$(awk '{print $14+$15}' /proc/$p/stat)
    echo "METRIC idle_cpu $(( (t2 - t1) * 100 / (10 * $(getconf CLK_TCK)) )) %"
  fi
  "$W" wineserver -k 2>/dev/null; sleep 2
  echo "METRIC warm_start_to_api $(start_and_time) s"
  "$W" wineserver -k 2>/dev/null
} 2>&1 | tee "$OUT"
echo "saved $OUT"
