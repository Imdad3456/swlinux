#!/usr/bin/env bash
# Performance experiments on an ISOLATED prefix (default: the reflink clone prefix-rt). Each step is time-limited.
#   SW_PREFIX=... tests/bench/experiments.sh [ntsync] [ngen] [novsync]
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"
export SW_PREFIX="${SW_PREFIX:-$HOME/.local/share/solidworks-wine/prefix-rt}"
[ "$SW_PREFIX" != "$HOME/.local/share/solidworks-wine/prefix" ] || { echo "refusing to experiment on the main prefix"; exit 1; }
for e in "${@:-ntsync ngen novsync}"; do for x in $e; do
  echo "######## $x"
  case "$x" in
    ntsync)  SW_NTSYNC=1 timeout 1500 "$HERE/tests/bench/run.sh" exp-ntsync >/dev/null 2>&1
             # stability under ntsync: core suite
             SW_NTSYNC=1 "$W" wineserver -k; ( SW_NTSYNC=1 "$HOME/.local/share/solidworks-wine/bin/solidworks" >/dev/null 2>&1 & )
             for i in $(seq 1 100); do sleep 3; SW_NTSYNC=1 WINEDEBUG=-all timeout 20 "$W" wine 'C:\swtests\bench.exe' --ping >/dev/null 2>&1 && break; done
             SW_NTSYNC=1 timeout 1200 "$HERE/tests/swtest/run.sh" 2>&1 | grep -aE '^(FAIL|==)'; SW_NTSYNC=1 "$W" wineserver -k ;;
    ngen)    "$W" wineserver -k; s=$(date +%s)
             for fw in Framework64 Framework; do
               timeout 1800 "$W" wine "C:\\windows\\Microsoft.NET\\$fw\\v4.0.30319\\ngen.exe" executeQueuedItems >/dev/null 2>&1; echo "ngen $fw exit $?"
             done; echo "ngen took $(( $(date +%s) - s )) s"; "$W" wineserver -k
             timeout 1500 "$HERE/tests/bench/run.sh" exp-ngen >/dev/null 2>&1 ;;
    novsync) vblank_mode=0 timeout 1500 "$HERE/tests/bench/run.sh" exp-novsync >/dev/null 2>&1 ;;
  esac
  grep METRIC "$(ls -t "$HERE"/logs/bench-exp-$x-*.txt 2>/dev/null | head -1)" 2>/dev/null | grep -E 'start|part_open|fps|rebuild'
done; done
