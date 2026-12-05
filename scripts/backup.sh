#!/usr/bin/env bash
# Backup / rollback of the SOLIDWORKS environment (prefix + patched DLLs + runtime config).
#   scripts/backup.sh create [label]     snapshot (copy-on-write on btrfs/XFS, full copy elsewhere)
#   scripts/backup.sh list
#   scripts/backup.sh restore <name>     current state is first saved as <ts>-pre-restore
#   scripts/backup.sh delete <name>
# Licensing note: a backup contains the activated license's trusted storage. Restoring it on THIS machine is
# normal use; copying a prefix to another machine does not transfer a license (deactivate/activate instead).
set -euo pipefail
STATE="${SW_STATE:-$HOME/.local/share/solidworks-wine}"
BK="$STATE/backups"; mkdir -p "$BK"
W="$STATE/bin/sw-env.sh"; [ -x "$W" ] || W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
ITEMS=(prefix dlls so bin config runtime-current)

stop_wine() { SW_PREFIX="$STATE/prefix" "$W" wineserver -k 2>/dev/null || true; sleep 1; }
copy_tree() {  # src dst : reflink when the filesystem supports it
  if cp -a --reflink=always "$1" "$2" 2>/dev/null; then echo "  $(basename "$1"): reflink"
  else rm -rf "$2"; cp -a "$1" "$2"; echo "  $(basename "$1"): full copy"; fi
}

copy_prefix() {
  local src="$1" dst="$2" report
  report=$(find "$src" \( -iname cxrs -o -iname cxpa -o -iname solidworksperformance.log \) -print -quit)
  if [ -z "$report" ]; then
    copy_tree "$src" "$dst"
    return
  fi
  mkdir -p "$dst"
  if command -v rsync >/dev/null; then
    rsync -aHAX --exclude='[Cc][Xx][Rr][Ss]' --exclude='[Cc][Xx][Pp][Aa]' \
      --exclude='[Ss]olid[Ww]orks[Pp]erformance.log' "$src/" "$dst/"
  else
    tar -C "$src" --ignore-case --exclude=cxrs --exclude=cxpa --exclude=solidworksperformance.log -cf - . |
      tar -C "$dst" -xf -
  fi
  echo "  prefix: copied with crash reports excluded"
}

case "${1:-}" in
  create)
    name="$(date +%Y%m%d-%H%M%S)${2:+-$2}"; dst="$BK/$name"; mkdir -p "$dst"
    stop_wine
    for i in "${ITEMS[@]}"; do
      [ -e "$STATE/$i" ] || continue
      if [ "$i" = prefix ]; then copy_prefix "$STATE/$i" "$dst/$i"
      else copy_tree "$STATE/$i" "$dst/$i"; fi
    done
    { echo "created=$(date -Is)"; echo "label=${2:-}"
      echo "wine=$(SW_PREFIX="$STATE/prefix" "$W" wine --version 2>/dev/null)"
      [ -L "$STATE/runtime-current" ] && echo "runtime=$(readlink "$STATE/runtime-current")"; } > "$dst/MANIFEST"
    echo "backup: $dst"; du -sh --apparent-size "$dst" | awk '{print "  apparent size: "$1}'
    ;;
  list)
    for d in "$BK"/*/; do [ -f "$d/MANIFEST" ] && printf '%-40s %s\n' "$(basename "$d")" "$(grep -E '^(label|runtime)=' "$d/MANIFEST" | tr '\n' ' ')"; done
    ;;
  restore)
    src="$BK/${2:?backup name}"; [ -f "$src/MANIFEST" ] || { echo "no such backup: $2" >&2; exit 1; }
    "$0" create pre-restore >/dev/null
    stop_wine
    for i in "${ITEMS[@]}"; do
      [ -e "$src/$i" ] || continue
      rm -rf "$STATE/$i.restoring"
      if [ "$i" = prefix ]; then copy_prefix "$src/$i" "$STATE/$i.restoring"
      else copy_tree "$src/$i" "$STATE/$i.restoring"; fi
      rm -rf "$STATE/$i"; mv "$STATE/$i.restoring" "$STATE/$i"
    done
    echo "restored $2 (previous state saved as *-pre-restore)"
    ;;
  delete)
    [ -f "$BK/${2:?}/MANIFEST" ] && rm -rf "${BK:?}/$2" && echo "deleted $2"
    ;;
  *) sed -n '2,8p' "$0"; exit 2;;
esac
