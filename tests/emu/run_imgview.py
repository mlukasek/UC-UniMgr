"""Image viewers (dskview, mzqview, mzrview: V or F3, the module view hands the file to them): the contents of MZQ,
DSK (Disk BASIC and CP/M) and MZR images made here, on the whole screen with the pager (PGDN, END, ESC back; TAB the
file as text, hex, then the contents again). Runs on fw 0.26 (the image read forwards) and, with the own emulator
build, on the UC API rev 2 (forwards by SEEK).

    python tests/emu/run_imgview.py      (after build.cmd)
"""
import os
import struct

from common import DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start

TBF_NOFX = 2
SYNC = b'\x00\x16\x16\xa5'


def sharp(s):
    """ASCII name to Sharp ASCII (small letters a, e, r used in the tests)."""
    return bytes({'a': 0xA1, 'e': 0x92, 'r': 0x9D}.get(c, ord(c)) for c in s)


def mzq(files, blocks=None, broken=False):
    out = bytearray(SYNC + bytes([blocks if blocks is not None else 2 * len(files)]) + b'CRC')
    for i, (ftype, name, body, load, exe) in enumerate(files):
        h = bytearray(64)
        h[0] = ftype
        n = sharp(name)
        h[1:1 + len(n)] = n
        h[1 + len(n)] = 0x0D
        h[20:26] = struct.pack('<HHH', len(body), load, exe)
        out += SYNC + b'\x00' + struct.pack('<H', 64) + h + b'CRC'
        if broken and i == len(files) - 1:
            out += b'\x55\xaa' * 8
            break
        out += SYNC + b'\x05' + struct.pack('<H', len(body)) + body + b'CRC'
    return bytes(out) + b'\x55\xaa' * 32


def select(emu, name):
    """Cursor on the entry name in the current directory (the detail row 23 shows the selected one)."""
    for _ in range(4):
        press(emu, 'UP', shift=True)
    for _ in range(16):
        if screen(emu, SYM)[0][23][1:1 + len(name) + 1] == name + ' ':
            return True
        press(emu, 'DOWN')
    return False


def shown(emu):
    """The screen once the pager has drawn its bottom line (an image is read and drawn first)."""
    for _ in range(100):
        text = screen(emu, SYM)[0]
        if text[24].startswith(' Lines'):
            emu.run(5)
            return screen(emu, SYM)[0]
        emu.run(10)
    return screen(emu, SYM)[0]


def find(text, s):
    return any(s in line for line in text)


def inv(b):
    return bytes(255 - x for x in b)


def dsk(tracks):
    """Extended CPC DSK of tracks [(cylinder, side, [(id, data)])] in the DSK order (sizes of N = 1 or 2)."""
    cyls = max(c for c, h, _ in tracks) + 1
    sides = max(h for c, h, _ in tracks) + 1
    info = bytearray(256)
    info[:34] = b'EXTENDED CPC DSK File\r\nDisk-Info\r\n'
    info[0x22:0x30] = b'run_imgview   '
    info[0x30], info[0x31] = cyls, sides
    body = b''
    for i, (c, h, secs) in enumerate(tracks):
        ti = bytearray(256)
        ti[:12] = b'Track-Info\r\n'
        ti[0x10], ti[0x11] = c, h
        n = 1 if len(secs[0][1]) == 256 else 2
        ti[0x14], ti[0x15], ti[0x16], ti[0x17] = n, len(secs), 0x4E, 0xE5
        data = b''
        for k, (sid, d) in enumerate(secs):
            ti[0x18 + 8 * k:0x20 + 8 * k] = bytes([c, h, sid, n, 0, 0]) + struct.pack('<H', len(d))
            data += d
        t = bytes(ti) + data
        t += bytes((-len(t)) % 256)
        info[0x34 + i] = len(t) // 256
        body += t
    return bytes(info) + body


def sector(content, size):
    return (bytes(content) + bytes(size))[:size]


def basic_dsk():
    """Sharp Disk BASIC: 2 cylinders x 2 sides x 16 x 256 (the rest of a real disk left out), inverted data,
    the directory sectors in the track interleaved."""
    def entry(mode, name, size, load, exe, start, prot=0):
        e = bytearray(32)
        e[0] = mode
        n = sharp(name)
        e[1:1 + len(n)] = n
        e[1 + len(n)] = 0x0D
        e[18] = prot
        e[20:26] = struct.pack('<HHH', size, load, exe)
        e[30:32] = struct.pack('<H', start)
        return bytes(e)
    d = entry(0x80, 'V', 0, 0, 0, 0) + entry(1, 'GAME', 1000, 0x1200, 0x1234, 48) + \
        entry(2, 'Kar BASIC', 309, 0, 0, 52, prot=1)
    dirsec = [sector(d[i * 256:(i + 1) * 256], 256) for i in range(8)]
    order = [1, 9, 2, 10, 3, 11, 4, 12, 5, 13, 6, 14, 7, 15, 8, 16]
    t0 = [(r, inv(dirsec[r - 1] if r <= 8 else bytes(256))) for r in order]
    ipl = b'\x03IPLPRO' + sharp('TESTDISK') + b'\r'
    dinfo = bytes([7, 0x30]) + struct.pack('<HH', 100, 1119)
    t1 = [(r, inv(sector(ipl if r == 1 else dinfo if r == 16 else b'', 256))) for r in range(1, 17)]
    other = [(r, inv(bytes(256))) for r in range(1, 17)]
    return dsk([(0, 0, t0), (0, 1, t1), (1, 0, other), (1, 1, other)])


def cpm_dsk():
    """Lamac's CP/M: 9 x 512 (the boot side 16 x 256 with the IPL, inverted), the directory on track 4 (cylinder 2,
    side 0), interleaved; BIG.DAT in two extents, 5:HELP.TXT R/O and SYS; then a data sector."""
    def entry(user, name, ext, ex, rc, ro=False, sys=False):
        e = bytearray(32)
        e[0] = user
        nm = (name.ljust(8) + ext.ljust(3)).encode()
        e[1:12] = nm
        if ro:
            e[9] |= 0x80
        if sys:
            e[10] |= 0x80
        e[12], e[15] = ex, rc
        e[16] = 2
        return bytes(e)
    d = entry(0, 'PIP', 'COM', 0, 58) + entry(0, 'BIG', 'DAT', 0, 128) + entry(5, 'HELP', 'TXT', 0, 3, True, True) + \
        entry(0, 'BIG', 'DAT', 3, 16)
    dsec = [(d + b'\xe5' * 512)[:512] if i == 0 else b'\xe5' * 512 for i in range(8)] + [bytes(range(256)) * 2]
    code = [(r, bytes([0xC3, r, 0x10]) * 170 + b'\x00\x00') for r in range(1, 10)]
    il = [1, 6, 2, 7, 3, 8, 4, 9, 5]
    t0 = [(r, b'\xe5' * 512) for r in il]
    ipl = b'\x03IPLPROCP/M \xab4.1\r'
    t1 = [(r, inv(sector(ipl if r == 1 else b'', 256))) for r in range(1, 17)]
    t4 = [(r, dsec[r - 1]) for r in il]
    return dsk([(0, 0, t0), (0, 1, t1), (1, 0, code), (1, 1, code), (2, 0, t4), (2, 1, t0)])


def mzr(boot):
    img = bytearray(b'\xff' * 65536)
    if boot:
        head = bytes([0xA5, 0, 0, 0x12, 0, 0x12, 0x32, 0x02])
        img[:9] = head + bytes([sum(bin(b).count('1') for b in head)])
        img[9:200] = bytes(range(191))
    img[0x8000:0x8100] = bytes(range(256))
    img[0xC000:0xC010] = b'\x00' * 15 + b'\x01'
    return bytes(img)


def cpm_entry(user, name, ext, ex, rc, blocks):
    """A CP/M directory entry (8-bit block numbers)."""
    return (bytes([user]) + name.ljust(8).encode() + ext.ljust(3).encode() + bytes([ex, 0, 0, rc])
            + bytes(blocks).ljust(16, b'\0'))


def lamac_dir(entries):
    """The first 4 KB of Lamac's CP/M RAM disk (E:), as Lamac's CP/M 1.4 formats it (measured in the emulator,
    work/lamac_rd.py): entry 0 its mark (user 1Fh, bytes 8-15 = 08h-0Fh), then the entries, the rest with E5h first."""
    d = bytearray(4096)
    for i in range(128):
        d[i * 32] = 0xE5
    d[0:32] = bytes([0x1F]) + bytes(7) + bytes(range(8, 16)) + bytes(16)
    for i, e in enumerate(entries):
        d[32 + i * 32:64 + i * 32] = cpm_entry(*e)
    return bytes(d)


LAMAC = [(0, 'ONE', 'COM', 0, 2, [1]), (0, 'TWENTY', 'DAT', 0, 0x28, [2, 3]),
         (0, 'BIG', 'BIN', 3, 0x10, list(range(4, 17))), (3, 'USER3', 'TXT', 0, 4, [0x11])]
SLICE0 = [(0, 'DATE', 'COM', 0, 26, [8]), (0, 'HELP', 'HLP', 1, 128, [9, 10, 11, 12, 13, 14, 15, 16]),
          (0, 'HELP', 'HLP', 3, 112, [17, 18, 19, 20, 21, 22, 23, 24]), (2, 'ZEXALL', 'COM', 0, 68, [25, 26, 27]),
          (13, 'HDIR', 'COM', 0, 11, [28])]
SLICE1 = [(0, 'ZPM3', 'COM', 0, 40, [8, 9]), (0, 'README', 'TXT', 0, 10, [10])]


def lamac_mzr():
    d = bytearray(1024 * 1024)
    d[0:4096] = lamac_dir(LAMAC)
    d[4096:0x12000] = b'\x32\x58\x02\xa7' * ((0x12000 - 4096) // 4)    # the files' data (not a directory)
    return bytes(d)


def hd1k_dir(entries):
    """The directory of an hd1k slice (RomWBW): 1024 entries, E5h, the entries first."""
    d = bytearray(b'\xe5' * 0x8000)
    for i, e in enumerate(entries):
        d[i * 32:i * 32 + 32] = cpm_entry(*e)
    return bytes(d)


def hd1k_img(size, lamac=False):
    """RomWBW hd1k: slice 0 (the boot area 16 KB, its directory at 16 KB), slice 1 at 8 MB when the size allows.
    lamac: the first 4 KB formatted by Lamac's CP/M (as MZ-RomWBW's rdtest.img)."""
    d = bytearray(size)
    d[0:4] = b'\xc3\x00\x01\x00'
    if lamac:
        d[0:4096] = lamac_dir([])
    d[0x4000:0xC000] = hd1k_dir(SLICE0)
    if size >= 0x80C000:
        d[0x804000:0x80C000] = hd1k_dir(SLICE1)
    return bytes(d)


def basic_ram(files, open_last=False):
    """The RAM file of MZ-800 BASIC (its device RAM:, measured with BASIC 1Z-016A in the emulator): the capacity
    C000h, the first free byte, 08h-0Fh in bytes 8-15; the files from 10h: the length of the rest, the state 00, the
    header block (00, 40h 00h, a QD header of 64 bytes), the data block (05, length, data). open_last: a file opened
    by WOPEN and not closed after them (its length 0, state 02)."""
    d = bytearray(65536)
    off = 0x10
    for mode, name, data, load, exe in files:
        hdr = bytearray(64)
        hdr[0] = mode
        n = name.encode('ascii') + b'\r'
        hdr[1:18] = n.ljust(17, b' ')
        hdr[20:22] = len(data).to_bytes(2, 'little')
        hdr[22:24] = load.to_bytes(2, 'little')
        hdr[24:26] = exe.to_bytes(2, 'little')
        body = b'\x40\x00' + bytes(hdr) + b'\x05' + len(data).to_bytes(2, 'little') + data
        rec = bytes([0]) + body             # the state 00, then the blocks
        d[off:off + 2 + len(rec)] = len(rec).to_bytes(2, 'little') + rec
        off += 2 + len(rec)
    if open_last:
        d[off:off + 8] = b'\x00\x00\x02\x40\x00\x03D1\r'
    d[0:4] = b'\x00\xc0' + off.to_bytes(2, 'little')
    d[8:16] = bytes(range(8, 16))
    return bytes(d)


def cells(*items):
    """A row of the CP/M listing: "uu:NAME.EXT" at 0, 26, 52, the size in KB 15 further."""
    line = ''
    for i, (name, kb) in enumerate(items):
        line = line.ljust(i * 26) + name
        line = line.ljust(i * 26 + 15) + '%dK' % kb
    return line


def files():
    big = [(2, 'PROG%02d' % i, bytes(100 + i), 0, 0) for i in range(30)]
    return {
        'IMG/test.mzq': mzq([(1, 'GAME', bytes(300), 0x1200, 0x1234), (2, 'Kar BASIC', bytes(1000), 0, 0)]),
        'IMG/broken.mzq': mzq([(1, 'ONE', bytes(10), 0x2000, 0x2000), (1, 'TWO', bytes(20), 0x3000, 0x3000)],
                              broken=True),
        'IMG/long.mzq': mzq(big),
        'IMG/not.mzq': b'Hello, not an image\r\n' * 4,
        'IMG/basic.dsk': basic_dsk(),
        'IMG/cpm.dsk': cpm_dsk(),
        'IMG/not.dsk': b'MV - CPX' + bytes(300),
        'IMG/boot.mzr': mzr(True),
        'IMG/plain.mzr': mzr(False),
        'IMG/zbig.mzr': b'\xff' * 0x80400 + b'\x12' + b'\xff' * (0x200000 - 0x80401),  # 2 MB: data at 513 KB
        'IMG/lamac.mzr': lamac_mzr(),
        'IMG/rambasic.mzr': basic_ram([(2, 'TEST', bytes(14), 0, 0), (2, 'AUTO RUN', bytes(366), 0, 0),
                                       (1, 'GAME', bytes(300), 0x1200, 0x1234)], open_last=True),
        'IMG/romwbw.img': hd1k_img(16 * 1024 * 1024),
        'IMG/mixed.img': hd1k_img(0x10000, lamac=True),
    }


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    with Emu(unicard_sd=fresh_sd(extra=files()), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check(p + 'IMG', select(emu, 'IMG'))
        press(emu, 'CR')
        # MZQ
        check(p + 'test.mzq', select(emu, 'test.mzq'))
        alt(emu, 'V')
        text = screen(emu, SYM)[0]
        check(p + 'mzq: title', text[0].startswith('QD image /IMG/test.mzq'), repr(text[0]))
        check(p + 'mzq: head', text[1].rstrip() == '  # Type Name              Size    Load  Exec', repr(text[1]))
        check(p + 'mzq: GAME', text[2].rstrip() == '  1 OBJ  GAME              300     1200  1234', repr(text[2]))
        check(p + 'mzq: Sharp small letters', text[3].rstrip() == '  2 BTX  Kar BASIC         1000    0000  0000',
              repr(text[3]))
        check(p + 'mzq: summary', text[5].rstrip() == '2 files, 1300 bytes', repr(text[5]))
        check(p + 'mzq: bottom line', text[24].startswith(' Lines 1-5 of 5'), repr(text[24]))
        press(emu, 'CR')
        check(p + 'mzq: CR does not close', screen(emu, SYM)[0][0].startswith('QD image /IMG/test.mzq'))
        press(emu, 'TAB')
        text = screen(emu, SYM)[0]
        check(p + 'mzq: TAB the file as text (view)', '/IMG/test.mzq' in text[0] and 'TEXT' in text[0], repr(text[0]))
        press(emu, 'TAB')
        check(p + 'mzq: TAB hex', 'HEX' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'TAB')
        check(p + 'mzq: TAB the QD contents again', screen(emu, SYM)[0][0].startswith('QD image /IMG/test.mzq'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'ESC')
        text = screen(emu, SYM)[0]
        check(p + 'mzq: back in the browser', text[24].startswith('Path: /IMG'), repr(text[24]))
        check(p + 'broken.mzq', select(emu, 'broken.mzq'))
        alt(emu, 'V')
        text = screen(emu, SYM)[0]
        check(p + 'mzq broken: the files before', text[2].rstrip().endswith('2000  2000')
              and text[3].rstrip().endswith('3000  3000'), repr(text[2:4]))
        check(p + 'mzq broken: the end said', find(text, '(the image ends here'), repr(text[4]))
        press(emu, 'ESC')
        check(p + 'long.mzq', select(emu, 'long.mzq'))
        alt(emu, 'V')
        text = screen(emu, SYM)[0]
        check(p + 'mzq long: 23 rows of 33 lines', text[23].startswith(' 22 BTX  PROG21')
              and text[24].startswith(' Lines 1-23 of 33'), repr(text[23]) + repr(text[24]))
        press(emu, 'DOWN', shift=True)       # a page
        text = screen(emu, SYM)[0]
        check(p + 'mzq long: a page down = the end', text[24].startswith(' Lines 11-33 of 33')
              and text[23].rstrip() == '30 files, %d bytes' % sum(100 + i for i in range(30)), repr(text[24]))
        press(emu, 'UP')
        check(p + 'mzq long: UP one line', screen(emu, SYM)[0][24].startswith(' Lines 10-32 of 33'))
        press(emu, 'LEFT', shift=True)       # the start
        check(p + 'mzq long: SHIFT+LEFT start', screen(emu, SYM)[0][24].startswith(' Lines 1-23 of 33'))
        press(emu, 'ESC')
        check(p + 'not.mzq', select(emu, 'not.mzq'))
        alt(emu, 'V')
        text = screen(emu, SYM)[0]
        check(p + 'mzq: not an image', find(text, 'Not an MZQ image'), repr([l for l in text if 'MZQ' in l]))
        press(emu, 'CR')
        check(p + 'back after the message', screen(emu, SYM)[0][24].startswith('Path: /IMG'))
        # DSK: Sharp Disk BASIC
        check(p + 'basic.dsk', select(emu, 'basic.dsk'))
        press(emu, 'F3')
        text = screen(emu, SYM)[0]
        check(p + 'dsk: title', text[0].startswith('Disk image /IMG/basic.dsk'), repr(text[0]))
        check(p + 'basic: IPL', text[1].rstrip() == 'Sharp Disk BASIC (MZ-800), IPL TESTDISK', repr(text[1]))
        check(p + 'basic: DINFO', text[2].rstrip() == 'Volume 7, 100 of 1119 sectors used, 254 KB free', repr(text[2]))
        check(p + 'basic: head', text[4].startswith('  # Type Name              Size    Load  Exec  Sector'),
              repr(text[4]))
        check(p + 'basic: GAME', text[5].rstrip() == '  1 OBJ  GAME              1000    1200  1234  48', repr(text[5]))
        check(p + 'basic: protected, Sharp small letters', text[6].rstrip() ==
              '  2 BTX  Kar BASIC         309     0000  0000  52      protected', repr(text[6]))
        check(p + 'basic: the volume entry left out', text[7].strip() == '', repr(text[7]))
        press(emu, 'ESC')
        # DSK: CP/M
        check(p + 'cpm.dsk', select(emu, 'cpm.dsk'))
        press(emu, 'F3')
        text = screen(emu, SYM)[0]
        check(p + 'cpm: IPL', text[1].rstrip() == 'CP/M, IPL CP/M v4.1', repr(text[1]))
        check(p + 'cpm: the directory', text[2].rstrip() == 'Directory on track 4, 3 files, 59 KB', repr(text[2]))
        check(p + 'cpm: the files, extents joined', text[4].rstrip() ==
              'PIP.COM        8K         BIG.DAT        50K        5:HELP.TXT     1K RS', repr(text[4]))
        check(p + 'cpm: nothing from the data sector', text[5].strip() == '', repr(text[5]))
        press(emu, 'ESC')
        check(p + 'not.dsk', select(emu, 'not.dsk'))
        press(emu, 'F3')
        check(p + 'dsk: not an image', find(screen(emu, SYM)[0], 'Not a DSK image'))
        press(emu, 'CR')
        # MZR
        check(p + 'boot.mzr', select(emu, 'boot.mzr'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + 'mzr: title', text[0].startswith('RAM disk image /IMG/boot.mzr'), repr(text[0]))
        check(p + 'mzr: size', text[1].rstrip() == 'Size 65536 bytes (64 KB)', repr(text[1]))
        check(p + 'mzr: boot header', text[2].rstrip() == 'Boot header A5 00 00 12 00 12 32 02 0C (the Unicard boots '
              'from it)', repr(text[2]))
        check(p + 'mzr: map legend', text[4].rstrip() == 'Map: a character = 256 bytes, # data, . empty (only 00h or FFh)',
              repr(text[4]))
        check(p + 'mzr: row 0', text[5].rstrip() == '    0K #' + '.' * 63, repr(text[5]))
        check(p + 'mzr: row 32K', text[7].rstrip() == '   32K #' + '.' * 63, repr(text[7]))
        check(p + 'mzr: row 48K (00h with a 01h is data)', text[8].rstrip() == '   48K #' + '.' * 63, repr(text[8]))
        check(p + 'mzr: count', text[10].rstrip() == '3 of 256 blocks hold data', repr(text[10]))
        press(emu, 'ESC')
        check(p + 'plain.mzr', select(emu, 'plain.mzr'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + 'mzr: no boot header', text[2].startswith('No boot header'), repr(text[2]))
        check(p + 'mzr: plain count', text[10].rstrip() == '2 of 256 blocks hold data', repr(text[10]))
        press(emu, 'ESC')
        # 2 MB: the map of the first 1 MB in 1 KB blocks; ESC while it is read stops it there
        check(p + 'zbig.mzr', select(emu, 'zbig.mzr'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + 'mzr 2 MB: size', text[1].rstrip() == 'Size 2097152 bytes (2048 KB)', repr(text[1]))
        check(p + 'mzr 2 MB: 1 KB blocks', text[4].startswith('Map: a character = 1024 bytes'), repr(text[4]))
        check(p + 'mzr 2 MB: the data at 513 KB', text[13].rstrip() == '  512K .#' + '.' * 62, repr(text[13]))
        check(p + 'mzr 2 MB: the first 1 MB only', text[22].rstrip() == '1 of 1024 blocks hold data (the map shows '
              'the first 1 MB)', repr(text[22]))
        press(emu, 'ESC')
        alt(emu, 'V')
        for _ in range(50):
            emu.run(4)
            if find(screen(emu, SYM)[0], 'KB read'):
                break
        check(p + 'mzr 2 MB: the progress', find(screen(emu, SYM)[0], 'KB of 1024 KB read'))
        for _ in range(20):             # (the bar is drawn again at every step: read it whole)
            bar = screen(emu, SYM)[0][13][22:58]
            if ' % ' in bar and bar[0] in ' ░' and bar[-1] == '░':
                break
            emu.run(1)
        check(p + 'mzr 2 MB: the progress bar (API_PBAR, row 13, columns 22-57)', ' % ' in bar
              and bar[0] in ' ░' and bar[-1] == '░', repr(bar))
        emu.key('BREAK')
        text = shown(emu)
        check(p + 'mzr 2 MB: ESC stops the map', find(text, '(stopped by ESC)'), repr([l for l in text if 'blocks' in l]))
        press(emu, 'ESC')
        # MZR: CP/M directories (2026-11-15): Lamac's CP/M RAM disk, RomWBW hd1k (an IMG file: CR opens it too)
        check(p + 'lamac.mzr', select(emu, 'lamac.mzr'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + 'lamac: no map, the files', text[4].rstrip() == "Lamac's CP/M RAM disk (E:): 4 files, 57 KB"
              and not find(text, 'Map:'), repr(text[3:6]))
        check(p + 'lamac: the files, extents joined', text[5].rstrip() == cells(('ONE.COM', 1), ('TWENTY.DAT', 5),
                                                                                  ('BIG.BIN', 50)), repr(text[5]))
        check(p + 'lamac: user 3', text[6].rstrip() == cells(('3:USER3.TXT', 1)), repr(text[6]))
        press(emu, 'ESC')
        check(p + 'rambasic.mzr', select(emu, 'rambasic.mzr'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + 'basic: the RAM file', text[4].rstrip() == 'MZ-800 BASIC RAM file (RAM:): 896 of 49136 bytes used'
              and text[5].rstrip() == '  # Type Name              Size    Load  Exec', repr(text[3:6]))
        check(p + 'basic: the files', [l.rstrip() for l in text[6:9]] == [
            '  1 BTX  TEST              14      0000  0000', '  2 BTX  AUTO RUN          366     0000  0000',
            '  3 OBJ  GAME              300     1200  1234'], repr(text[6:9]))
        check(p + 'basic: the file not closed ends it, the sum', text[9].rstrip() == '3 files, 680 bytes'
              and not find(text, 'Map:'), repr(text[9:11]))
        press(emu, 'ESC')
        check(p + 'romwbw.img', select(emu, 'romwbw.img'))
        press(emu, 'CR')                # .IMG: the module of its extension (mzrview)
        text = shown(emu)
        check(p + 'hd1k: title', text[0].startswith('RAM disk image /IMG/romwbw.img'), repr(text[0]))
        check(p + 'hd1k: nothing at 0 (the boot area)', text[3].strip() == '' and not find(text, 'CP/M directory at 0'),
              repr(text[2:5]))
        check(p + 'hd1k: slice 0', text[4].rstrip() == 'RomWBW slice 0 (hd1k): 4 files, 77 KB', repr(text[4]))
        check(p + 'hd1k: slice 0 files', text[5].rstrip() == cells(('DATE.COM', 4), ('HELP.HLP', 62),
                                                                     ('2:ZEXALL.COM', 9))
              and text[6].rstrip() == cells(('13:HDIR.COM', 2)), repr(text[5:7]))
        if rev2:
            check(p + 'hd1k: slice 1 by SEEK', text[8].rstrip() == 'RomWBW slice 1 (hd1k): 2 files, 7 KB'
                  and text[9].rstrip() == cells(('ZPM3.COM', 5), ('README.TXT', 2)), repr(text[7:10]))
        else:
            check(p + 'hd1k: slice 1 not read without SEEK', text[8].rstrip() == 'RomWBW slice 1 not read: no SEEK '
                  '(the card has the old API).', repr(text[7:10]))
        press(emu, 'ESC')
        check(p + 'mixed.img', select(emu, 'mixed.img'))
        alt(emu, 'V')
        text = shown(emu)
        check(p + "mixed: Lamac's mark over hd1k: both", text[4].rstrip() == "Lamac's CP/M RAM disk (E:): 0 files, 0 KB"
              and text[5].rstrip() == 'No files.' and text[7].rstrip() == 'RomWBW slice 0 (hd1k): 4 files, 77 KB'
              and not find(text, 'slice 1'), repr(text[3:9]))
        press(emu, 'ESC')
        check(p + 'back in the browser', screen(emu, SYM)[0][24].startswith('Path: /IMG'))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
