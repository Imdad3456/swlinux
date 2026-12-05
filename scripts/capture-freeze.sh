#!/usr/bin/env bash
# Run this while SOLIDWORKS is frozen: records which thread spins and three backtraces of the main thread.
# Needs debugger attach allowed for the session:  sudo sysctl kernel.yama.ptrace_scope=0   (back to 1 afterwards)
#   scripts/capture-freeze.sh        -> ~/.local/share/solidworks-wine/logs/freeze-<ts>.txt
set -u
W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
OUT="$HOME/.local/share/solidworks-wine/logs/freeze-$(date +%Y%m%d-%H%M%S).txt"; mkdir -p "$(dirname "$OUT")"
[ "$(cat /proc/sys/kernel/yama/ptrace_scope 2>/dev/null || echo 0)" = 0 ] || { echo "ptrace_scope is not 0: run  sudo sysctl kernel.yama.ptrace_scope=0" >&2; exit 1; }
lpid=$(for p in $(pgrep -if 'SLDWORKS.exe'); do case "$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)" in C:*) echo $p;; esac; done | head -1)
[ -n "$lpid" ] || { echo "SOLIDWORKS is not running" >&2; exit 1; }
{
  echo "== Linux threads (top, 3 s)"; top -b -n2 -d3 -H -p "$lpid" | awk '/^ *PID/{n++} n==2' | head -8
  wpid=$(printf 'info proc\nquit\n' | WINEDEBUG=-all "$W" wine winedbg 2>/dev/null | tr -d '\r' | awk "/'SLDWORKS.exe'/{print \$1; exit}")
  main=$(printf 'attach 0x%s\ninfo thread\ndetach\nquit\n' "$wpid" | WINEDEBUG=-all "$W" wine winedbg 2>/dev/null | tr -d '\r' \
         | awk '/SLDWORKS.exe$/{getline; print $1; exit}')
  echo "== windows pid 0x$wpid main thread 0x$main"
  for i in 1 2 3; do
    echo "== backtrace $i"
    printf 'attach 0x%s\nbt 0x%s\ndetach\nquit\n' "$wpid" "$main" | WINEDEBUG=-all timeout 120 "$W" wine winedbg 2>/dev/null \
      | tr -d '\r' | grep -E '^\s*[=>]*[0-9]+ 0x' | head -30
    sleep 2
  done
} > "$OUT" 2>&1
echo "saved $OUT"; grep -m3 -E 'sld[a-z]+u|cosworks|cmotion|fworks|swngre|swbrowser|swtoolbox' "$OUT" || true
