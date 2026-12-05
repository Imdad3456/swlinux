#!/usr/bin/env bash
# Remove the legacy per-file overlays (build-wine-patches.sh) from a prefix that now uses the pinned runtime, whose
# builtin DLLs already contain the patches: restore *.wine-orig placeholders and delete the per-program native
# overrides for the patched DLLs. Idempotent.   SW_PREFIX=... scripts/clean-overlays.sh
set -euo pipefail
W="$(cd "$(dirname "$0")" && pwd)/sw-env.sh"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
n=0
while IFS= read -r -d '' o; do mv -f "$o" "${o%.wine-orig}"; n=$((n+1)); done < <(find "$PREFIX/drive_c" -name '*.wine-orig' -print0)
echo "restored $n placeholder DLL(s)"
# only inside this prefix (the download folder may be shared with other prefixes)
for f in "$PREFIX"/drive_c/swdist/*/sldim/wininet.dll; do [ -f "$f" ] && rm -f "$f" && echo "removed ${f##*/drive_c/}"; done
for exe in SLDWORKS.exe msiexec.exe sldIM.exe sldBgDwld.exe startswinstall.exe startswinstallhelper.exe cscript.exe seek_test.exe; do
  for dll in comctl32 msi msado15 msdasql wininet; do
    "$W" wine reg delete "HKCU\\Software\\Wine\\AppDefaults\\$exe\\DllOverrides" /v "$dll" /f >/dev/null 2>&1 && echo "override removed: $exe $dll" || true
  done
done
"$W" wineserver -k 2>/dev/null || true
