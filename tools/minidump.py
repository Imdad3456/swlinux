#!/usr/bin/env python3
"""Minimal Windows minidump reader: exception record, faulting module+offset, module list,
and a heuristic stack scan (return-address candidates that fall inside loaded modules).
Usage: python3 -I tools/minidump.py file.dmp [--modules] [--stack N]
"""
import struct, sys

def rd(f, off, fmt):
    f.seek(off); return struct.unpack(fmt, f.read(struct.calcsize(fmt)))

def utf16(f, rva):
    (n,) = rd(f, rva, '<I'); f.seek(rva + 4); return f.read(n).decode('utf-16-le', 'replace')

def main():
    path = sys.argv[1]; show_mods = '--modules' in sys.argv
    nstack = int(sys.argv[sys.argv.index('--stack') + 1]) if '--stack' in sys.argv else 40
    f = open(path, 'rb')
    sig, ver, nstreams, dir_rva = rd(f, 0, '<4sIII')
    assert sig == b'MDMP', 'not a minidump'
    streams = {}
    for i in range(nstreams):
        t, size, rva = rd(f, dir_rva + 12 * i, '<III'); streams[t] = (size, rva)
    mods = []
    if 4 in streams:
        _, rva = streams[4]; (n,) = rd(f, rva, '<I')
        for i in range(n):
            base, size, _cs, _ts, name_rva = rd(f, rva + 4 + 108 * i, '<QIIII')
            mods.append((base, size, utf16(f, name_rva)))
    mods.sort()
    def where(a):
        for b, s, nm in mods:
            if b <= a < b + s: return f'{nm.split(chr(92))[-1]}+0x{a - b:x}'
        return None
    mem = []  # (start, size, rva) from MemoryListStream (5) / Memory64ListStream (9)
    if 5 in streams:
        _, rva = streams[5]; (n,) = rd(f, rva, '<I')
        for i in range(n):
            st, sz, mrva = rd(f, rva + 4 + 16 * i, '<QII'); mem.append((st, sz, mrva))
    if 9 in streams:
        _, rva = streams[9]; n, base_rva = rd(f, rva, '<QQ'); cur = base_rva
        for i in range(n):
            st, sz = rd(f, rva + 16 + 16 * i, '<QQ'); mem.append((st, sz, cur)); cur += sz
    def readmem(addr, n):
        for st, sz, mrva in mem:
            if st <= addr and addr + n <= st + sz:
                f.seek(mrva + addr - st); return f.read(n)
        return None
    if 6 in streams:
        _, rva = streams[6]
        tid, _a, code, flags, rec, addr, nparams, _b = rd(f, rva, '<IIIIQQII')
        params = rd(f, rva + 40, '<15Q')[:nparams]
        ctx_size, ctx_rva = rd(f, rva + 8 + 152, '<II')
        print(f'thread 0x{tid:x} exception 0x{code:08x} at 0x{addr:x} -> {where(addr)}  params {[hex(p) for p in params]}')
        if ctx_size >= 0x4d0:  # x64 CONTEXT
            regs = rd(f, ctx_rva + 0x78, '<16Q'); rip = rd(f, ctx_rva + 0xf8, '<Q')[0]
            names = 'rax rcx rdx rbx rsp rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split()
            print('  rip', hex(rip), where(rip))
            print('  ' + ' '.join(f'{n}={v:x}' for n, v in zip(names, regs)))
            rsp = regs[4]; data = readmem(rsp, nstack * 8 * 4) or readmem(rsp, nstack * 8)
            if data:
                print('  stack scan (return-address candidates):')
                k = 0
                for i in range(0, len(data) - 7, 8):
                    v = struct.unpack_from('<Q', data, i)[0]; w = where(v)
                    if w: print(f'    [rsp+0x{i:x}] {v:x} {w}'); k += 1
                    if k >= nstack: break
    if show_mods:
        for b, s, nm in mods: print(f'{b:016x} {s:9x} {nm}')

main()
