#!/usr/bin/env python3
"""Sanity check of SOLIDWORKS' exported viewport PNG (tests/swtest): decodes the PNG properly (row filters
included, no PIL needed) and reports whether it looks like a rendered part on a light background rather than
a black or garbled image. Usage: check-export.py image.png   (prints one INFO/FAIL line, exit 0/1)"""
import sys, zlib, struct

def decode(path):
    d = open(path, 'rb').read()
    assert d[:8] == b'\x89PNG\r\n\x1a\n', 'not a PNG'
    w, h, bd, ct, _, _, il = struct.unpack('>IIBBBBB', d[16:29])
    assert bd == 8 and il == 0, f'unsupported PNG (bit depth {bd}, interlace {il})'
    bpp = {0: 1, 2: 3, 4: 2, 6: 4}[ct]
    idat, i = b'', 8
    while i < len(d):
        n, t = struct.unpack('>I4s', d[i:i + 8])
        if t == b'IDAT': idat += d[i + 8:i + 8 + n]
        i += 12 + n
    raw, stride = zlib.decompress(idat), w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if f == 1: line[x] = (line[x] + a) & 255
            elif f == 2: line[x] = (line[x] + b) & 255
            elif f == 3: line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line); prev = line
    def px(x, y):
        r = rows[y][x * bpp:x * bpp + bpp]
        return tuple(r[:3]) if bpp >= 3 else (r[0],) * 3
    return w, h, px

w, h, px = decode(sys.argv[1])
samples = [px(x, y) for y in range(0, h, max(1, h // 64)) for x in range(0, w, max(1, w // 64))]
dark = sum(sum(p) < 60 for p in samples) / len(samples)
colors = len(set(samples))
corners = [px(2, 2), px(w - 3, 2), px(2, h - 3), px(w - 3, h - 3)]
light_bg = all(sum(c) > 450 for c in corners)
centre = [px(x, y) for y in range(h * 3 // 8, h * 5 // 8, max(1, h // 32)) for x in range(w * 3 // 8, w * 5 // 8, max(1, w // 32))]
part = sum(sum(p) < 600 for p in centre) / len(centre)      # the part is darker than the background
ok = colors > 8 and dark < 0.5 and light_bg and part > 0.3
print(('INFO' if ok else 'FAIL') + f' viewport export pixels  {w}x{h}, {colors} distinct sampled colors, '
      f'{100 * dark:.0f}% near-black, light background corners {light_bg}, part in centre {100 * part:.0f}%')
sys.exit(0 if ok else 1)
