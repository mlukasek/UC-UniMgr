"""The module newimg (SHIFT+K, F5 Tools, Disk): new empty images (the author 2026-11-25).

Each kind is made in the emulator and compared byte for byte with an image made here from the formats (independent
of the module): an empty MZQ (00 16 16 A5, 0 blocks, "CRC", zeros up to the firmware's QD size); Extended CPC DSK of
Sharp Disk BASIC (FSMZ, as mzdisk --format-basic: inverted data, DINFO in block 15, the directory from block 16,
logical track T = DSK track T xor 1, the side in the IDs inverted as on a real Disk BASIC floppy) and of CP/M (as
Lamac's CP/M 1.4 floppy and mzdisk --format-cpm: E5h, the boot track 16 x 256 B on cylinder 0 side 1, interleave
1,6,2,7,... and 1,7,13,... for HD); MZR of zeros. Every sector's data length is 128 << N. The viewer of the disk
(dskview) reads the new Disk BASIC and CP/M disks: no files, 48 of 1279 sectors used. A name without an extension
gets the kind's one; an existing file: the question, N keeps it; ESC while writing deletes the part written; the
browser comes back on the new file. All the kinds with the release 2.0.7, four of them with the own build (the same
writer; the suite stays quick).

    python tests/emu/run_newimg.py      (after build.cmd)
"""
import os

from common import DEV_EMU, SYM, Emu, alt, check, finish, fresh_sd, idle, press, screen, skip_cloud, start, type_text

TBF_NOFX = 2
QD_SIZE = 0xEFFF + 16
MAP9 = [1, 6, 2, 7, 3, 8, 4, 9, 5]
MAP18 = [1, 7, 13, 2, 8, 14, 3, 9, 15, 4, 10, 16, 5, 11, 17, 6, 12, 18]
# (list row, name typed, the file, the reference)
CASES = [
    (0, 'q.mzq', 'q.mzq', lambda: b'\x00\x16\x16\xa5\x00CRC' + bytes(QD_SIZE - 8)),
    (1, 'b320', 'b320.dsk', lambda: ref_dsk('fsmz', 40, 16)),
    (2, 'b640.dsk', 'b640.dsk', lambda: ref_dsk('fsmz', 80, 16)),
    (3, 'c360.dsk', 'c360.dsk', lambda: ref_dsk('cpm', 40, 9)),
    (4, 'c720.dsk', 'c720.dsk', lambda: ref_dsk('cpm', 80, 9)),
    (5, 'c1440.dsk', 'c1440.dsk', lambda: ref_dsk('cpm', 80, 18)),
    (6, 'r64.mzr', 'r64.mzr', lambda: bytes(64 * 1024)),
    (7, 'r256.mzr', 'r256.mzr', lambda: bytes(256 * 1024)),
    (8, 'r1m.mzr', 'r1m.mzr', lambda: bytes(1024 * 1024)),
]


def ref_dsk(kind, cyls, nsec):
    hdr = bytearray(256)
    hdr[:34] = b'EXTENDED CPC DSK File\r\nDisk-Info\r\n'
    hdr[34:48] = b'UC-UniMgr 3.0 '
    hdr[0x30], hdr[0x31] = cyls, 2
    out = []
    for c in range(cyls):
        for s in range(2):
            if kind == 'fsmz' or (c == 0 and s == 1):
                n, size_code, ids, fill = 16, 1, list(range(1, 17)), 0xFF
                head = s ^ 1 if kind == 'fsmz' else s
            else:
                n, size_code, fill, head = nsec, 2, 0xE5, s
                ids = MAP9 if nsec == 9 else MAP18
            ti = bytearray(256)
            ti[:12] = b'Track-Info\r\n'
            ti[0x10], ti[0x11], ti[0x14], ti[0x15], ti[0x16], ti[0x17] = c, s, size_code, n, 0x4E, fill
            data = bytearray()
            for k, r in enumerate(ids):
                ti[0x18 + 8 * k:0x20 + 8 * k] = bytes([c, head, r, size_code, 0, 0]) + (128 << size_code).to_bytes(2, 'little')
                sec = bytearray([fill]) * (128 << size_code)
                if kind == 'fsmz' and c == 0:
                    block = ((c * 2 + s) ^ 1) * 16 + r - 1
                    true = None
                    if block == 15:                     # DINFO: volume 0, the file area and used 30h, the blocks
                        true = bytearray(256)
                        true[1] = true[2] = 0x30
                        true[4:6] = (min(cyls * 2 * 16, 0x30 + 2000) - 1).to_bytes(2, 'little')
                    elif block == 16:                   # the directory's first block
                        true = bytearray(256)
                        true[0], true[1] = 0x80, 0x01
                    if true is not None:
                        sec = bytearray(255 - x for x in true)
                data += sec
            hdr[0x34 + c * 2 + s] = (256 + len(data)) // 256
            out.append(bytes(ti) + bytes(data))
    return bytes(hdr) + b''.join(out)


def text_has(emu, s):
    return any(s in line for line in screen(emu, SYM)[0])


def cursor_name(emu):
    return screen(emu, SYM)[0][23][1:30].rstrip()


def make(emu, row, name):
    """SHIFT+K, the kind on the row, the name (the default deleted), CR."""
    alt(emu, 'K')
    for _ in range(row):
        press(emu, 'DOWN')
    press(emu, 'CR')
    for _ in range(14):
        press(emu, 'DEL')
    type_text(emu, name)
    press(emu, 'CR')


def wait_done(emu, frames=20000):
    """Until the window of the writing is gone."""
    for _ in range(frames // 50):
        if not text_has(emu, 'Creating '):
            break
        emu.run(50)
    idle(emu)


def mount_question(fname):
    """The question of the module mounts for the new image (the author 2026-11-26: mount offered at once, CR)."""
    if fname.endswith('.dsk'):
        return 'Mount %s' % fname, '[A]  [B]  [C]  [D]'
    if fname.endswith('.mzq'):
        return 'Mount %s as Quick disk?' % fname, '[Y]es   [N]o'
    return 'Mount %s as RAM disk?' % fname, '[Y]es   [R]ead-only   [N]o'


def slot(emu, name):
    for s in emu.call('media_state')['slots']:
        if s['slot'] == name:
            return s
    return None


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    sd = fresh_sd('sd-test-newimg')
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        alt(emu, 'K')
        check(p + 'SHIFT+K: the list', text_has(emu, 'New disk image') and text_has(emu, 'Floppy, CP/M 720 KB (DSK)')
              and text_has(emu, 'RAM disk 1 MB (MZR)'), repr(screen(emu, SYM)[0][5:20]))
        press(emu, 'CR')
        check(p + 'the name: the default one', text_has(emu, 'Name of the new image in /') and text_has(emu, 'new.mzq'))
        press(emu, 'ESC')
        idle(emu)
        for row, typed, fname, ref in CASES:
            if rev2 and fname not in ('q.mzq', 'b320.dsk', 'c360.dsk', 'r64.mzr'):
                continue                # (the same writer: all of them with the release, a quick part here)
            make(emu, row, typed)
            wait_done(emu)
            q, keys = mount_question(fname)
            check(p + '%s: the mount offered' % fname, text_has(emu, q) and text_has(emu, keys), q)
            if fname == 'b320.dsk':     # B: mounted to the drive B (the arrow, CR), then the panel closed
                press(emu, 'RIGHT')
                press(emu, 'CR')
                st = slot(emu, 'fdc0_fd1')
                check(p + 'b320.dsk: mounted to the drive B', bool(st and st['inserted'] and st['path'].endswith('b320.dsk')),
                      repr(st))
                check(p + 'b320.dsk: the panel of the mounted images', text_has(emu, 'Mounted images'))
            press(emu, 'ESC')           # (the others: not mounted)
            idle(emu)
            path = os.path.join(sd, fname)
            data = open(path, 'rb').read() if os.path.exists(path) else None
            want = ref()
            first = next((i for i in range(min(len(data or b''), len(want))) if data[i] != want[i]), None)
            check(p + '%s: as the format' % fname, data == want,
                  'len %s / %d, first difference %s' % (len(data) if data is not None else None, len(want), first))
            check(p + '%s: the cursor on it' % fname, cursor_name(emu) == fname, repr(cursor_name(emu)))
        # the viewer of the disk reads them
        for fname, what in (('b320.dsk', 'Volume 0, 48 of 1279 sectors used'), ('c360.dsk', 'CP/M')):
            press(emu, 'LEFT', shift=True)
            for _ in range(20):
                if cursor_name(emu) == fname:
                    break
                press(emu, 'DOWN')
            alt(emu, 'V')
            emu.run(30)
            idle(emu)
            check(p + '%s in the viewer: %s, no files' % (fname, what), text_has(emu, what)
                  and text_has(emu, 'No files.'), repr(screen(emu, SYM)[0][1:6]))
            press(emu, 'ESC')
            idle(emu)
        # there already: N keeps it
        before = open(os.path.join(sd, 'r64.mzr'), 'rb').read()
        with open(os.path.join(sd, 'r64.mzr'), 'wb') as f:
            f.write(b'keep')
        make(emu, 6, 'r64.mzr')
        check(p + 'there already: the question', text_has(emu, 'r64.mzr exists. Overwrite it?'))
        press(emu, 'N')
        idle(emu)
        check(p + 'N: kept', open(os.path.join(sd, 'r64.mzr'), 'rb').read() == b'keep')
        make(emu, 6, 'r64.mzr')
        press(emu, 'Y')
        wait_done(emu)
        check(p + 'Y: written again', open(os.path.join(sd, 'r64.mzr'), 'rb').read() == before)
        check(p + 'Y: the mount offered', text_has(emu, 'Mount r64.mzr as RAM disk?'))
        press(emu, 'ESC')
        idle(emu)
        # ESC while writing: the part deleted (CR without waiting: the writing takes a few hundred frames)
        alt(emu, 'K')
        for _ in range(5):
            press(emu, 'DOWN')
        press(emu, 'CR')
        for _ in range(14):
            press(emu, 'DEL')
        type_text(emu, 'stop.dsk')
        emu.key('CR')
        emu.run(10)
        emu.call('input_press_key', {'key': 'BREAK'})
        emu.run(20)
        emu.call('input_release_key', {'key': 'BREAK'})
        emu.run(20)
        check(p + 'ESC: stopped, the message', text_has(emu, 'Stopped: the image was deleted.'),
              repr(screen(emu, SYM)[0][8:16]))
        press(emu, 'CR')
        check(p + 'ESC: no file', not os.path.exists(os.path.join(sd, 'stop.dsk')))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
