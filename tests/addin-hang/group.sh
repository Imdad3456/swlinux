#!/usr/bin/env bash
# Load a GROUP of add-ins together in a clean SOLIDWORKS, open/close docs, then report main-thread CPU.
#   tests/addin-hang/group.sh 'cmotionsw.dll' 'fworks\fworks.dll' ...
set -u
HERE="$(cd "$(dirname "$0")/../.." && pwd)"; W="$HERE/scripts/sw-env.sh"; SWD='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
alive() { pgrep -if 'C:.Program Files.SOLIDWORKS Corp.SOLIDWORKS.SLDWORKS.exe' >/dev/null; }
swpid() { for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1; }
"$W" wineserver -k 2>/dev/null; sleep 2; ("$HOME/.local/share/solidworks-wine/bin/solidworks" &)
for i in $(seq 1 60); do sleep 3; alive && break; done; sleep 60
A=(); for d in "$@"; do A+=("$SWD\\$d"); done
WINEDEBUG=-all timeout 180 "$W" wine 'C:\swtests\hang.exe' "${A[@]}" 2>/dev/null | tr -d '\r' | grep -E '^open|^load -1' ; rc=${PIPESTATUS[0]}
sleep 20; p=$(swpid); t1=$(awk '{print $14+$15}' /proc/$p/task/$p/stat); sleep 5; t2=$(awk '{print $14+$15}' /proc/$p/task/$p/stat)
cpu=$(( (t2 - t1) * 100 / (5 * $(getconf CLK_TCK)) ))
echo "GROUP [$*] -> rc=$rc main thread ${cpu}% $([ $cpu -ge 80 ] && echo SPINNING || echo ok)"
