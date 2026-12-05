#!/usr/bin/env bash
# Build and run the SOLIDWORKS API tests against a running SOLIDWORKS (started if needed).
#   tests/swtest/run.sh            results in logs/swtest-<ts>.txt and C:\swtests\
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
W="$HERE/scripts/sw-env.sh"
PREFIX="$("$W" bash -c 'echo $WINEPREFIX')"
OUT="$PREFIX/drive_c/swtests"; mkdir -p "$OUT" "$HERE/logs"
SW='C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS'
CSC='C:\windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
cp "$HERE/tests/swtest/swtest.cs" "$OUT/swtest.cs"

"$W" wine "$CSC" /nologo /platform:x64 /target:exe /out:'C:\swtests\swtest.exe' \
  /link:"$SW\\api\\redist\\SolidWorks.Interop.sldworks.dll" /link:"$SW\\api\\redist\\SolidWorks.Interop.swconst.dll" \
  'C:\swtests\swtest.cs' 2>/dev/null | tr -d '\r' | grep -vE '^\s*$' || true
[ -f "$OUT/swtest.exe" ] || { echo "compile failed"; exit 2; }

if [ "${SW_TEST_NO_LAUNCH:-0}" != 1 ] && ! pgrep -f 'SOLIDWORKS Corp.SOLIDWORKS.SLDWORKS.exe' >/dev/null; then
  echo "starting SOLIDWORKS..."; ("$HOME/.local/share/solidworks-wine/bin/solidworks" &); sleep 60
fi

LOG="$HERE/logs/swtest-$(date +%Y%m%d-%H%M%S).txt"
WINEDEBUG=-all timeout 900 "$W" wine 'C:\swtests\swtest.exe' "$@" 2>/dev/null | tr -d '\r' | tee "$LOG"
rc=${PIPESTATUS[0]}

# Viewport image: fail if (almost) uniform, e.g. a black 3D view
if [ -f "$OUT/block-iso.png" ]; then
  python3 -I - "$OUT/block-iso.png" <<'EOF' | tee -a "$LOG"
import sys, zlib, struct
d = open(sys.argv[1], 'rb').read()
assert d[:8] == b'\x89PNG\r\n\x1a\n'
w, h, bd, ct = struct.unpack('>IIBB', d[16:26])
idat = b''; i = 8
while i < len(d):
    n, t = struct.unpack('>I4s', d[i:i+8]);
    if t == b'IDAT': idat += d[i+8:i+8+n]
    i += 12 + n
raw = zlib.decompress(idat); bpp = {2: 3, 6: 4, 0: 1, 4: 2}.get(ct, 3)
stride = w * bpp + 1; vals = set(); dark = 0; tot = 0
for y in range(0, h, max(1, h // 64)):
    row = raw[y*stride+1:(y+1)*stride]
    for x in range(0, w, max(1, w // 64)):
        px = row[x*bpp:x*bpp+3] if bpp >= 3 else row[x*bpp:x*bpp+1]*3
        vals.add(bytes(px)); tot += 1; dark += sum(px) < 30
ok = len(vals) > 8 and dark / tot < 0.9
print(('INFO' if ok else 'FAIL') + f' viewport export pixels  {w}x{h}, {len(vals)} distinct sampled colors, {100*dark//tot}% near-black'
      + '  (known issue: Save As image is garbled/tiled under Wine; inspect C:\\swtests\\block-iso.png)')
EOF
fi
echo "log: $LOG"
exit $rc
