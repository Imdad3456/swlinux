#!/usr/bin/env bash
# CPU used by each process in the display pipeline over N seconds (while you use SOLIDWORKS):
# SOLIDWORKS (all threads + its UI thread), wineserver, Xwayland, kwin, and the busiest others.
#   tools/cpu-split.sh [seconds=30]
SECS="${1:-30}"; HZ=$(getconf CLK_TCK)
sw=$(for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) tr '\0' '\n' </proc/$p/environ | grep -q 'solidworks-wine/prefix$' && echo $p;; esac; done | head -1)
snap() { for p in /proc/[0-9]*; do [ -r $p/stat ] && awk -v p="${p#/proc/}" '{c=$0; sub(/^[^)]*\) /,"",c); split(c,f," "); print p, f[12]+f[13]}' $p/stat 2>/dev/null; done; }
t1=$(awk '{print $14+$15}' /proc/$sw/task/$sw/stat); snap > /tmp/cpu-split.a; sleep "$SECS"
t2=$(awk '{print $14+$15}' /proc/$sw/task/$sw/stat); snap > /tmp/cpu-split.b
echo "SOLIDWORKS UI thread: $(( (t2-t1)*100/(SECS*HZ) ))% of one core"
join <(sort /tmp/cpu-split.a) <(sort /tmp/cpu-split.b) | awk -v hz=$HZ -v s=$SECS '{d=$3-$2; if (d>0) print d*100/(hz*s), $1}' | sort -rn | head -12 |
while read pct pid; do printf "%5.1f%%  %-7s %s\n" "$pct" "$pid" "$(tr '\0' ' ' </proc/$pid/cmdline 2>/dev/null | cut -c1-70)"; done
