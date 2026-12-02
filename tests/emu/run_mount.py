"""Mounting images (M4): CR on a DSK asks for the drive and mounts it into the emulated FDC, the panel of mounted
images (U) reads /unicard/*.cfg, a letter in the panel ejects; the information (I) and help (H) dialogs.
With the own emulator build again on a card with the UC API rev 2: the panel by MOUNTS 98h, a QD path over 31
characters is taken.

The emulator does not write the cfg files on MOUNT (the real card does, docs/vyvoj.md), so the panel is checked
with cfg files prepared on the card and the mounting through the emulator's FDC.

    python tests/emu/run_mount.py      (after build.cmd)
"""
import os

from common import skip_cloud, DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start

TBF_NOFX = 2
DSK = os.path.join(os.path.dirname(ROOT), 'Martin-MZ-FDC', 'Diskety', 'CPMv14 System.dsk')


def slot(emu, name):
    for s in emu.call('media_state')['slots']:
        if s['slot'] == name:
            return s
    return None


def row1(a, b, ram, qd):
    """Row 1 of the browser from column 19: the RAM disk, the QD, the images in floppies A and B."""
    return ''.join(label + (name or '-').ljust(9) for label, name in (('R:', ram), ('Q:', qd), ('A:', a),
                                                                         ('B:', b)))


def find(text, s):
    return any(s in line for line in text)


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    dsk = open(DSK, 'rb').read()
    extra = {'IMG/cpm14.dsk': dsk, 'IMG/ram.mzr': bytes(65536), 'IMG/qd.mzq': bytes(16), 'IMG/zz-longname.dsk': dsk,
             'unicard/ramdisc.cfg': b'/IMG/ram.mzr', 'unicard/sasi.cfg': b'/IMG/' + b'x' * 60 + b'.hdf'}
    if rev2:
        extra['IMG/' + 'q' * 26 + '.mzq'] = bytes(16)       # a QD path of 35 characters (the name fits 31)
    with Emu(unicard_sd=fresh_sd(extra=extra), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        text = screen(emu, SYM)[0]
        check(p + 'row 1: A and B empty, the RAM disk from ramdisc.cfg, QD empty',
              text[1][19:].rstrip() == row1('', '', 'ram', '').rstrip(), repr(text[1]))
        skip_cloud(emu, rev2)
        press(emu, 'CR')                # into IMG (first directory)
        press(emu, 'DOWN')              # cpm14.dsk (.., cpm14.dsk, qd.mzq, ram.mzr)
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('DSK: drive question', find(text, 'Mount cpm14.dsk') and find(text, '[A]  [B]  [C]  [D]'))
        row = [i for i, l in enumerate(text) if '[A]  [B]' in l]
        col = text[row[0]].index('[A]') if row else 0
        check('DSK: the drive letters black on yellow, A marked (colour)', bool(row)
              and screen(emu, SYM)[1][row[0]][col:col + 8] == 'rnrnnheh',     # (spaces read 'n')
              repr(screen(emu, SYM)[1][row[0]][col:col + 8]) if row else '')
        press(emu, 'RIGHT')                 # B marked, CR takes it (the arrows, a joystick)
        check('DSK: RIGHT marks B', bool(row) and screen(emu, SYM)[1][row[0]][col:col + 8] == 'hehnnrnr',
              repr(screen(emu, SYM)[1][row[0]][col:col + 8]) if row else '')
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        row_b = text[1][19:].rstrip()
        st = slot(emu, 'fdc0_fd1')
        check('DSK: mounted to the FDC drive B', st and st['inserted'] and st['path'].endswith('cpm14.dsk'),
              repr(st))
        check(p + 'panel shown after mounting', find(text, 'Mounted images'))
        check(p + 'row 1: not changed while the panel (a module) is open', row_b == row1('', '', 'ram', '').rstrip(),
              repr(row_b))
        check(p + 'panel: RAM disk from ramdisc.cfg', find(text, 'RAM disk      /IMG/ram.mzr'),
              repr([l for l in text if 'RAM' in l]))
        check(p + 'panel: long path shortened from the left', find(text, '~') and find(text, 'xxx.hdf'))
        check(p + 'panel: empty unit', find(text, '[C] Floppy C      -'))
        row = [i for i, l in enumerate(text) if '[C] Floppy C' in l]
        col = text[row[0]].index('[C]') if row else 0
        check(p + 'panel: the letter C reverse in its brackets', bool(row)
              and screen(emu, SYM)[1][row[0]][col:col + 3] == 'nrn', repr(row))
        check(p + 'panel: floppy B', find(text, 'Floppy B      /IMG/cpm14.dsk'), repr([l for l in text if 'Floppy B' in l]))
        press(emu, 'B')                 # eject B
        st = slot(emu, 'fdc0_fd1')
        check(p + 'eject B: FDC drive empty', st and not st['inserted'], repr(st))
        text, _ = screen(emu, SYM)
        check(p + 'panel still open, B empty', find(text, 'Mounted images') and find(text, 'Floppy B      -'))
        press(emu, 'BREAK')
        check('panel closed', not find(screen(emu, SYM)[0], 'Mounted images'))
        check(p + 'row 1: B ejected again, A empty', screen(emu, SYM)[0][1][19:].rstrip() == row1('', '', 'ram', '').rstrip(),
              repr(screen(emu, SYM)[0][1]))
        press(emu, 'CR')                # cpm14.dsk into A: row 1 has it (without the extension)
        press(emu, 'A')
        press(emu, 'BREAK')
        text = screen(emu, SYM)[0]
        check(p + 'row 1: cpm14.dsk in A', text[1][19:].rstrip() == row1('cpm14', '', 'ram', '').rstrip(), repr(text[1]))
        press(emu, 'CR')                # and into B: both
        press(emu, 'B')
        press(emu, 'BREAK')
        text = screen(emu, SYM)[0]
        check(p + 'row 1: cpm14.dsk in A and B', text[1][19:].rstrip() == row1('cpm14', 'cpm14', 'ram', '').rstrip(),
              repr(text[1]))
        # Quick disk: a question Y/N (the emulator ignores units 4-7)
        press(emu, 'DOWN')              # qd.mzq
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check(p + 'MZQ: question', find(text, 'Mount qd.mzq as Quick disk?'), repr([l for l in text if 'Mount' in l]))
        press(emu, 'N')
        check(p + 'MZQ: N = nothing', not find(screen(emu, SYM)[0], 'Mounted images'))
        if rev2:
            press(emu, 'DOWN')          # qqq...mzq: /IMG/qqq...mzq has 35 characters
            press(emu, 'CR')
            text, _ = screen(emu, SYM)
            check(p + 'MZQ: a path over 31 characters asked, not refused',
                  find(text, 'Mount ' + 'q' * 26 + '.mzq as Quick disk?'), repr([l for l in text if 'Mount' in l or 'long' in l]))
            press(emu, 'N')
            press(emu, 'UP')
        # the RAM disk: Y, R (read-only: CHMOD, the card ignores the writes) or N
        for _ in range(2 if rev2 else 1):
            press(emu, 'DOWN')          # ram.mzr (after the long QD name with rev 2)
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check(p + 'MZR: the question with read-only', find(text, 'Mount ram.mzr as RAM disk?')
              and find(text, '[Y]es   [R]ead-only   [N]o'), repr([l for l in text if 'Mount' in l or '[' in l]))
        press(emu, 'N')
        check(p + 'MZR: N = nothing', not find(screen(emu, SYM)[0], 'Mounted images'))
        press(emu, 'CR')
        press(emu, 'R')
        check(p + 'MZR: R mounts it (the panel)', find(screen(emu, SYM)[0], 'Mounted images'))
        press(emu, 'BREAK')
        for _ in range(2 if rev2 else 1):
            press(emu, 'UP')
        # U from the browser
        alt(emu, 'U')
        check('U: panel', find(screen(emu, SYM)[0], 'Mounted images'))
        press(emu, 'BREAK')
        # I: information
        alt(emu, 'I')
        text, _ = screen(emu, SYM)
        check('I: version', find(text, 'Unicard Manager 3.0'))
        # rev 2 = the emulator's uc3 v0.37 (as the mk3b fw 0.37), otherwise its uc3 v0.26
        check(p + 'I: card', find(text, 'Card:     Unicard fw 0.37 (UC API rev 2)' if rev2 else
                                   'Card:     Unicard fw 0.26 (legacy API)'), repr([l for l in text if 'Card' in l]))
        if rev2:
            check(p + 'I: features', find(text, 'Features: CONFIG MOUNTS COPY SEEK LFN EJECT RESTART'),
                  repr([l for l in text if 'Features' in l]))
            check(p + 'I: network', find(text, 'Network:  IP 192.168.1.10, link 1, NTP OFF'),
                  repr([l for l in text if 'Network' in l]))
        else:
            check(p + 'I: no rev 2 lines', not find(text, 'Features:') and not find(text, 'Network:'))
        check('I: firmware text (REV)', find(text, 'Firmware: MZ800 v0.37' if rev2 else 'Firmware: mz800emu v0.26'),
              repr([l for l in text if 'Firmware' in l]))
        check('I: SD card size', find(text, 'SD card:') and find(text, 'MB free'), repr([l for l in text if 'SD' in l]))
        check('I: display', find(text, '4 colours'))
        press(emu, 'BREAK')
        alt(emu, 'H')
        check('H: help', find(screen(emu, SYM)[0], 'parent directory'))
        press(emu, 'BREAK')
        for _ in range(4 if rev2 else 3):
            press(emu, 'DOWN')          # zz-longname.dsk (the last) into A: its name cut to 8 characters in row 1
        press(emu, 'CR')
        press(emu, 'A')
        press(emu, 'BREAK')
        text = screen(emu, SYM)[0]
        check(p + 'row 1: a long name cut to 8 characters', text[1][19:].rstrip() == row1('zz-longn', 'cpm14', 'ram', '')
              .rstrip() and len(text[1].rstrip()) <= 65, repr(text[1]))
        check(p + 'back in the browser', screen(emu, SYM)[0][24].startswith('Path: /IMG '))


if __name__ == '__main__':
    main()
