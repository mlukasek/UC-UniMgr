"""Finding (the author 2026-11-25: "zkus to vyhledávání", docs/napady.md 3):
- the viewer (view): SHIFT+F a text (any case) from the top of the screen, read on in parts (SEEK with the UC API rev 2,
  else the bytes before read and dropped), the line found at the top and the text inverted; SHIFT+N the next one; past
  the last one "not found to the end. Search from the start?", Y finds the first again; in hex the row of 16 bytes;
  not there at all: "not found.";
- the editor (edit): ALPHA+F and CTRL+F from the cursor, ALPHA+N and CTRL+N the next one, the cursor on it; from the
  start after the question;
- the module find (CTRL+F in the browser): the names in the directory and below (a part of the name, or * and ?), the
  list of their full paths, CR puts the browser on one, ESC back where it was; nothing: "Nothing found.".

    python tests/emu/run_search.py      (after build.cmd)
"""
import os

from common import (DEV_EMU, ROOT, SYM, Emu, alt, check, finish, fresh_sd, idle, load_sym, press, screen, skip_cloud,
                    start, type_text)

TBF_NOFX = 2
ESYM = load_sym(os.path.join(ROOT, 'build', 'mod', 'edit.sym'))
VSYM = load_sym(os.path.join(ROOT, 'build', 'mod', 'view.sym'))


def big():
    """Lines "Line 00000" .. ; NEEDLE in the lines 4000 and 5500 (66 KB: past the first window and its parts)."""
    out = []
    for i in range(6000):
        if i == 4000:
            out.append(b'Line %05d with a needle here\n' % i)
        elif i == 5500:
            out.append(b'Line %05d\tand NeEdLe again\n' % i)
        else:
            out.append(b'Line %05d\n' % i)
    return b''.join(out)


def text_has(emu, s):
    return any(s in line for line in screen(emu, SYM)[0])


def ctrl(emu, key):
    emu.call('input_press_key', {'key': 'CTRL'})
    emu.key(key)
    emu.call('input_release_key', {'key': 'CTRL'})
    idle(emu)


def ask(emu, text):
    """The text into the open question (its old one deleted), CR."""
    for _ in range(PATDEL):
        press(emu, 'DEL')
    type_text(emu, text)
    press(emu, 'CR')
    for _ in range(60):                 # (the search reads the file: until the window "Searching" is gone)
        if not text_has(emu, 'Searching, ESC stops'):
            break
        emu.run(20)
    idle(emu)


PATDEL = 12


def goto(emu, name):
    press(emu, 'LEFT', shift=True)
    for _ in range(20):
        if screen(emu, SYM)[0][23][1:30].rstrip() == name:
            return True
        press(emu, 'DOWN')
    return False


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    extra = {'DOCS/big.txt': big(), 'DOCS/b.txt': b'one\ntwo\nthree two\n', 'DOCS/HIGH/notes.txt': b'n',
             'DOCS/huge.txt': b''.join(b'Line %06d  The quick brown fox. 0123456789\r\n' % i for i in range(14000)),
             'GAMES/highway.mzt': b'x', 'GAMES/SUB/hiscore.txt': b'h', 'GAMES/SUB/deep/high.txt': b'd'}
    sd = fresh_sd('sd-test-find', extra=extra)
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'CR')                # DOCS
        check(p + 'big.txt', goto(emu, 'big.txt'))
        press(emu, 'CR')                # the viewer
        alt(emu, 'F')
        check(p + 'view SHIFT+F: the question', text_has(emu, 'Find the text (any case):'))
        ask(emu, 'needle')
        text, attrs = screen(emu, SYM)
        row = text[1]
        col = row.find('needle')
        check(p + 'view: the line found at the top', row.startswith('Line 04000 with a needle here'), repr(text[:3]))
        check(p + 'view: the text inverted', col > 0 and attrs[1][col:col + 6] == 'r' * 6
              and attrs[1][col - 1] != 'r', repr(attrs[1][:40]))
        alt(emu, 'N')
        idle(emu)
        text, attrs = screen(emu, SYM)
        col = text[1].find('NeEdLe')
        check(p + 'view SHIFT+N: the next one (after a TAB)', text[1].startswith('Line 05500')
              and col == 20 and attrs[1][col:col + 6] == 'r' * 6, repr(text[1]) + repr(attrs[1][:40]))
        alt(emu, 'N')
        idle(emu)
        check(p + 'view: past the last one, the question', text_has(emu, '"needle" not found to the end.')
              and text_has(emu, 'Search from the start?'), repr(screen(emu, SYM)[0][8:16]))
        press(emu, 'Y')
        for _ in range(60):
            if not text_has(emu, 'Searching, ESC stops'):
                break
            emu.run(20)
        idle(emu)
        check(p + 'view Y: the first one again', screen(emu, SYM)[0][1].startswith('Line 04000'))
        alt(emu, 'F')
        ask(emu, 'zzz')
        check(p + 'view: not there', text_has(emu, '"zzz" not found to the end.'))
        press(emu, 'Y')
        for _ in range(60):
            if not text_has(emu, 'Searching, ESC stops'):
                break
            emu.run(20)
        idle(emu)
        check(p + 'view: not there from the start', text_has(emu, '"zzz" not found.'))
        press(emu, 'CR')
        press(emu, 'TAB')               # hex
        alt(emu, 'F')
        ask(emu, 'needle')
        text, attrs = screen(emu, SYM)
        check(p + 'view hex: the row of it', text[1].startswith('00') and 'needle' in text[1]
              and 'r' in attrs[1][8:56], repr(text[1]) + repr(attrs[1]))
        press(emu, 'BREAK')
        idle(emu)
        # a long search (590 KB, not there): the bar with the percent below the text, the frame whole, ESC stops it
        # (the author 2026-11-26: "chtělo by to nějaký progress a taky vpravo je okno přerušené")
        check(p + 'huge.txt', goto(emu, 'huge.txt'))
        press(emu, 'CR')
        alt(emu, 'F')
        for _ in range(PATDEL):
            press(emu, 'DEL')
        type_text(emu, 'qqq')
        emu.key('CR')
        emu.run(150)
        text, attrs = screen(emu, SYM)
        r = next((i for i, ln in enumerate(text) if 'Searching, ESC stops: qqq' in ln), None)
        check(p + 'view: searching', r is not None, repr(text[8:16]))
        if r is not None:
            col = len(text[r - 1].rstrip()) - 1     # the corner of the frame's top line: the column of its right edge
            check(p + 'view: the frame whole on the text row and the bar row', col > 40
                  and text[r][col] == text[r + 1][col] != ' ', repr(text[r]) + repr(text[r + 1]))
            pct = emu.byte(VSYM['lastpct'])     # (its digits over the inverse part: not read from the screen)
            check(p + 'view: the bar with the percent, its done part inverse', 0 < pct < 100 and ' %' in text[r + 1]
                  and 'r' in attrs[r + 1], '%d %r %r' % (pct, text[r + 1], attrs[r + 1]))
            emu.run(150)
            pct2 = emu.byte(VSYM['lastpct'])
            check(p + 'view: the percent grows', pct < pct2 < 100, '%d %d' % (pct, pct2))
        emu.key('BREAK', frames=10)     # (held as a hand does: ESC is asked for after every part of 4 KB, 5 frames)
        idle(emu)
        check(p + 'view: ESC stopped the search, the file shown', not text_has(emu, 'Searching')
              and screen(emu, SYM)[0][1].startswith('Line 000000'), repr(screen(emu, SYM)[0][1]))
        press(emu, 'BREAK')
        idle(emu)
        # the editor
        check(p + 'b.txt', goto(emu, 'b.txt'))
        alt(emu, 'E')
        alt(emu, 'F')
        check(p + 'edit ALPHA+F: the question', text_has(emu, 'Find the text (any case):'))
        ask(emu, 'TWO')
        check(p + 'edit: the cursor on it', emu.word(ESYM['cur']) == 4, str(emu.word(ESYM['cur'])))
        ctrl(emu, 'N')
        check(p + 'edit CTRL+N: the next one', emu.word(ESYM['cur']) == 14, str(emu.word(ESYM['cur'])))
        alt(emu, 'N')
        check(p + 'edit: past the last one, the question', text_has(emu, '"TWO" not found to the end.'))
        press(emu, 'Y')
        check(p + 'edit Y: the first one again', emu.word(ESYM['cur']) == 4, str(emu.word(ESYM['cur'])))
        ctrl(emu, 'F')
        ask(emu, 'thr')
        check(p + 'edit CTRL+F', emu.word(ESYM['cur']) == 8, str(emu.word(ESYM['cur'])))
        press(emu, 'BREAK')
        idle(emu)
        # find files: from the root
        press(emu, 'BREAK')
        idle(emu)
        ctrl(emu, 'F')
        check(p + 'CTRL+F: the question', text_has(emu, 'A part of the name') and text_has(emu, 'In this directory'))
        ask(emu, 'high')
        for _ in range(100):
            if text_has(emu, 'Found high'):
                break
            emu.run(20)
        idle(emu)
        text = screen(emu, SYM)[0]
        found = [l.strip() for l in text[1:23] if l.strip().startswith('/')]
        check(p + 'find "high": the title', text_has(emu, 'Found high: 3 in /'), repr(text[:3]))
        check(p + 'find "high": the paths (a directory too)',
              sorted(found) == ['/DOCS/HIGH', '/GAMES/SUB/deep/high.txt', '/GAMES/highway.mzt'], repr(found))
        # CR on /GAMES/highway.mzt
        rows = [i for i, l in enumerate(text) if l.strip() == '/GAMES/highway.mzt']
        for _ in range(rows[0] - 1 if rows else 0):
            press(emu, 'DOWN')
        press(emu, 'CR')
        idle(emu)
        text = screen(emu, SYM)[0]
        check(p + 'CR: the browser on it', text[24].startswith('Path: /GAMES') and text[23][1:30].rstrip() ==
              'highway.mzt', repr(text[23:25]))
        # a wildcard from /GAMES; ESC back
        ctrl(emu, 'F')
        ask(emu, '*.TXT')
        for _ in range(100):
            if text_has(emu, 'Found *.TXT'):
                break
            emu.run(20)
        idle(emu)
        found = sorted(l.strip() for l in screen(emu, SYM)[0][1:23] if l.strip().startswith('/'))
        check(p + 'find *.TXT in /GAMES', found == ['/GAMES/SUB/deep/high.txt', '/GAMES/SUB/hiscore.txt'],
              repr(found))
        press(emu, 'BREAK')
        idle(emu)
        text = screen(emu, SYM)[0]
        check(p + 'ESC: the browser where it was', text[24].startswith('Path: /GAMES') and
              text[23][1:30].rstrip() == 'highway.mzt', repr(text[23:25]))
        ctrl(emu, 'F')
        ask(emu, 'qqq')
        for _ in range(50):
            if text_has(emu, 'Nothing found.'):
                break
            emu.run(20)
        check(p + 'nothing found', text_has(emu, 'Nothing found.'))
        press(emu, 'CR')


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
