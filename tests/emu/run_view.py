"""Module view (M7): text (CR, LF, TAB, wrapping), hex, a big file read through the 24 KB window (pages forwards
and backwards across reloads, start, end). Line steps must not reload the window (docs/rozhodnuti.md, WAIT) and
use the HW scroll (rows 1-23) with one new row drawn.
Runs on fw 0.26 (the window skips up to its offset) and, with the own emulator build, on the UC API rev 2 (SEEK).

    python tests/emu/run_view.py      (after build.cmd)
"""
import os
import re

from common import skip_cloud, DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start, load_sym

TBF_NOFX = 2
VSYM = load_sym(os.path.join(ROOT, 'build', 'mod', 'view.sym'))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    small = b'Line 1\r\nA\tB\tC\r\n' + b'x' * 100 + b'\r\nend\r\n'
    big = b''.join(b'Line %05d\n' % i for i in range(6000))      # 66 000 bytes
    extra = {'DOCS/small.txt': small, 'DOCS/big.txt': big, 'DOCS/data.bin': bytes(range(256))}
    with Emu(unicard_sd=fresh_sd(extra=extra), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'CR')                # DOCS
        press(emu, 'DOWN')              # big.txt (.., big.txt, data.bin, small.txt)
        press(emu, 'DOWN')
        press(emu, 'DOWN')              # small.txt
        press(emu, 'CR')                # CR on TXT: the viewer
        text, _ = screen(emu, SYM)
        check('small: header', '/DOCS/small.txt' in text[0] and 'TEXT' in text[0], repr(text[0]))
        check('small: line 1', text[1].rstrip() == 'Line 1', repr(text[1]))
        check('small: tabs', text[2].rstrip() == 'A       B       C', repr(text[2]))
        check('small: long line wrapped', text[3] == 'x' * 80 and text[4].rstrip() == 'x' * 20, repr(text[4]))
        check('small: last line', text[5].rstrip() == 'end' and text[6].strip() == '')
        press(emu, 'TAB')
        text, _ = screen(emu, SYM)
        check('hex', text[1].startswith('000000: 4C 69 6E 65 20 31 0D 0A 41 09 42 09 43 0D 0A 78  Line 1..A.B.C..x'),
              repr(text[1]))
        check('hex header', 'HEX' in text[0])
        press(emu, 'S')
        check('S alone: not Sharp ASCII', 'SHARP' not in screen(emu, SYM)[0][0])
        alt(emu, 'A')
        check('ALPHA+A: Sharp ASCII', 'SHARP' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        alt(emu, 'A')
        check('ALPHA+A again: Japanese', 'SHARP JP' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        alt(emu, 'A')
        check('ALPHA+A third: ASCII', 'SHARP' not in screen(emu, SYM)[0][0])
        press(emu, 'BREAK')
        text, _ = screen(emu, SYM)
        check('back in the browser', text[24].startswith('Path: /DOCS'))
        check('cursor kept on small.txt', text[23][1:10] == 'small.txt', repr(text[23]))
        # big file
        press(emu, 'UP')
        press(emu, 'UP')                # big.txt
        alt(emu, 'V')                 # V: the viewer by its key
        text, _ = screen(emu, SYM)
        check(p + 'big: first line', text[1].rstrip() == 'Line 00000', repr(text[1]))
        check(p + 'SEEK only with rev 2', emu.byte(VSYM['seekok']) == (2 if rev2 else 0))
        check(p + 'one window load', emu.byte(VSYM['nload']) == 1, str(emu.byte(VSYM['nload'])))
        for _ in range(5):
            press(emu, 'DOWN')
        text, _ = screen(emu, SYM)
        check(p + 'big: 5 lines down', text[1].rstrip() == 'Line 00005', repr(text[1]))
        check(p + '5 lines down: no reload', emu.byte(VSYM['nload']) == 1, str(emu.byte(VSYM['nload'])))
        check(p + '5 lines down: last row', text[23].rstrip() == 'Line 00027', repr(text[23]))
        check(p + '5 lines down: HW scroll 5 rows', emu.word(SYM['scr_sof']) == 5 * 40, str(emu.word(SYM['scr_sof'])))
        hws = emu.call('get_periph_gdg').get('hwscroll')
        if hws is not None:             # the own emulator build: the GDG registers themselves
            check(p + 'GDG scroll rows 1-23, SOF 200', hws['enabled'] and (hws['ssa'], hws['sea'], hws['sw'],
                  hws['sof']) == (5, 120, 115, 200), repr(hws))
        check(p + 'header kept', '/DOCS/big.txt' in text[0] and text[24].startswith(' ESC back'), repr(text[24]))
        check(p + 'clock in the header after the steps', re.fullmatch(r'\d\d:\d\d:\d\d', text[0][72:80]) is not None,
              repr(text[0][60:]))
        for _ in range(5):
            press(emu, 'UP')
        text, _ = screen(emu, SYM)
        check(p + '5 lines up', text[1].rstrip() == 'Line 00000' and text[23].rstrip() == 'Line 00022',
              repr((text[1], text[23])))
        check(p + '5 lines up: HW scroll back', emu.word(SYM['scr_sof']) == 0, str(emu.word(SYM['scr_sof'])))
        for _ in range(3):
            press(emu, 'DOWN', shift=True)
        text, _ = screen(emu, SYM)
        check('big: 3 pages down', text[1].rstrip() == 'Line 00069', repr(text[1]))
        press(emu, 'RIGHT', shift=True)  # end
        text, _ = screen(emu, SYM)
        check('big: end, last line at the bottom', text[23].rstrip() == 'Line 05999', repr(text[23]))
        check('big: end, first row', text[1].rstrip() == 'Line 05977', repr(text[1]))
        for _ in range(40):             # 40 pages back (10 KB): across window reloads
            press(emu, 'UP', shift=True)
        text, _ = screen(emu, SYM)
        check('big: 40 pages back', text[1].rstrip() == 'Line %05d' % (5977 - 920), repr(text[1]))
        press(emu, 'UP')
        check('big: one line up', screen(emu, SYM)[0][1].rstrip() == 'Line %05d' % (5976 - 920))
        press(emu, 'LEFT', shift=True)  # start
        check('big: start', screen(emu, SYM)[0][1].rstrip() == 'Line 00000')
        press(emu, 'TAB')               # hex, end
        press(emu, 'RIGHT', shift=True)
        text, _ = screen(emu, SYM)
        last = [l for l in text[1:24] if l.strip()][-1]
        check('big hex: end', last.startswith('0101C0:'), repr(last))
        press(emu, 'UP')                # hex one row up: HW scroll
        text, _ = screen(emu, SYM)
        check(p + 'big hex: one row up', text[1].startswith('010050:') and text[23].startswith('0101B0:'),
              repr((text[1][:8], text[23][:8])))
        press(emu, 'BREAK')
        check(p + 'browser: no scroll', emu.word(SYM['scr_sofmax']) == 0 and emu.word(SYM['scr_sof']) == 0)
        hws = emu.call('get_periph_gdg').get('hwscroll')
        if hws is not None:
            check(p + 'browser: GDG scroll off', not hws['enabled'] and (hws['ssa'], hws['sea']) == (0, 125),
                  repr(hws))
        # binary file in hex
        press(emu, 'DOWN')              # data.bin
        alt(emu, 'V')
        press(emu, 'TAB')
        text, _ = screen(emu, SYM)
        check('bin: hex line 1', text[2].startswith('000010: 10 11 12'), repr(text[2]))
        press(emu, 'BREAK')
        check(p + 'core running', emu.byte(SYM['core_state']) == 1)


if __name__ == '__main__':
    main()
