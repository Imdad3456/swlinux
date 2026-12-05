#!/usr/bin/env bash
# Take N backtraces of SOLIDWORKS' UI thread with winedbg (each pauses SOLIDWORKS briefly) and summarize which
# functions appear most often across the stacks. Use while doing the slow thing.   tools/stack-sample.sh [N=12]
set -u
N="${1:-12}"; W="$(cd "$(dirname "$0")/.." && pwd)/scripts/sw-env.sh"
OUT="$HOME/.local/share/solidworks-wine/logs/stacks-$(date +%Y%m%d-%H%M%S).txt"
dbg() { WINEDEBUG=-all timeout 60 "$W" wine winedbg 2>/dev/null | tr -d '\r'; }
wpid=$(printf 'info proc\nquit\n' | dbg | awk "/'SLDWORKS.exe'/{print \$1; exit}")
[ -n "$wpid" ] || { echo "SOLIDWORKS is not running" >&2; exit 1; }
main=$(printf 'attach 0x%s\ninfo thread\ndetach\nquit\n' "$wpid" | dbg | awk '/SLDWORKS.exe/{getline; print $1; exit}')
echo "pid 0x$wpid, UI thread 0x$main: taking $N backtraces..."
: > "$OUT"
for i in $(seq 1 "$N"); do
  echo "== sample $i" >> "$OUT"
  printf 'attach 0x%s\nbt 0x%s\ndetach\nquit\n' "$wpid" "$main" | dbg | grep -E '^\s*[=>]*[0-9]+ 0x' | head -40 >> "$OUT"
  sleep 1
done
python3 -I - "$OUT" <<'PY'
import sys, re, collections
frames = collections.Counter(); top = collections.Counter(); n = 0; cur = []
def flush():
    global cur
    if cur:
        seen = set()
        for f in cur:
            if f not in seen: frames[f] += 1; seen.add(f)
        top[cur[0]] += 1
    cur = []
for l in open(sys.argv[1]):
    if l.startswith('== sample'): flush(); n += 1; continue
    m = re.search(r'0x[0-9a-f]+\s+(.*?)(?:\s+\[|$)', l.strip())
    if not m: continue
    f = re.sub(r'\(.*', '', m.group(1)).strip()
    f = re.sub(r'\+0x[0-9a-f]+', '', f) if ' in ' not in f else f.split(' in ')[-1] + '!' + f.split(' in ')[0].split('+')[0]
    cur.append(f)
flush()
print(f"{n} samples. Innermost frame:")
for k, c in top.most_common(10): print(f"  {c:3d}  {k}")
print("Frames present in most stacks:")
for k, c in frames.most_common(30): print(f"  {c:3d}/{n}  {k}")
print("raw:", sys.argv[1])
PY
