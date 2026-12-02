"""Measures the RAM disk format of Lamac's CP/M (2026-11-15, for mzrview): Lamac's CP/M 1.4 (../Martin-MZ-FDC/Diskety/
CPMv14 System.dsk in drive 0) formats the MZ-1R18 RAM disk of the emulator (its E:, 1024 KB), SAVE writes files of
known sizes there (one over several extents, one of user 3); then the RAM disk image is read and its directory
printed. A screenshot to work/lamac/4-dir-e.png, the image (1 MB) to work/lamac/rd-read.bin.

    python tools/emu/lamac_ramdisk.py

Result (docs/vyvoj.md, "Prohlížeč MZR"): the directory is block 0 (4 KB, 128 entries), entry 0 is a mark (user 1Fh,
bytes 8-15 = 08h-0Fh), 4 KB blocks with 8-bit numbers.
"""
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mzemu import Emu  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'work', 'lamac')
DSK = os.path.join(os.path.dirname(ROOT), 'Martin-MZ-FDC', 'Diskety', 'CPMv14 System.dsk')
CMDS = ('save 1 e:one.com', 'save 20 e:twenty.dat', 'save 200 e:big.bin', 'user 3', 'save 2 e:user3.txt',
        'user 0', 'dir e:')


def type_text(emu, text):
    names = {'\r': 'CR', ' ': 'SPACE'}
    for ch in text:
        emu.key(names.get(ch, ch.upper() if ch.isalpha() else ch), 2, 3)


def main():
    os.makedirs(OUT, exist_ok=True)
    dsk = os.path.join(OUT, 'sys.dsk')
    shutil.copyfile(DSK, dsk)
    rd = os.path.join(OUT, 'rd.bin')
    open(rd, 'wb').write(bytes(16 * 1024 * 1024))
    with Emu(fdd={0: dsk}, ramdisk=rd) as emu:
        emu.reset()
        emu.run(1500)                       # the IPL boots the floppy
        for cmd in CMDS:
            type_text(emu, cmd + '\r')
            emu.run(400)
        emu.screenshot(os.path.join(OUT, '4-dir-e.png'))
        regions = emu.regions(refresh=True)
        data = b''.join(emu.region('ramdisk_std', 0, regions[('ramdisk_std', n)]['size'], n) for n in range(16))
    open(os.path.join(OUT, 'rd-read.bin'), 'wb').write(data)
    used = [i // 1024 for i in range(0, len(data), 1024) if any(data[i:i + 1024])]
    print('used KB blocks:', used[:60])
    for off in range(0, 0x2000, 32):
        e = data[off:off + 32]
        if e[0] != 0xE5 and any(e):
            print('%04X' % off, e.hex(' '))


if __name__ == '__main__':
    main()
