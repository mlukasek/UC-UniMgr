"""Measures the RAM file format of MZ-800 BASIC (2026-11-15, for mzrview): BASIC 1Z-016A (../SW/BASIC_1Z-016A.mzf, run
from the manager in the emulator) with the MZ-1R18 RAM disk; the commands below save files of known contents to
"RAM:", then the RAM disk image is read and its start printed. Screenshots to work/basic/NN.png, the image (64 KB of
bank 0, all of it to rd-read.bin).

    python tools/emu/basic_ramdisk.py [command ...]

Without commands the default list (CMDS) runs. A command is typed with CR after it; "@N" waits N frames.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tests', 'emu'))
from common import Emu, SYM, fresh_sd, idle, press, screen, start  # noqa: E402

OUT = os.path.join(ROOT, 'work', 'basic')
BASIC = os.path.join(os.path.dirname(ROOT), 'SW', 'BASIC_1Z-016A.mzf')
CMDS = ['@200', 'DIR "RAM:"', '@100']


def type_text(emu, text):
    """Type text; SHIFT held a moment before a shifted character (else BASIC sometimes reads the key alone: '2'
    for '"')."""
    names = {'\r': 'CR', ' ': 'SPACE'}
    shifted = {'"': '2', '#': '3', '$': '4', '%': '5', '&': '6', "'": '7', '(': '8', ')': '9'}
    for ch in text:
        if ch in shifted:
            emu.call('input_press_key', {'key': 'SHIFT'})
            emu.run(2)
            emu.key(shifted[ch], 2, 1)
            emu.call('input_release_key', {'key': 'SHIFT'})
            emu.run(2)
        else:
            emu.key(names.get(ch, ch), 2, 3)


def main():
    cmds = sys.argv[1:] or CMDS
    os.makedirs(OUT, exist_ok=True)
    rd = os.path.join(OUT, 'rd.bin')
    open(rd, 'wb').write(bytes(16 * 1024 * 1024))
    sd = fresh_sd('sd-basic', extra={'BAS/basic.mzf': open(BASIC, 'rb').read()})
    with Emu(unicard_sd=sd, ramdisk=rd) as emu:
        start(emu, tb_flags=2)
        idle(emu)
        press(emu, 'CR')                    # into BAS (the first directory)
        press(emu, 'DOWN')                  # basic.mzf
        emu.key('CR')
        emu.run(20)
        emu.key('Y')
        emu.run(400)                        # loading, BASIC starts
        n = 0
        emu.screenshot(os.path.join(OUT, '%02d.png' % n))
        for c in cmds:
            if c.startswith('@'):
                emu.run(int(c[1:]))
            else:
                type_text(emu, c + '\r')
                emu.run(60)
            n += 1
            emu.screenshot(os.path.join(OUT, '%02d.png' % n))
        regions = emu.regions(refresh=True)
        data = b''.join(emu.region('ramdisk_std', 0, regions[('ramdisk_std', b)]['size'], b) for b in range(2))
    open(os.path.join(OUT, 'rd-read.bin'), 'wb').write(data)
    used = [i // 256 for i in range(0, len(data), 256) if any(data[i:i + 256])]
    print('used 256-byte blocks:', used[:60])
    for off in range(0, 0x200, 32):
        print('%04X' % off, data[off:off + 32].hex(' '),
              ''.join(chr(b) if 32 <= b < 127 else '.' for b in data[off:off + 32]))


if __name__ == '__main__':
    main()
