"""The joysticks (the author 2026-11-25: "pojď na ovládání joystickem"): JOY1 and JOY2 are the columns 10 and 11 of
the core's key matrix (ports F0h, F1h with the strobes PA4, PA5): the directions are the cursor keys with their
repeat, fire 1 CR, fire 2 ESC. So the browser, its menus and the dialogs go by a joystick: a directory in and out, a
program run after its question, the menu F5 and a module from it.

The emulator's joysticks are of the type NUM_KEYPAD (tools/emu/mzemu.py): MCP input_send_joystick sets their state.

    python tests/emu/run_joy.py      (after build.cmd)
"""
from common import DEV_EMU, SYM, Emu, alt, check, finish, fresh_sd, idle, press, screen, skip_cloud, start
from run_run import ran, small

TBF_NOFX = 2
UP, DOWN, LEFT, RIGHT, FIRE1, FIRE2 = 1, 2, 4, 8, 16, 32


def joy(emu, state, port=0, frames=3):
    emu.call('input_send_joystick', {'port': port, 'state': state, 'frames': frames})
    emu.run(3)
    idle(emu)


def cursor(emu):
    return screen(emu, SYM)[0][23][1:30].rstrip()


def text_has(emu, s):
    return any(s in line for line in screen(emu, SYM)[0])


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    extra = {'GAMES/game.mzf': small(), 'DOCS/readme.txt': b'hello'}
    extra.update({'LIST/f%02d.txt' % i: b'x' for i in range(30)})
    with Emu(unicard_sd=fresh_sd('sd-test-joy', extra=extra), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        check(p + 'the first directory', cursor(emu) == 'DOCS', repr(cursor(emu)))
        joy(emu, DOWN)
        check(p + 'JOY1 down: the next entry', cursor(emu) == 'GAMES', repr(cursor(emu)))
        joy(emu, UP)
        joy(emu, DOWN, port=1)
        check(p + 'JOY1 up, JOY2 down', cursor(emu) == 'GAMES', repr(cursor(emu)))
        joy(emu, FIRE1)
        check(p + 'fire 1: into the directory', screen(emu, SYM)[0][24].startswith('Path: /GAMES'),
              repr(screen(emu, SYM)[0][24]))
        joy(emu, FIRE2)
        check(p + 'fire 2: back, the cursor on it', screen(emu, SYM)[0][24].startswith('Path: / ')
              and cursor(emu) == 'GAMES', repr(screen(emu, SYM)[0][23:25]))
        # held down: the repeat of a cursor key
        joy(emu, DOWN)                  # LIST
        joy(emu, FIRE1)
        joy(emu, DOWN, frames=50)       # 1 s held: the first at once, the repeat after 0.4 s every 40 ms
        name = cursor(emu)
        n = int(name[1:3]) if name.startswith('f') and name[1:3].isdigit() else -1
        check(p + 'held down: it repeats', 8 <= n <= 28, repr(name))
        joy(emu, FIRE2)
        # the menu F5 by the joystick: the bar down, fire 2 closes it
        emu.key('F5')
        idle(emu)
        check(p + 'F5: the menu Tools', text_has(emu, 'Sort: next order'))
        joy(emu, DOWN)
        joy(emu, FIRE2)
        check(p + 'fire 2: the menu closed', not text_has(emu, 'Sort: next order'))
        # fire 2 stops a long work (API_BREAK): a new image of 1.44 MB
        alt(emu, 'K')
        for _ in range(5):
            press(emu, 'DOWN')
        press(emu, 'CR')
        emu.key('CR')                   # (the default name; the writing takes hundreds of frames)
        emu.run(10)
        emu.call('input_send_joystick', {'port': 1, 'state': FIRE2, 'frames': 20})
        for _ in range(20):
            if text_has(emu, 'Stopped: the image was deleted.'):
                break
            emu.run(10)
        check(p + 'fire 2 of JOY2 stops a long work', text_has(emu, 'Stopped: the image was deleted.'))
        press(emu, 'CR')
        # a program: its question, fire 2 no, fire 1 yes: it runs
        joy(emu, UP)                    # GAMES
        joy(emu, FIRE1)
        joy(emu, DOWN)                  # (past "..")
        check(p + 'in GAMES on game.mzf', cursor(emu) == 'game.mzf', repr(cursor(emu)))
        joy(emu, FIRE1)
        check(p + 'fire 1 on a program: the question', text_has(emu, 'Run game.mzf?'))
        joy(emu, FIRE2)
        check(p + 'fire 2: no', not text_has(emu, 'Run game.mzf?') and cursor(emu) == 'game.mzf')
        joy(emu, FIRE1)                 # the question again: Yes marked; right marks No, fire 1 takes the marked one
        joy(emu, RIGHT)
        joy(emu, FIRE1)
        check(p + 'right, fire 1: No (the marked button)', not text_has(emu, 'Run game.mzf?')
              and cursor(emu) == 'game.mzf' and not ran(emu, 0x5A, frames=40))
        joy(emu, FIRE1)
        emu.call('input_send_joystick', {'port': 0, 'state': FIRE1, 'frames': 3})
        check(p + 'fire 1, fire 1: it runs', ran(emu, 0x5A))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
