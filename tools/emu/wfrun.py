"""Run build/wftest.mzf (src/test/wftest.asm) in an emulator (MZ800EMU_DIR, else the release) and print its MZ-700
screen as text; the frame as work/wftest-<tag>.png. From the root of the repo, after build.cmd.

    python tools/emu/wfrun.py TAG                         the release 2.0.7: "DIRECT WRITE (OLD EMULATOR)"
    MZ800EMU_DIR=work/emu-dev python tools/emu/wfrun.py dev   the own build: "ALL 12 AS WF".
    python tools/emu/wfrun.py TAG build/iowait.mzf 250    another MZF in the MZ-700 mode (IOWAIT: 250 frames)
    ... TAG MZF FRAMES rev2                               the card as uc3 v0.37 (own build only)
"""
import base64
import os
import struct
import sys
import zlib

sys.path.insert(0, 'tests/emu')
from common import Emu, fresh_sd  # noqa: E402

TAG = sys.argv[1] if len(sys.argv) > 1 else 'emu'
MZF = sys.argv[2] if len(sys.argv) > 2 else 'build/wftest.mzf'
FRAMES = int(sys.argv[3]) if len(sys.argv) > 3 else 30
REV2 = 'rev2' in sys.argv[4:]          # the own build: uc3 v0.37 (UC API rev 2)
mzf = open(MZF, 'rb').read()
hdr, body = mzf[:128], mzf[128:]
load = hdr[0x14] | (hdr[0x15] << 8)
size = hdr[0x12] | (hdr[0x13] << 8)
asc = [0x00, 0x61, 0x62, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6B, 0x6A, 0x2F, 0x2A, 0x2E, 0x2D,
       0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x29, 0x4F, 0x2C, 0x51, 0x2B, 0x57, 0x49,
       0x55, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F,
       0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x52, 0x59, 0x54, 0xBE, 0xBF]
dc2a = {dc: chr(0x20 + i) for i, dc in enumerate(asc)}


def png(path, w, h, rgb):
    raw = b''.join(b'\x00' + rgb[y * w * 3:(y + 1) * w * 3] for y in range(h))

    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) +
                           chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


with Emu(unicard_sd=fresh_sd('sd-wf-' + TAG), unicard_rev2=REV2) as emu:
    emu.run(60)
    emu.poke(load, body[:size])
    emu.set_pc(load)
    emu.run(FRAMES)
    vram = emu.mem(0xD000, 1000)
    for row in range(25):
        line = ''.join(dc2a.get(b, '·') for b in vram[row * 40:(row + 1) * 40])
        print('%2d|%s|' % (row, line))
    r = emu.call('get_frame_screenshot_raw')
    if r.get('available'):
        w, h, bpp = r['width'], r['height'], r['bytes_per_pixel']
        d = base64.b64decode(r['data_b64'])
        rgb = b''.join(d[i:i + 3] for i in range(0, len(d), bpp))
        png('work/wftest-%s.png' % TAG, w, h, rgb)
        print('frame work/wftest-%s.png %dx%d' % (TAG, w, h))
