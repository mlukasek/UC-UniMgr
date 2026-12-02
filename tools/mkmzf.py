"""Wrap a binary into an MZF file (Sharp tape format): 128-byte header + body.

    python tools/mkmzf.py IN.bin OUT.mzf --name NAME --load 2000 [--exec 2000] [--limit 6000]
                          [--sym IN.sym --resident resident_end=6000]

Header: 0 type (01h = machine code), 1-17 name (Sharp ASCII, 0Dh terminated), 12h size, 14h load address,
16h exec address, the rest zeros.

Taken over from MZ-Hlubina. The body must end below --limit (default 8000h: in MZ-800 mode the VRAM is mapped
at 8000h-BFFFh while the IPL / monitor loads a program). The manager core uses 6000h: 6000h-FFFFh belong to the
work area, the directory and the module slot (docs/vyvoj.md, memory map). Its start-only code (src/core/init.asm)
lies above the label resident_end and may reach into the work area up to 7000h (font_build's glyphs there): --limit
7000, and --resident checks that the label (from the --sym file) is not above 6000h.
"""
import argparse


def mzf(body, name, load, exec_addr, ftype=1):
    hdr = bytearray(128)
    hdr[0] = ftype
    n = name.upper().encode('ascii')[:16]
    hdr[1:1 + len(n)] = n
    hdr[1 + len(n)] = 0x0D
    hdr[0x12:0x14] = len(body).to_bytes(2, 'little')
    hdr[0x14:0x16] = load.to_bytes(2, 'little')
    hdr[0x16:0x18] = exec_addr.to_bytes(2, 'little')
    return bytes(hdr) + bytes(body)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('inp')
    ap.add_argument('out')
    ap.add_argument('--name', required=True)
    ap.add_argument('--load', default='2000')
    ap.add_argument('--exec', dest='exec_addr', default=None)
    ap.add_argument('--limit', default='8000')
    ap.add_argument('--sym', default=None)
    ap.add_argument('--resident', default=None, help='LABEL=ADDR: the label of the --sym file at most ADDR')
    a = ap.parse_args()
    load = int(a.load, 16)
    limit = int(a.limit, 16)
    exec_addr = int(a.exec_addr, 16) if a.exec_addr else load
    body = open(a.inp, 'rb').read()
    if load + len(body) > limit:
        raise SystemExit('program 0x%04X-0x%04X runs over the limit 0x%04X'
                         % (load, load + len(body) - 1, limit))
    note = ''
    if a.resident:
        label, addr = a.resident.split('=')
        addr = int(addr, 16)
        sym = {}
        for line in open(a.sym):
            p = line.split()
            if len(p) >= 3 and p[1].upper() == 'EQU':
                sym[p[0]] = int(p[2].rstrip('Hh'), 16)
        if label not in sym:
            raise SystemExit('%s: no label %s' % (a.sym, label))
        if sym[label] > addr:
            raise SystemExit('the resident part ends at %s = 0x%04X, over 0x%04X' % (label, sym[label], addr))
        note = ', resident part to 0x%04X: %d bytes free below 0x%04X' % (sym[label] - 1, addr - sym[label], addr)
    with open(a.out, 'wb') as f:
        f.write(mzf(body, a.name, load, exec_addr))
    print('%s: %d bytes, 0x%04X-0x%04X, exec 0x%04X, %d bytes free below 0x%04X%s'
          % (a.out, len(body), load, load + len(body) - 1, exec_addr, limit - load - len(body), limit, note))


if __name__ == '__main__':
    main()
