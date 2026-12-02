"""CG fonts for the option "run with another character set" (docs/plan.md, M3): files of 4096 bytes in
/unicard/umgr/fonts/ on the SD card, copied into the CG-RAM (C000h-CFFFh in the MZ-700 mode) before a program is
started, instead of the machine's CG-ROM.

    python tools/cgfont.py japan OUT.cgf     the Japanese font of Unicard Manager V2.11b (ZX7-packed in
                                             ..\\unimanager\\sharp_init.asm, japan_cgrom)

Fonts of the MZ are allowed in this repository (the author's exception, docs/rozhodnuti.md).
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
V211 = os.path.join(os.path.dirname(ROOT), 'unimanager', 'sharp_init.asm')


def dzx7(src):
    """ZX7 (Einar Saukas) standard decompression."""
    out = bytearray()
    pos = [0]
    bits = {'mask': 0, 'value': 0}

    def byte():
        b = src[pos[0]]
        pos[0] += 1
        return b

    def bit():
        bits['mask'] >>= 1
        if bits['mask'] == 0:
            bits['mask'] = 0x80
            bits['value'] = byte()
        return 1 if bits['value'] & bits['mask'] else 0

    out.append(byte())
    while True:
        if not bit():
            out.append(byte())
            continue
        n = 0
        while not bit():
            n += 1
        if n > 15:
            return bytes(out)
        length = 1
        for _ in range(n):
            length = length << 1 | bit()
        length += 1
        offset = byte()
        if offset >= 128:
            hi = 0
            for _ in range(4):
                hi = hi << 1 | bit()
            offset = (offset & 127 | hi << 7) + 128
        offset += 1
        for _ in range(length):
            out.append(out[-offset])


def japan():
    text = open(V211, encoding='latin-1').read()
    body = text[text.index('japan_cgrom:'):text.index('dzx7_standard:')]
    data = bytearray()
    for line in body.split('\n')[1:]:
        line = line.split(';')[0]
        if 'db' in line:
            data += bytes(int(x, 16) for x in re.findall(r'0x([0-9A-Fa-f]{2})', line))
    return dzx7(bytes(data))


def main():
    kind, out = sys.argv[1], sys.argv[2]
    if kind != 'japan':
        raise SystemExit('unknown font %r' % kind)
    font = japan()
    if len(font) != 4096:
        raise SystemExit('japan: %d bytes after unpacking, expected 4096' % len(font))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, 'wb') as f:
        f.write(font)
    print('%s: %d bytes' % (out, len(font)))


if __name__ == '__main__':
    main()
