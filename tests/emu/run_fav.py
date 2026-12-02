"""The module fav (F7 = SHIFT+F2): the favourites and the recently run programs (the author 2026-11-25).

F7 opens the window on the browser's entry: INST adds it (a file; a directory with '/'), the list is written to
/unicard/umgr/fav.cfg at once; SHIFT+UP moves a favourite; DEL (the backspace) and F8 remove one after a question
(N keeps it); ESC goes back where the browser was; CR on a directory opens it in the browser, CR on a program does
what CR in the browser does ("Run NAME?"); a favourite not on the card any more: a message. Running a program writes
its path into /unicard/umgr/last.cfg (the core); at the next start the module's start entry (MF_START) puts it on
top of /unicard/umgr/recent.cfg and deletes last.cfg; TAB shows Recent, INST there adds the program to the
favourites. The F-key line with SHIFT: F7Fav, F9Mount (Clock in F5 Tools only).

    python tests/emu/run_fav.py      (after build.cmd)
"""
import os

from common import DEV_EMU, SYM, Emu, check, finish, fresh_sd, idle, press, screen, skip_cloud, start
from run_fileman import shift_f
from run_run import small

TBF_NOFX = 2


def text_has(emu, s):
    return any(s in line for line in screen(emu, SYM)[0])


def goto(emu, name):
    """The browser's cursor on the entry name (row 23: the entry under the cursor)."""
    press(emu, 'LEFT', shift=True)
    for _ in range(20):
        if screen(emu, SYM)[0][23][1:30].rstrip() == name:
            return True
        press(emu, 'DOWN')
    return False


def cfg(sd, name):
    p = os.path.join(sd, 'unicard', 'umgr', name)
    return open(p, 'rb').read() if os.path.exists(p) else None


def rows(emu):
    """The entries of the window (the name column)."""
    text = screen(emu, SYM)[0]
    top = [i for i, l in enumerate(text) if ' Favourites ' in l and ' Recent ' in l]
    if not top:
        return None
    out = []
    for l in text[top[0] + 1:]:
        cell = l[6:30].rstrip()
        if not cell or cell.startswith('═') or cell.startswith('CR open'):
            break
        out.append(cell)
    return out


def keys_row(emu):
    """The row of the window's keys (its bottom: the window's size)."""
    return next((i for i, l in enumerate(screen(emu, SYM)[0]) if 'CR open' in l), None)


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    sd = fresh_sd('sd-test-fav', extra={'GAMES/game.mzf': small(), 'DOCS/readme.txt': b'hello\r\n'})
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'DOWN')              # GAMES (DOCS, GAMES, unicard)
        press(emu, 'CR')
        check(p + 'game.mzf', goto(emu, 'game.mzf'))
        shift_f(emu, 7)
        check(p + 'F7: the window, no favourites', text_has(emu, ' Favourites ') and text_has(emu, 'No favourites yet')
              and text_has(emu, 'INST add game.mzf'), repr(screen(emu, SYM)[0][8:16]))
        press(emu, 'INS')
        check(p + 'INST: game.mzf in the list', rows(emu) == ['game.mzf'] and text_has(emu, '/GAMES/'),
              repr(rows(emu)))
        check(p + 'fav.cfg', cfg(sd, 'fav.cfg') == b'/GAMES/game.mzf\r\n', repr(cfg(sd, 'fav.cfg')))
        press(emu, 'INS')
        check(p + 'INST again: not twice', rows(emu) == ['game.mzf'])
        press(emu, 'ESC')
        idle(emu)
        text = screen(emu, SYM)[0]
        check(p + 'ESC: the browser where it was', text[24].startswith('Path: /GAMES') and 'game.mzf' in text[23],
              repr(text[23:25]))
        press(emu, 'BREAK')             # the root, the cursor on GAMES
        idle(emu)
        press(emu, 'UP')                # DOCS
        shift_f(emu, 7)
        press(emu, 'INS')
        check(p + 'a directory: DOCS/', rows(emu) == ['game.mzf', 'DOCS/'], repr(rows(emu)))
        check(p + 'fav.cfg: the directory with /', cfg(sd, 'fav.cfg') == b'/GAMES/game.mzf\r\n/DOCS/\r\n',
              repr(cfg(sd, 'fav.cfg')))
        press(emu, 'UP', shift=True)    # DOCS/ one place up
        check(p + 'SHIFT+UP: moved', rows(emu) == ['DOCS/', 'game.mzf']
              and cfg(sd, 'fav.cfg') == b'/DOCS/\r\n/GAMES/game.mzf\r\n', repr(rows(emu)))
        press(emu, 'DEL')
        check(p + 'DEL: the question', text_has(emu, 'Remove DOCS/ from the favourites?'))
        press(emu, 'N')
        check(p + 'N: kept', rows(emu) == ['DOCS/', 'game.mzf'])
        shift_f(emu, 8)
        press(emu, 'Y')
        check(p + 'F8, Y: removed', rows(emu) == ['game.mzf'] and cfg(sd, 'fav.cfg') == b'/GAMES/game.mzf\r\n',
              repr(rows(emu)))
        press(emu, 'ESC')
        idle(emu)
        shift_f(emu, 7)                 # DOCS again, then CR opens it
        press(emu, 'INS')
        press(emu, 'DOWN')
        press(emu, 'CR')
        idle(emu)
        text = screen(emu, SYM)[0]
        check(p + 'CR on a directory: the browser in it', text[24].startswith('Path: /DOCS'), repr(text[24]))
        # a favourite not on the card any more
        with open(os.path.join(sd, 'unicard', 'umgr', 'fav.cfg'), 'ab') as f:
            f.write(b'/GAMES/gone.mzf\r\n')
        shift_f(emu, 7)
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        press(emu, 'CR')
        check(p + 'CR on a missing one: the message', text_has(emu, 'gone.mzf is not there any more.'),
              repr(screen(emu, SYM)[0][8:16]))
        press(emu, 'CR')
        press(emu, 'ESC')
        idle(emu)
        check(p + 'then ESC: the browser where it was', screen(emu, SYM)[0][24].startswith('Path: /DOCS'))
        # CR on a program: the core's question, the run writes last.cfg
        shift_f(emu, 7)
        press(emu, 'CR')                # game.mzf (the first)
        check(p + 'CR on a program: "Run game.mzf?"', text_has(emu, 'Run game.mzf?'), repr(screen(emu, SYM)[0][8:16]))
        emu.key('Y')
        emu.run(100)
        check(p + 'the run: last.cfg', cfg(sd, 'last.cfg') == b'/GAMES/game.mzf', repr(cfg(sd, 'last.cfg')))
    # the next start: the start entry takes it among the recent programs
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check(p + 'start: recent.cfg, last.cfg gone', cfg(sd, 'recent.cfg') == b'/GAMES/game.mzf\r\n'
              and cfg(sd, 'last.cfg') is None, repr((cfg(sd, 'recent.cfg'), cfg(sd, 'last.cfg'))))
        shift_f(emu, 7)
        krow = keys_row(emu)
        press(emu, 'TAB')
        check(p + 'TAB: Recent', rows(emu) == ['game.mzf'] and text_has(emu, 'The programs run last'),
              repr(rows(emu)))
        check(p + 'TAB: the window keeps its size (3 favourites, 1 recent)', keys_row(emu) == krow,
              repr((krow, keys_row(emu))))
        # LEFT the left tab, RIGHT the right one (the author 2026-12-02: "nejen TAB, ale i LEFT a RIGHT")
        press(emu, 'LEFT')
        check(p + 'LEFT: Favourites', not text_has(emu, 'The programs run last')
              and text_has(emu, 'TAB/RIGHT Recent'))
        press(emu, 'LEFT')
        check(p + 'LEFT on Favourites: stays', text_has(emu, 'TAB/RIGHT Recent'))
        press(emu, 'RIGHT')
        check(p + 'RIGHT: Recent', rows(emu) == ['game.mzf'] and text_has(emu, 'The programs run last')
              and text_has(emu, 'TAB/LEFT Favourites'), repr(rows(emu)))
        press(emu, 'RIGHT')
        check(p + 'RIGHT on Recent: stays', text_has(emu, 'The programs run last'))
        press(emu, 'DEL')
        check(p + 'Recent, DEL: the question', text_has(emu, 'Remove game.mzf from the recent programs?'))
        press(emu, 'N')
        press(emu, 'ESC')
        idle(emu)
        # the F-key line with SHIFT
        emu.call('input_press_key', {'key': 'SHIFT'})
        emu.run(3)
        line = screen(emu, SYM)[0][2]
        emu.call('input_release_key', {'key': 'SHIFT'})
        emu.run(3)
        check(p + 'SHIFT: F7Fav, F9Mount', 'F7Fav' in line and 'F9Mount' in line and 'Clock' not in line, repr(line))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
