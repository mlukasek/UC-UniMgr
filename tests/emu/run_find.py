"""Find by letters in the browser (docs/ovladani-navrh.md): a letter moves the cursor to the next name starting with
it and the same letter again to the next one, around; letters typed within a second make a start of a name; one no
name starts so is dropped; case does not count, with the own emulator build (CP852 names) diacritics neither; the
start typed shows on the path row until the time or another key ends it.

    python tests/emu/run_find.py      (after build.cmd)
"""
import os

from common import DEV_EMU, Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2
NAMES = ['Apple.txt', 'apricot.txt', 'Banana.txt', 'berry.txt', 'Cherry.txt', 'MUD.txt', 'MUSIC.mzf', '1st.txt']


def cur(emu):
    return screen(emu, SYM)[0][23][1:20].rstrip()


def main():
    files = {'F/' + n: b'x' for n in NAMES}
    if DEV_EMU:
        files['F/Čaj.txt'] = b'x'            # "Čaj": a capital C with caron
    sd = fresh_sd('sd-test-find', extra=files)
    with Emu(unicard_sd=sd) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'CR')                        # F (the only directory)
        emu.run(60)
        check('in F', screen(emu, SYM)[0][24].startswith('Path: /F'), repr(screen(emu, SYM)[0][24]))
        press(emu, 'B')
        check('B: Banana', cur(emu) == 'Banana.txt', cur(emu))
        check('the start shown', screen(emu, SYM)[0][24].startswith('Find: B'), repr(screen(emu, SYM)[0][24]))
        press(emu, 'B')
        check('B again: berry (case does not count)', cur(emu) == 'berry.txt', cur(emu))
        press(emu, 'B')
        check('B again: around to Banana', cur(emu) == 'Banana.txt', cur(emu))
        emu.run(60)
        check('the time ends it: the path back', screen(emu, SYM)[0][24].startswith('Path: /F'),
              repr(screen(emu, SYM)[0][24]))
        for k in 'MUS':
            press(emu, k)
        check('MUS typed fast: MUSIC', cur(emu) == 'MUSIC.mzf', cur(emu))
        check('the start MUS shown', screen(emu, SYM)[0][24].startswith('Find: MUS'), repr(screen(emu, SYM)[0][24]))
        press(emu, 'X')
        check('X: no name starts MUSX, dropped', cur(emu) == 'MUSIC.mzf'
              and screen(emu, SYM)[0][24].startswith('Find: MUS '), repr(screen(emu, SYM)[0][24]))
        press(emu, 'DOWN')
        check('another key ends the find', screen(emu, SYM)[0][24].startswith('Path: /F'))
        emu.run(60)
        press(emu, '1')
        check('a digit: 1st.txt', cur(emu) == '1st.txt', cur(emu))
        emu.run(60)
        press(emu, 'Z')
        check('Z: none, the cursor stays', cur(emu) == '1st.txt' and screen(emu, SYM)[0][24].startswith('Path: /F'),
              cur(emu))
        emu.run(60)
        press(emu, 'A')
        press(emu, 'P')
        press(emu, 'R')
        check('APR: apricot', cur(emu) == 'apricot.txt', cur(emu))
        press(emu, 'BREAK')
        check('BREAK during a find: only its end, the directory stays', cur(emu) == 'apricot.txt'
              and screen(emu, SYM)[0][24].startswith('Path: /F'), repr(screen(emu, SYM)[0][24]))
        emu.run(60)
        # sorting: SHIFT+S (also ALPHA+S) turns A-Z, Z-A, AZaz (case sensitive: the byte order), zaZA
        emu.run(60)

        def first():
            press(emu, 'LEFT', shift=True)
            press(emu, 'DOWN')              # past ..
            return cur(emu)
        check('A-Z shown', screen(emu, SYM)[0][24][60:70] == ' Sort: A-Z', repr(screen(emu, SYM)[0][24][60:]))
        check('the S of Sort reversed (SHIFT+S)', screen(emu, SYM)[1][24][60:70] == 'nrnnnnnnnn', screen(emu, SYM)[1][24][60:70])
        check('A-Z: 1st first', first() == '1st.txt', cur(emu))
        press(emu, 'B')                     # the cursor on Banana
        press(emu, 'S', shift=True)
        row = screen(emu, SYM)[0][24]
        check('SHIFT+S: Z-A shown, the cursor still on Banana', row[60:70] == ' Sort: Z-A' and cur(emu) == 'Banana.txt',
              repr(row[60:]) + cur(emu))
        check('Z-A: MUSIC first', first() == 'MUSIC.mzf', cur(emu))
        alt(emu, 'S')
        check('ALPHA+S: AZaz, capitals first: 1st, then Apple', screen(emu, SYM)[0][24][60:70] == 'Sort: AZaz'
              and first() == '1st.txt', cur(emu))
        press(emu, 'DOWN')
        check('AZaz: Apple second', cur(emu) == 'Apple.txt', cur(emu))
        press(emu, 'S', shift=True)
        top = 'Čaj.txt' if DEV_EMU else 'berry.txt'   # the byte order: C with caron (ACh in CP852) after b
        check('SHIFT+S: zaZA (case sensitive Z-A): %s first' % top, screen(emu, SYM)[0][24][60:70] == 'Sort: zaZA'
              and first() == top, repr(screen(emu, SYM)[0][24][60:]) + cur(emu))
        press(emu, 'F5')                    # Tools, S: the next one, back to A-Z
        press(emu, 'S')
        check('Tools, S: A-Z again', screen(emu, SYM)[0][24][60:70] == ' Sort: A-Z', repr(screen(emu, SYM)[0][24][60:]))
        cfg = os.path.join(sd, 'unicard', 'umgr', 'sort.cfg')
        check('the sort saved: sort.cfg = 0', os.path.exists(cfg) and open(cfg, 'rb').read() == b'0')
        if DEV_EMU:
            emu.run(60)
            press(emu, 'C')
            first = cur(emu)
            press(emu, 'C')
            second = cur(emu)
            check('C, C: Cherry and the C with caron (diacritics do not count)',
                  sorted([first[:6], second[:3]]) == sorted(['Cherry', 'Čaj']), repr((first, second)))
    # the sort kept after power-off: Z-A from sort.cfg
    with Emu(unicard_sd=fresh_sd('sd-test-find', extra=dict(files, **{'unicard/umgr/sort.cfg': b'1'}))) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check('sort.cfg 1: Z-A at the start', screen(emu, SYM)[0][24][60:70] == ' Sort: Z-A', repr(screen(emu, SYM)[0][24]))
    finish()


if __name__ == '__main__':
    main()
