"""Module edit (M7): typing, cursor keys, new lines, delete, save with the line ends of the file (CR LF / LF), the
question on ESC with changes, a long line scrolled horizontally, line steps past the edge by the HW scroll; TABs,
control characters, a line past column 79, the cursor as one inverted cell.

    python tests/emu/run_edit.py      (after build.cmd)
"""
import os

from common import Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start, type_text

TBF_NOFX = 2


def find(text, s):
    return any(s in line for line in text)


def ctrl(emu, key):
    emu.call('input_press_key', {'key': 'CTRL'})
    emu.key(key)
    emu.call('input_release_key', {'key': 'CTRL'})
    idle(emu)


def main():
    extra = {'DOCS/a.txt': b'Hello\r\nWorld\r\n', 'DOCS/b.txt': b'one\ntwo\n', 'DOCS/c.txt': b'x' * 120 + b'\r\n',
             'DOCS/d.txt': b''.join(b'Row %02d\r\n' % i for i in range(60)),
             'DOCS/e.txt': b'a\tb\x01c\r\n\tx\r\n' + b'y' * 100 + b'\r\nlast\r\n',
             'DOCS/f.cfg': b'/unicard/umgr800.mzf\r'}
    sd = fresh_sd(extra=extra)
    with Emu(unicard_sd=sd) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'CR')                # DOCS
        press(emu, 'DOWN')              # a.txt
        alt(emu, 'E')
        text, attrs = screen(emu, SYM)
        check('a: header', 'EDIT /DOCS/a.txt' in text[0] and '12 bytes' in text[0], repr(text[0]))
        check('a: text', text[1].rstrip() == 'Hello' and text[2].rstrip() == 'World', repr(text[1:3]))
        check('a: cursor at the start', attrs[1][0] == 'r')
        check('a: the rows past the text empty', all(not l.strip() for l in text[3:24]), repr(text[3:6]))
        type_text(emu, 'x')
        press(emu, 'DOWN')
        press(emu, 'RIGHT', shift=True)  # line end
        type_text(emu, '!')
        press(emu, 'CR')
        type_text(emu, 'ok')
        text, _ = screen(emu, SYM)
        check('a: edited', [l.rstrip() for l in text[1:4]] == ['xHello', 'World!', 'ok'], repr(text[1:4]))
        check('a: modified', '*modified*' in text[0])
        ctrl(emu, 'S')
        check('a: saved (not modified)', '*modified*' not in screen(emu, SYM)[0][0])
        data = open(os.path.join(sd, 'DOCS', 'a.txt'), 'rb').read()
        check('a: CR LF kept', data == b'xHello\r\nWorld!\r\nok\r\n', repr(data))
        type_text(emu, '?Q')            # SHIFT+Q in the editor: a capital, no command
        check('a: modified again', '*modified*' in screen(emu, SYM)[0][0])
        alt(emu, 'S')
        check('a: ALPHA+S saved too', '*modified*' not in screen(emu, SYM)[0][0]
              and open(os.path.join(sd, 'DOCS', 'a.txt'), 'rb').read() == b'xHello\r\nWorld!\r\nok?Q\r\n')
        press(emu, 'BREAK')             # quit without a question
        check('back in the browser', screen(emu, SYM)[0][24].startswith('Path: /DOCS'))
        # b.txt: LF, delete keys, the question on ESC
        press(emu, 'DOWN')              # b.txt
        alt(emu, 'E')
        press(emu, 'INSERT', shift=True)  # delete 'o'
        press(emu, 'RIGHT')
        press(emu, 'RIGHT')
        press(emu, 'DEL')               # backspace: 'e' -> "n" + ... = "n\ntwo"
        text, _ = screen(emu, SYM)
        check('b: deletes', text[1].rstrip() == 'n', repr(text[1]))
        press(emu, 'BREAK')
        check('b: question', find(screen(emu, SYM)[0], 'The text has changed. Save it?'))
        press(emu, 'BREAK')             # back to the editor
        check('b: ESC = back', screen(emu, SYM)[0][1].rstrip() == 'n')
        press(emu, 'BREAK')
        press(emu, 'N')                 # discard
        check('b: discarded', open(os.path.join(sd, 'DOCS', 'b.txt'), 'rb').read() == b'one\ntwo\n')
        alt(emu, 'E')
        type_text(emu, 'z')
        press(emu, 'BREAK')
        press(emu, 'Y')                 # save on quit
        check('b: LF kept', open(os.path.join(sd, 'DOCS', 'b.txt'), 'rb').read() == b'zone\ntwo\n')
        # c.txt: 120 characters, the cursor at the end scrolls
        press(emu, 'DOWN')
        alt(emu, 'E')
        press(emu, 'RIGHT', shift=True)
        text, attrs = screen(emu, SYM)
        check('c: scrolled to the end', text[1].startswith('x' * 40) and text[1][40] == ' ' and attrs[1][40] == 'r',
              repr(text[1][:50]) + ' ' + attrs[1][36:44])
        press(emu, 'LEFT', shift=True)
        text, attrs = screen(emu, SYM)
        check('c: back to column 0', text[1] == 'x' * 80 and attrs[1][0] == 'r')
        press(emu, 'BREAK')
        # d.txt: 60 rows, the cursor down past the last row and back up past the first: HW scroll
        press(emu, 'DOWN')
        alt(emu, 'E')
        for _ in range(25):
            press(emu, 'DOWN')
        text, attrs = screen(emu, SYM)
        check('d: 3 rows scrolled', text[1].rstrip() == 'Row 03' and text[23].rstrip() == 'Row 25', repr((text[1], text[23])))
        check('d: cursor on the last row', attrs[23][0] == 'r' and attrs[22][0] == 'n', attrs[22][:2] + attrs[23][:2])
        check('d: HW scroll 3 rows', emu.word(SYM['scr_sof']) == 3 * 40, str(emu.word(SYM['scr_sof'])))
        check('d: header and clock', 'EDIT /DOCS/d.txt' in text[0] and text[0][74] == ':', repr(text[0][60:]))
        for _ in range(23):
            press(emu, 'UP')
        text, attrs = screen(emu, SYM)
        check('d: back up 1 row past the top', text[1].rstrip() == 'Row 02' and text[23].rstrip() == 'Row 24',
              repr((text[1], text[23])))
        check('d: cursor on the first row', attrs[1][0] == 'r' and attrs[2][0] == 'n', attrs[1][:2] + attrs[2][:2])
        check('d: HW scroll 2 rows', emu.word(SYM['scr_sof']) == 2 * 40, str(emu.word(SYM['scr_sof'])))
        press(emu, 'BREAK')
        check('d: browser without scroll', emu.word(SYM['scr_sofmax']) == 0)
        # e.txt: TAB to the next multiple of 8, a control character as '.', a line past column 79 cut
        press(emu, 'DOWN')
        alt(emu, 'E')
        text, attrs = screen(emu, SYM)
        check('e: TAB and a control character', text[1].rstrip() == 'a       b.c' and text[2].rstrip() == '        x',
              repr(text[1:3]))
        check('e: a long line cut at 80, the next line after it', text[3] == 'y' * 80 and text[4].rstrip() == 'last',
              repr(text[3:5]))
        press(emu, 'RIGHT', shift=True)  # line end: the cursor after 'c'
        text, attrs = screen(emu, SYM)
        bars = [(r, c) for r in range(1, 24) for c in range(80) if attrs[r][c] == 'r']
        check('e: one cursor cell, after the line', bars == [(1, 11)], repr(bars))
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        text, attrs = screen(emu, SYM)
        bars = [(r, c) for r in range(1, 24) for c in range(80) if attrs[r][c] == 'r']
        check('e: one cursor cell after two steps down', len(bars) == 1 and bars[0][0] == 3, repr(bars))
        press(emu, 'BREAK')
        # f.cfg: a short file ending with a lone CR (like mzfloader.cfg), the rows past it empty
        press(emu, 'DOWN')
        alt(emu, 'E')
        text, _ = screen(emu, SYM)
        check('f: header', 'EDIT /DOCS/f.cfg' in text[0] and '21 bytes' in text[0], repr(text[0]))
        check('f: the lone CR a line end', text[1].rstrip() == '/unicard/umgr800.mzf', repr(text[1]))
        check('f: the rows past the text empty', all(not l.strip() for l in text[2:24]), repr(text[2:5]))
        type_text(emu, 'x')
        press(emu, 'CR')
        alt(emu, 'S')
        data = open(os.path.join(sd, 'DOCS', 'f.cfg'), 'rb').read()
        check('f: saved with CR', data == b'x\r/unicard/umgr800.mzf\r', repr(data))
        press(emu, 'BREAK')
        check('core running', emu.byte(SYM['core_state']) == 1)
    finish()


if __name__ == '__main__':
    main()
