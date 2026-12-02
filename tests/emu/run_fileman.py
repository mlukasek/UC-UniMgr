"""Module fileman (ALPHA+F): the two-panel file manager. The left panel in the browser's directory on its cursor,
the right one from fm.cfg (else the root); a closed window: only its rows drawn again; TAB, CR into a directory,
DEL back; F3 view and F4 edit, then back as before; F5 copy (one: the path to edit; the
marked ones: a question; directories with all inside; overwrite question; the progress, ESC cancels), F6 move,
F7 new directory, F8 delete (directories with all inside); INST and + (a mask) mark; letters find; ESC: the
browser in the active panel's directory, fm.cfg keeps the other one; CR on a file: the browser does CR on it.

Runs on fw 0.26 (copying refused with a message) and, with the own emulator build, on the UC API rev 2 (COPY).

    python tests/emu/run_fileman.py      (after build.cmd)
"""
import os

from common import skip_cloud, DEV_EMU, Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, start, type_text

TBF_NOFX = 2
BIG = bytes((i * 7 + (i >> 8)) & 0xFF for i in range(1 << 20))


def find(text, s):
    return any(s in line for line in text)


def info(emu):
    """The name on row 23 (the cursor's entry of the active panel)."""
    return screen(emu, SYM)[0][23][1:].rstrip()


def path(emu, side):
    row = screen(emu, SYM)[0][1][side * 40 + 2:side * 40 + 39]
    return row.strip(' ═')


def names(emu, side):
    text = screen(emu, SYM)[0]
    return [text[r][side * 40 + 2:side * 40 + 28].rstrip() for r in range(2, 22)
            if text[r][side * 40 + 2:side * 40 + 28].strip()]


def goto(emu, name):
    """The cursor of the active panel on the entry name."""
    press(emu, 'LEFT', shift=True)
    for _ in range(30):
        if info(emu) == name:
            return True
        press(emu, 'DOWN')
    return False


def shift_f(emu, n):
    """F6-F10 = SHIFT+F1-F5."""
    press(emu, 'F%d' % (n - 5), shift=True)


def backspace(emu, n):
    for _ in range(n):
        press(emu, 'DEL')


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    files = {'DOCS/a.txt': b'Hello\r\n', 'DOCS/b.txt': b'bye\r\n', 'DOCS/c.txt': b'see\r\n', 'DOCS/d.dat': b'd',
             'DOCS/sub/x.txt': b'x', 'DOCS/sub/deep/y.txt': b'y', 'DOCS/big.bin': BIG, 'DOCS/huge.bin': BIG * 8,
             'OUT/keep.txt': b'k'}
    sd = fresh_sd('sd-fileman', extra=files)
    docs, out = os.path.join(sd, 'DOCS'), os.path.join(sd, 'OUT')
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'CR')                # DOCS (.., sub, a.txt, b.txt, big.bin, c.txt, d.dat, huge.bin)
        for _ in range(3):
            press(emu, 'DOWN')          # b.txt
        alt(emu, 'F')
        text = screen(emu, SYM)[0]
        check(p + 'the header and the keys', text[0].startswith(' File manager') and text[24].startswith(' F3 View  F4 Edit  F5 Copy'))
        check(p + 'left: the browser\'s directory and cursor', path(emu, 0) == '/DOCS' and info(emu) == 'b.txt',
              repr((path(emu, 0), info(emu))))
        check(p + 'right: the root (no fm.cfg)', path(emu, 1) == '/' and 'OUT' in names(emu, 1), repr(names(emu, 1)))
        check(p + 'the left panel\'s names', names(emu, 0)[:3] == ['..', 'sub', 'a.txt'], repr(names(emu, 0)))
        check(p + 'the counts', find(text, ' 1 dirs, 6 files '), repr(text[22]))
        def noclock(sc):
            return [l[:72] if r == 0 else l for r, l in enumerate(sc[0])], sc[1][1:]
        before = noclock(screen(emu, SYM))
        press(emu, 'F1')
        check(p + 'F1: the help', find(screen(emu, SYM)[0], 'F5  (SHIFT+C)'))
        press(emu, 'BREAK')
        check(p + 'the help closed: the screen as before', noclock(screen(emu, SYM)) == before)
        attrs = screen(emu, SYM)[1]
        check(p + 'the active path reversed', attrs[1][3] == 'r' and attrs[1][43] != 'r', attrs[1])
        press(emu, 'TAB')
        attrs = screen(emu, SYM)[1]
        check(p + 'TAB: the right panel active', attrs[1][43] == 'r' and attrs[1][3] != 'r', attrs[1])
        check(p + 'OUT in the right panel', goto(emu, 'OUT'))
        press(emu, 'CR')
        check(p + 'CR: into OUT', path(emu, 1) == '/OUT' and names(emu, 1) == ['..', 'keep.txt'], repr(names(emu, 1)))
        press(emu, 'DEL')
        check(p + 'DEL: nothing (the author 2026-11-15)', path(emu, 1) == '/OUT', path(emu, 1))
        press(emu, 'BREAK')
        check(p + 'BREAK: back, the cursor on OUT', path(emu, 1) == '/' and info(emu) == 'OUT', info(emu))
        press(emu, 'CR')
        press(emu, 'TAB')
        # letters find
        type_text(emu, 'h')
        check(p + 'H: the start shown', info(emu) == 'Find: H', info(emu))
        emu.run(60)
        idle(emu)
        check(p + 'H: huge.bin (the time over: the name shown)', info(emu) == 'huge.bin', info(emu))
        # F5: one file, the path to edit
        check(p + 'a.txt', goto(emu, 'a.txt'))
        press(emu, 'F5')
        text = screen(emu, SYM)[0]
        if not rev2:
            check('copy refused on fw 0.26', find(text, 'Copying needs a card with the UC API rev 2'))
            press(emu, 'CR')
        else:
            check(p + 'copy: the path to edit', find(text, 'Copy to') and find(text, '/OUT/a.txt'))
            press(emu, 'CR')
            check(p + 'copy: the file', open(os.path.join(out, 'a.txt'), 'rb').read() == b'Hello\r\n')
            check(p + 'copy: the right panel shows it', 'a.txt' in names(emu, 1), repr(names(emu, 1)))
            # again: overwrite? N
            press(emu, 'F5')
            press(emu, 'CR')
            check(p + 'copy: overwrite question', find(screen(emu, SYM)[0], 'a.txt exists. Overwrite it?'))
            press(emu, 'N')
            # marked: b.txt and the directory sub, with all inside
            check(p + 'b.txt', goto(emu, 'b.txt'))
            press(emu, 'INSERT')
            check(p + 'INST: marked, the cursor down', info(emu) == 'big.bin'
                  and screen(emu, SYM)[0][5][1] == '*', repr(screen(emu, SYM)[0][5][:30]))
            check(p + 'sub', goto(emu, 'sub'))
            press(emu, 'INSERT')
            check(p + '2 marked, the bytes', find(screen(emu, SYM)[0], ' 2 marked, 5 bytes '),
                  repr(screen(emu, SYM)[0][22]))
            press(emu, 'F5')
            text = screen(emu, SYM)[0]
            check(p + 'copy marked: the question', find(text, 'Copy 2 entries to') and find(text, '/OUT?'),
                  repr([l for l in text if 'Copy' in l or 'OUT' in l]))
            press(emu, 'Y')
            check(p + 'copy marked: b.txt and sub with all inside',
                  os.path.exists(os.path.join(out, 'b.txt')) and os.path.exists(os.path.join(out, 'sub', 'x.txt'))
                  and open(os.path.join(out, 'sub', 'deep', 'y.txt'), 'rb').read() == b'y')
            check(p + 'copy marked: the marks gone', not find(screen(emu, SYM)[0], 'marked'))
            # a big file: the progress window
            check(p + 'big.bin', goto(emu, 'big.bin'))
            emu.key('F5')
            idle(emu)
            emu.key('CR')
            seen = False
            for _ in range(40):
                emu.run(2)
                text = screen(emu, SYM)[0]
                if find(text, 'Copying big.bin'):
                    seen = True
                if os.path.exists(os.path.join(out, 'big.bin')) and not find(text, 'Copying'):
                    break
            idle(emu)
            check(p + 'big: the progress window shown', seen)
            check(p + 'big: the copy', open(os.path.join(out, 'big.bin'), 'rb').read() == BIG)
            # ESC while a huge file copies: cancelled, no copy left
            check(p + 'huge.bin', goto(emu, 'huge.bin'))
            emu.key('F5')
            idle(emu)
            emu.key('CR')
            for _ in range(30):         # (the screen drawn again after the path's window first)
                emu.run(2)
                if find(screen(emu, SYM)[0], 'Copying huge.bin'):
                    break
            check(p + 'huge: copying', find(screen(emu, SYM)[0], 'Copying huge.bin'))
            for _ in range(20):         # (the bar is drawn again at every percent: read it whole)
                bar = screen(emu, SYM)[0][12][6:74]
                if ' % ' in bar and bar[-1] == '░' and '?' not in bar[30:]:
                    break
                emu.run(1)
            check(p + 'huge: the progress bar (API_PBAR, row 12, columns 6-73)', ' % ' in bar and bar[-1] == '░',
                  repr(bar))
            emu.key('BREAK')
            idle(emu)
            check(p + 'huge: cancelled', find(screen(emu, SYM)[0], 'Copying cancelled.'))
            press(emu, 'CR')
            check(p + 'huge: no copy left', not os.path.exists(os.path.join(out, 'huge.bin')))
        # F6: move c.txt to OUT as e.txt
        check(p + 'c.txt', goto(emu, 'c.txt'))
        shift_f(emu, 6)
        text = screen(emu, SYM)[0]
        check(p + 'move: the path to edit', find(text, 'Move or rename') and find(text, '/OUT/c.txt'))
        backspace(emu, 5)
        type_text(emu, 'e.txt')
        press(emu, 'CR')
        check(p + 'move: done', os.path.exists(os.path.join(out, 'e.txt')) and not os.path.exists(os.path.join(docs, 'c.txt')))
        check(p + 'move: both panels read again', 'e.txt' in names(emu, 1) and 'c.txt' not in names(emu, 0))
        # F7: a new directory, the cursor on it
        shift_f(emu, 7)
        type_text(emu, 'NewDir')        # SHIFT in an input line: capitals, no commands
        press(emu, 'CR')
        check(p + 'mkdir: made, the capitals typed', 'NewDir' in os.listdir(docs), repr(os.listdir(docs)))
        check(p + 'mkdir: the cursor on it', info(emu) == 'NewDir', info(emu))
        # F7 with a longer name: the input takes 31 characters (the card's long names)
        shift_f(emu, 7)
        type_text(emu, 'abcdefghij' * 4)
        press(emu, 'CR')
        made = [n for n in os.listdir(docs) if n.startswith('abcdefghij')]
        check(p + 'mkdir: a long name cut to 31 characters', made == [('abcdefghij' * 4)[:31]], repr(made))
        # + a mask: *.txt marked, F8 deletes them
        type_text(emu, '+')
        check(p + '+: the mask', find(screen(emu, SYM)[0], 'Files of the mask'))
        type_text(emu, '.txt')
        press(emu, 'CR')
        check(p + '+ *.txt: a.txt, b.txt marked', find(screen(emu, SYM)[0], ' 2 marked, 12 bytes '),
              repr(screen(emu, SYM)[0][22]))
        shift_f(emu, 8)
        check(p + 'delete marked: the question', find(screen(emu, SYM)[0], 'Delete 2 entries?'))
        press(emu, 'Y')
        check(p + 'delete marked: gone', not os.path.exists(os.path.join(docs, 'a.txt'))
              and not os.path.exists(os.path.join(docs, 'b.txt')) and os.path.exists(os.path.join(docs, 'd.dat')))
        # F8 on a directory: with all inside
        check(p + 'sub for delete', goto(emu, 'sub'))
        shift_f(emu, 8)
        check(p + 'delete: the question', find(screen(emu, SYM)[0], 'Delete sub?'))
        press(emu, 'Y')
        check(p + 'delete: sub with all inside gone', not os.path.exists(os.path.join(docs, 'sub')))
        # F10 in the right panel: the browser in /OUT, fm.cfg keeps /DOCS
        press(emu, 'TAB')
        check(p + 'keep.txt', goto(emu, 'keep.txt'))
        shift_f(emu, 10)
        text = screen(emu, SYM)[0]
        check(p + 'F10: the browser in /OUT on keep.txt', text[24].startswith('Path: /OUT')
              and text[23][1:9] == 'keep.txt', repr((text[24], text[23])))
        cfg = os.path.join(sd, 'unicard', 'umgr', 'fm.cfg')
        check(p + 'fm.cfg: the other panel, the right one active', os.path.exists(cfg)
              and open(cfg, 'rb').read().startswith(b'/DOCS\rR'),
              repr(open(cfg, 'rb').read() if os.path.exists(cfg) else None))
        alt(emu, 'F')
        attrs = screen(emu, SYM)[1]
        check(p + 'again: left /DOCS, right /OUT active', path(emu, 0) == '/DOCS' and path(emu, 1) == '/OUT'
              and attrs[1][43] == 'r', repr((path(emu, 0), path(emu, 1))))
        check(p + 'keep.txt again', info(emu) == 'keep.txt', info(emu))
        # F3: the viewer, ESC back to the file manager as before; F4 the editor
        press(emu, 'F3')
        text = screen(emu, SYM)[0]
        check(p + 'F3: the viewer', '/OUT/keep.txt' in text[0] and 'TEXT' in text[0], repr(text[0]))
        press(emu, 'BREAK')
        attrs = screen(emu, SYM)[1]
        check(p + 'F3, ESC: the file manager as before', screen(emu, SYM)[0][0].startswith(' File manager')
              and path(emu, 0) == '/DOCS' and path(emu, 1) == '/OUT' and attrs[1][43] == 'r'
              and info(emu) == 'keep.txt', repr((path(emu, 0), path(emu, 1), info(emu))))
        press(emu, 'F4')
        check(p + 'F4: the editor', '/OUT/keep.txt' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'BREAK')
        check(p + 'F4, ESC: the file manager again', screen(emu, SYM)[0][0].startswith(' File manager')
              and info(emu) == 'keep.txt')
        # CR on a file: the browser does CR on it (a text: the viewer)
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check(p + 'CR on a file: the viewer', '/OUT/keep.txt' in text[0] and 'TEXT' in text[0], repr(text[0]))
        press(emu, 'BREAK')
        check(p + 'back in the browser', screen(emu, SYM)[0][24].startswith('Path: /OUT'))
        # BREAK in the file manager: up in the active panel (/OUT), in the root back to the browser
        alt(emu, 'F')
        check(p + 'again: the right panel /OUT active', path(emu, 1) == '/OUT', path(emu, 1))
        press(emu, 'BREAK')
        check(p + 'BREAK: the right panel in the root, the file manager stays', path(emu, 1) == '/'
              and screen(emu, SYM)[0][0].startswith(' File manager'), path(emu, 1))
        press(emu, 'BREAK')
        check(p + 'BREAK in the root: back to the browser in /', screen(emu, SYM)[0][24].startswith('Path: / '),
              repr(screen(emu, SYM)[0][24]))
        check(p + 'core running', emu.byte(SYM['core_state']) == 1)


if __name__ == '__main__':
    main()
