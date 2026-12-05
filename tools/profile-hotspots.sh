#!/usr/bin/env bash
# Sample where a running SOLIDWORKS spends CPU time (all threads, user space), e.g. while you open menus.
#   tools/profile-hotspots.sh [seconds=20] [pid]     needs: perf (sudo pacman -S perf)
# Report: busiest threads, modules, and functions. Wine DLL addresses are resolved to function names with the
# unstripped DLLs of the runtime build tree; SOLIDWORKS DLLs are reported as module+offset.
set -u
SECS="${1:-20}"; PID="${2:-}"
# Re-analyse a saved recording: REANALYZE=<path prefix without extension> tools/profile-hotspots.sh <seconds> <pid>
command -v perf >/dev/null || { echo "perf not installed: sudo pacman -S perf" >&2; exit 1; }
if [ -z "$PID" ]; then
  PID=$(for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*)
          pf=$(tr '\0' '\n' </proc/$p/environ 2>/dev/null | grep ^WINEPREFIX=); case "$pf" in */prefix) echo $p;; esac;; esac; done | head -1)
fi
[ -n "$PID" ] || { echo "SOLIDWORKS (main prefix) is not running" >&2; exit 1; }
OUT="${REANALYZE:-$HOME/.local/share/solidworks-wine/logs/profile-$(date +%Y%m%d-%H%M%S)}"; mkdir -p "$(dirname "$OUT")"
if [ -z "${REANALYZE:-}" ]; then
cp /proc/$PID/maps "$OUT.maps"
# PE modules (SOLIDWORKS DLLs live in anonymous memory under Wine, so /proc/maps cannot name them)
W="$(cd "$(dirname "$0")/.." && pwd)/scripts/sw-env.sh"
export SW_PREFIX="${SW_PREFIX:-$(tr '\0' '\n' </proc/$PID/environ | sed -n 's/^WINEPREFIX=//p')}"
wpid=$(printf 'info proc\nquit\n' | WINEDEBUG=-all "$W" wine winedbg 2>/dev/null | tr -d '\r' | awk "/'SLDWORKS.exe'/{print \$1; exit}")
printf 'attach 0x%s\ninfo share\ndetach\nquit\n' "$wpid" | WINEDEBUG=-all timeout 60 "$W" wine winedbg 2>/dev/null | tr -d '\r' \
  | awk '$1=="PE"{print $2, $3, $NF}' | tr -d '-' > "$OUT.modules"
for t in /proc/$PID/task/*; do echo "$(basename $t) $(cat $t/comm 2>/dev/null)"; done > "$OUT.threads"
[ -s "$OUT.modules" ] || echo "warning: no PE module list (winedbg attach failed) - SOLIDWORKS DLLs will show as anon" >&2
WS=$(for p in $(pgrep -x wineserver; pgrep -f 'bin/wineserver'); do tr '\0' '\n' </proc/$p/environ 2>/dev/null | grep -qx "WINEPREFIX=$SW_PREFIX" && echo $p; done | sort -u | head -1)
echo "sampling pid $PID for $SECS s — use SOLIDWORKS now (open the slow menus repeatedly)..."
perf record -q -F 499 -p "$PID${WS:+,$WS}" -o "$OUT.data" -- sleep "$SECS" 2>/dev/null
perf script -i "$OUT.data" -F pid,tid,ip 2>/dev/null | awk -v ws="${WS:-0}" '{split($1, a, "/"); if (a[1] != ws) print a[2], $2}' > "$OUT.samples"
if [ -n "$WS" ]; then cp /proc/$WS/maps "$OUT.wsmaps" 2>/dev/null
  perf script -i "$OUT.data" -F pid,ip,sym,dso 2>/dev/null | awk -v ws="$WS" '$1 == ws {$1=""; $2=""; print}' > "$OUT.wssamples"; echo "$WS" > "$OUT.wspid"; fi
else
  WS="$(cat "$OUT.wspid" 2>/dev/null)"; [ -n "$WS" ] || WS=$(perf script -i "$OUT.data" -F pid,dso 2>/dev/null | awk '/wineserver/{print $1; exit}')
  perf script -i "$OUT.data" -F pid,tid,ip 2>/dev/null | awk -v ws="${WS:-0}" '{split($1, a, "/"); if (a[1] != ws) print a[2], $2}' > "$OUT.samples"
  [ -n "$WS" ] && perf script -i "$OUT.data" -F pid,ip,sym,dso 2>/dev/null | awk -v ws="$WS" '$1 == ws {$1=""; $2=""; print}' > "$OUT.wssamples"
fi
BUILD="$HOME/.local/share/solidworks-wine/src/runtime/build"
SECS="$SECS" python3 -I - "$OUT" "$PID" "$BUILD" <<'PY' | tee "$OUT.txt"
import sys, collections, os, subprocess, bisect
out, pid, build = sys.argv[1], int(sys.argv[2]), sys.argv[3]
maps = []
for line in open(out + '.maps'):
    f = line.split(None, 5)
    lo, hi = (int(x, 16) for x in f[0].split('-'))
    path = f[5].strip() if len(f) > 5 else ''
    maps.append((lo, hi, int(f[2], 16), path))
maps.sort(); starts = [m[0] for m in maps]
base = {}
for lo, hi, off, path in maps:
    if path and (path not in base or lo < base[path]): base[path] = lo
names = dict(l.split(' ', 1) for l in open(out + '.threads').read().split('\n') if ' ' in l)
pe = []
for l in open(out + '.modules'):
    f = l.split()
    if len(f) == 3: pe.append((int(f[0], 16), int(f[1], 16), f[2]))
pe.sort(); pstarts = [m[0] for m in pe]
def where(ip):
    j = bisect.bisect_right(pstarts, ip) - 1
    if j >= 0 and pe[j][0] <= ip < pe[j][1]: return 'PE:' + pe[j][2], ip - pe[j][0]
    i = bisect.bisect_right(starts, ip) - 1
    if i >= 0 and maps[i][0] <= ip < maps[i][1] and maps[i][3]:
        p = maps[i][3]; return p, ip - base[p]
    return 'anon (JIT/.NET or generated code)', 0
threads = collections.Counter(); mods = collections.Counter(); funcs = collections.Counter(); total = 0
main = collections.Counter()
for line in open(out + '.samples'):
    f = line.split()
    if len(f) < 2: continue
    tid, ip = int(f[0]), int(f[1], 16); total += 1
    p, rva = where(ip); m = p[3:] if p.startswith('PE:') else os.path.basename(p) if p.startswith('/') else p
    threads[tid] += 1; mods[m] += 1; funcs[(p, rva & ~0xff)] += 1
    if tid == pid: main[m] += 1
if not total: print("no samples (SOLIDWORKS idle?)"); sys.exit()
print(f"{total} samples")
print("\n== threads"); [print(f"{c*100/total:5.1f}%  tid {t} {names.get(str(t),'').strip()}{'  (main/UI)' if t == pid else ''}") for t, c in threads.most_common(8)]
print("\n== modules (all threads)"); [print(f"{c*100/total:5.1f}%  {m}") for m, c in mods.most_common(15)]
mt = sum(main.values())
if mt: print(f"\n== modules (main/UI thread, {mt} samples)"); [print(f"{c*100/mt:5.1f}%  {m}") for m, c in main.most_common(12)]
def resolve(p, rva):
    if p.startswith('PE:'):
        m = p[3:]
        d = os.path.join(build, 'dlls', m, 'x86_64-windows')
        cand = [os.path.join(d, f) for f in os.listdir(d)] if os.path.isdir(d) else []
        cand = [c for c in cand if os.path.basename(c).split('.')[0].lower() == m.lower() and c.endswith(('.dll', '.drv', '.exe', '.ocx'))]
        if cand:
            try:
                ib = int(subprocess.run(['x86_64-w64-mingw32-objdump', '-p', cand[0]], capture_output=True, text=True).stdout.split('ImageBase')[1].split()[0], 16)
                r = subprocess.run(['x86_64-w64-mingw32-addr2line', '-f', '-e', cand[0], hex(ib + rva)], capture_output=True, text=True).stdout.split('\n')
                if r and r[0] and r[0] != '??': return f"{m}!{r[0]}"
            except Exception: pass
        return f"{m}+{rva:#x}"
    m = os.path.basename(p)
    if '/lib/wine/' in p and m.endswith(('.dll', '.so', '.drv', '.exe')):
        arch = 'x86_64-windows' if 'x86_64-windows' in p else ('x86_64-unix' if 'x86_64-unix' in p else '')
        d = os.path.join(build, 'dlls', m.rsplit('.', 1)[0], arch, m)
        if not os.path.exists(d): d = os.path.join(build, 'dlls', m.rsplit('.', 1)[0], m)
        if os.path.exists(d):
            try:
                if arch.endswith('windows'):
                    ib = int(subprocess.run(['x86_64-w64-mingw32-objdump', '-p', d], capture_output=True, text=True).stdout.split('ImageBase')[1].split()[0], 16)
                    a = ib + rva; tool = 'x86_64-w64-mingw32-addr2line'
                else:
                    a = rva; tool = 'addr2line'
                r = subprocess.run([tool, '-f', '-e', d, hex(a)], capture_output=True, text=True).stdout.split('\n')
                if r and r[0] and r[0] != '??': return f"{m}!{r[0]}"
            except Exception: pass
    return f"{m}+{rva:#x}"
print("\n== hot spots (256-byte buckets)")
for (p, rva), c in funcs.most_common(25): print(f"{c*100/total:5.1f}%  {resolve(p, rva)}")
if os.path.exists(out + '.wssamples'):
    ws = [l.strip() for l in open(out + '.wssamples') if l.strip()]
    secs = float(os.environ.get('SECS', '0') or 0)
    print(f"\n== wineserver: {len(ws)} samples" + (f" (~{len(ws)*100/(499*secs):.0f}% of one core)" if secs else ""))
    c = collections.Counter(l for l in ws)
    for k, n in c.most_common(20): print(f"{n*100/max(1,len(ws)):5.1f}%  {k}")
print(f"\nraw data: {out}.*")
PY
