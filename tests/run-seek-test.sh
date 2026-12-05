#!/usr/bin/env bash
# Regression test for patches/wine/0001: compare system builtin vs patched 32-bit wininet.
# Expected: builtin read=0 (bug), patched read=212.
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"; W="$HERE/scripts/sw-env.sh"
P="$("$W" bash -c 'echo $WINEPREFIX')"; T="$P/drive_c/swtest"; DLL="$(dirname "$P")/dlls/i386/wininet.dll"
i686-w64-mingw32-gcc -O1 -o "$HERE/tests/seek_test.exe" "$HERE/tests/seek_test.c" -lwininet
mkdir -p "$T/builtin" "$T/patched"
cp "$HERE/tests/seek_test.exe" "$T/builtin/"; cp "$HERE/tests/seek_test.exe" "$DLL" "$T/patched/"
"$W" wine reg add 'HKCU\Software\Wine\AppDefaults\seek_test.exe\DllOverrides' /v wininet /t REG_SZ /d native,builtin /f >/dev/null
rc=0
for d in builtin patched; do
  python3 -I "$HERE/tests/seek_server.py" 8765 & sleep 1
  out="$("$W" wine "C:\\swtest\\$d\\seek_test.exe" 8765)"; echo "$d: $out"; wait
  [ "$d" = patched ] && ! grep -q 'read=212' <<<"$out" && rc=1
done
exit $rc
