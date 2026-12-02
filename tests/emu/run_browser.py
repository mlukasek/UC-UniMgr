"""File browser (M2): listing and sorting, two columns and pages, cursor keys, entering and leaving directories
(the cursor goes back to the directory left), long names, the limit of 800 entries, STAT details, effects; the
autorepeat in real time, a key tapped while a page draws, rows 22 and 23 while the cursor moves.

Names are ASCII: the emulator passes host names in UTF-8, the real card in CP852 (docs/vyvoj.md).

    python tests/emu/run_browser.py      (after build.cmd)
"""
import os

from common import VERSION, Emu, SYM, check, finish, fresh_sd, idle, press, screen, start

TBF_NOEXT, TBF_NOFX = 1, 2
LIST_ROW, LIST_ROWS = 4, 18


def sd_tree():
    files = {}
    for n, size in [('Bomber.mzf', 12345), ('Highway.mzf', 4096), ('manic miner.mzf', 23456),
                    ('A very long name of a game1.mzf', 777), ('disk1.dsk', 1500), ('readme.txt', 120),
                    ('cap.mzf', 1), ('Cap2.mzf', 2), ('zz.wav', 3)]:
        files['GAMES/' + n] = b'x' * size
    files['GAMES/ARCADE/x.mzf'] = b'z'
    files['GAMES/Adventure/y.mzf'] = b'z'
    files['TOOLS/t.mzf'] = b'z'
    for i in range(100):
        files['MANY/f%03d.mzf' % i] = b'm'
    for i in range(850):
        files['HUGE/h%04d.mzf' % i] = b'h'
    return files


def slots(text):
    """The 36 slots of the list: (name part, size part) from the screen text."""
    out = []
    for col in (0, 40):
        for r in range(LIST_ROWS):
            cell = text[LIST_ROW + r][col:col + 40]
            out.append((cell[:30].rstrip(), cell[31:39].strip()))
    return out


def bar(attrs):
    """Slot number under the selection bar (inverse), or None."""
    for col, base in ((0, 0), (40, LIST_ROWS)):
        for r in range(LIST_ROWS):
            if attrs[LIST_ROW + r][col:col + 40] == 'r' * 40:
                return base + r
    return None


def hold(emu, key, frames, shift=False):
    """Hold a key for some frames; the frames (from the press) at which the cursor moved."""
    last = emu.word(SYM['br_cur'])
    moves = []
    if shift:
        emu.call('input_press_key', {'key': 'SHIFT'})
    emu.call('input_press_key', {'key': key})
    for f in range(frames):
        emu.run(1)
        c = emu.word(SYM['br_cur'])
        if c != last:
            moves.append(f)
            last = c
    emu.call('input_release_key', {'key': key})
    if shift:
        emu.call('input_release_key', {'key': 'SHIFT'})
    idle(emu)
    return moves


def runs(emu, sym, key):
    """Press the key (2 frames) and run 10 frames: True when the routine sym ran meanwhile."""
    bp = emu.call('bp_add', {'addr': SYM[sym]})['id']
    emu.call('input_press_key', {'key': key})
    r = emu.run(2)
    emu.call('input_release_key', {'key': key})
    if r.get('stopped_by') != 'breakpoint':
        r = emu.run(10)
    emu.call('bp_remove', {'id': bp})
    idle(emu)
    return r.get('stopped_by') == 'breakpoint'


def responsiveness(emu):
    """In MANY (101 entries) on the first page, cursor on the first entry: the autorepeat in real time, a key
    tapped during the drawing of a page, rows 22 and 23 while the cursor moves."""
    moves = hold(emu, 'DOWN', 60)
    gaps = [b - a for a, b in zip(moves, moves[1:])]
    check('autorepeat: the first after 400 ms (20 frames)', len(gaps) > 1 and 19 <= gaps[0] <= 21, repr(moves))
    check('autorepeat: then every 40 ms (2 frames), a cursor key after 12 repeats every frame',
          len(gaps) > 20 and all(g == 2 for g in gaps[1:13]) and all(g == 1 for g in gaps[13:]), repr(gaps))
    press(emu, 'LEFT', shift=True)
    # a key pressed while another is still held comes at once (fast taps of two keys overlap)
    c0 = emu.word(SYM['br_cur'])
    emu.call('input_press_key', {'key': 'DOWN'})
    emu.run(3)
    c1 = emu.word(SYM['br_cur'])
    emu.call('input_press_key', {'key': 'UP'})
    emu.run(3)
    c2 = emu.word(SYM['br_cur'])
    emu.call('input_release_key', {'key': 'DOWN'})
    emu.run(3)
    emu.call('input_release_key', {'key': 'UP'})
    idle(emu)
    check('UP pressed while DOWN is held comes at once', (c1, c2) == (c0 + 1, c0), repr((c0, c1, c2)))
    # SHIFT+DOWN draws the next page (about 8 frames); DOWN tapped meanwhile for 2 frames is kept (kbd_latch)
    emu.call('input_press_key', {'key': 'SHIFT'})
    emu.call('input_press_key', {'key': 'DOWN'})
    emu.run(2)
    emu.call('input_release_key', {'key': 'DOWN'})
    emu.call('input_release_key', {'key': 'SHIFT'})
    emu.run(1)
    f0 = emu.word(SYM['frame_cnt'])
    emu.key('DOWN', frames=2, gap=1)
    drawing = emu.word(SYM['frame_cnt']) == f0      # the main loop did not run during the tap
    idle(emu)
    check('a key tapped while a page draws is kept', drawing and emu.word(SYM['br_cur']) == 37,
          'cursor %d, tapped during the drawing: %s' % (emu.word(SYM['br_cur']), drawing))
    press(emu, 'LEFT', shift=True)
    # row 22: only on another page, not over the Sharp logo (columns 70-79)
    check('row 22 not drawn on a move within the page', not runs(emu, 'br_draw_line2', 'DOWN'))
    text, _ = screen(emu, SYM)
    check('row 22: the line to column 69, then free for the logo', text[22][69] == '\x01'
          and text[22][70:] == ' ' * 10, repr(text[22][60:]))
    # row 23: the name at once, the date only when the cursor stops
    emu.key('DOWN', frames=2, gap=1)
    text, _ = screen(emu, SYM)
    name = text[23][1:9]
    check('row 23 while moving: the name, no date', name.startswith('f0') and text[23][43:70].strip() == '',
          repr(text[23]))
    emu.run(20)
    text, _ = screen(emu, SYM)
    d = text[23][48:64]
    check('row 23 when stopped: the date', d[2:3] == '.' and d[13:14] == ':' and text[23][1:9] == name,
          repr(text[23]))


def main():
    sd = fresh_sd(extra=sd_tree())
    big = os.path.join(sd, 'GAMES', 'big.hdf')
    with open(big, 'wb') as f:
        f.truncate(120000000)
    with Emu(unicard_sd=sd) as emu:
        check('core running', start(emu, tb_flags=TBF_NOFX))
        idle(emu)
        text, attrs = screen(emu, SYM)
        check('title', text[0][17:38] == '> Unicard Manager 3.0', repr(text[0]))
        s = slots(text)
        check('root: directories sorted, no ..', [n for n, _ in s[:5]] == ['GAMES', 'HUGE', 'MANY', 'TOOLS', 'unicard'],
              repr(s[:5]))
        check('root: <DIR>', s[0][1] == '<DIR>')
        check('root: counts', text[22][1:].startswith(' 5 dirs, 0 files '), repr(text[22]))
        check('root: page 1/1', 'page 1/1' in text[22])
        check('root: path', text[24].startswith('Path: /'))
        check('root: bar on the first entry', bar(attrs) == 0)
        # STAT: date and attributes of the selected entry a moment after the cursor stops
        emu.run(20)
        text, _ = screen(emu, SYM)
        d = text[23][48:64]
        check('STAT date', len(d) == 16 and d[2] == '.' and d[5] == '.' and d[13] == ':', repr(text[23]))
        check('detail name', text[23][1:6] == 'GAMES')
        # into GAMES
        press(emu, 'CR')
        text, attrs = screen(emu, SYM)
        s = slots(text)
        names = [n for n, _ in s if n]
        want = ['..', 'Adventure', 'ARCADE', 'A very long name of a gam~.mzf', 'big.hdf', 'Bomber.mzf', 'cap.mzf',
                'Cap2.mzf', 'disk1.dsk', 'Highway.mzf', 'manic miner.mzf', 'readme.txt', 'zz.wav']
        check('GAMES: sorted (.., dirs, files, case ignored)', names == want, repr(names))
        sizes = dict(s)
        check('GAMES: <UP>', sizes['..'] == '<UP>')
        check('GAMES: size right-aligned', text[LIST_ROW + 5][31:39] == '   12345', repr(text[LIST_ROW + 5]))
        check('GAMES: size in MB', sizes['big.hdf'] == '114M', repr(sizes.get('big.hdf')))
        check('GAMES: path', text[24].startswith('Path: /GAMES '))
        check('GAMES: counts', text[22][1:].startswith(' 2 dirs, 10 files '), repr(text[22]))
        # cursor: DOWN, RIGHT (other column, clamped to the last entry), LEFT, UP
        press(emu, 'DOWN')
        check('DOWN', bar(screen(emu, SYM)[1]) == 1)
        press(emu, 'RIGHT')
        check('RIGHT clamped to the last entry', bar(screen(emu, SYM)[1]) == 12)
        press(emu, 'LEFT')
        check('LEFT', bar(screen(emu, SYM)[1]) == 0)
        # into ARCADE and back by "..": the cursor on ARCADE
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('ARCADE: path', text[24].startswith('Path: /GAMES/ARCADE '))
        press(emu, 'CR')                # on ".."
        text, attrs = screen(emu, SYM)
        check('back by ..: path', text[24].startswith('Path: /GAMES '))
        check('back by ..: cursor on ARCADE', bar(attrs) == 2, str(bar(attrs)))
        # DEL does nothing (the author 2026-11-15: it looked like a delete)
        press(emu, 'DEL')
        check('DEL: nothing, still in /GAMES', screen(emu, SYM)[0][24].startswith('Path: /GAMES '))
        # BREAK (ESC) = back to the parent: cursor on GAMES in the root
        press(emu, 'BREAK')
        text, attrs = screen(emu, SYM)
        check('BREAK: root', text[24].startswith('Path: / '))
        check('BREAK: cursor on GAMES', bar(attrs) == 0)
        press(emu, 'BREAK')
        check('BREAK in the root: nothing', screen(emu, SYM)[0][24].startswith('Path: / '))
        # BREAK held a second in /GAMES/ARCADE: one level only (ESC does not repeat)
        press(emu, 'CR')                # GAMES
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        press(emu, 'CR')                # ARCADE
        check('into /GAMES/ARCADE', screen(emu, SYM)[0][24].startswith('Path: /GAMES/ARCADE '),
              repr(screen(emu, SYM)[0][24]))
        emu.call('input_press_key', {'key': 'BREAK'})
        emu.run(60)
        emu.call('input_release_key', {'key': 'BREAK'})
        idle(emu)
        check('BREAK held a second: one level up, /GAMES', screen(emu, SYM)[0][24].startswith('Path: /GAMES '),
              repr(screen(emu, SYM)[0][24]))
        press(emu, 'BREAK')             # the root again, the cursor on GAMES
        check('BREAK: the root again, the cursor on GAMES', screen(emu, SYM)[0][24].startswith('Path: / ')
              and bar(screen(emu, SYM)[1]) == 0)
        # MANY: 100 files on 3 pages
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('MANY: page 1/3', 'page 1/3' in text[22], repr(text[22]))
        check('MANY: f000 after ..', slots(text)[1][0] == 'f000.mzf')
        check('MANY: right column', slots(text)[18][0] == 'f017.mzf', repr(slots(text)[18]))
        press(emu, 'DOWN', shift=True)  # page down
        text, attrs = screen(emu, SYM)
        check('PGDN: page 2/3', 'page 2/3' in text[22], repr(text[22]))
        check('PGDN: first slot f035', slots(text)[0][0] == 'f035.mzf', repr(slots(text)[0]))
        check('PGDN: bar on the same slot', bar(attrs) == 0)
        press(emu, 'RIGHT', shift=True)  # last
        text, attrs = screen(emu, SYM)
        check('last: page 3/3', 'page 3/3' in text[22])
        check('last: f099', slots(text)[bar(attrs)][0] == 'f099.mzf')
        press(emu, 'LEFT', shift=True)  # first
        check('first: page 1/3', 'page 1/3' in screen(emu, SYM)[0][22])
        responsiveness(emu)
        press(emu, 'BREAK')
        # HUGE: 850 files, 800 shown (the cursor came back on MANY)
        check('back from MANY: cursor on MANY', bar(screen(emu, SYM)[1]) == 2)
        press(emu, 'UP')
        # CR held through the long load and a bit after: no repeat right after the load (CR on ".." would go back)
        emu.call('input_press_key', {'key': 'CR'})
        f0 = emu.word(SYM['frame_cnt'])
        n = 0
        while (emu.word(SYM['frame_cnt']) - f0) & 0xFFFF < 3 and n < 200:
            emu.run(1)
            n += 1
        emu.run(6)
        emu.call('input_release_key', {'key': 'CR'})
        idle(emu)
        text, _ = screen(emu, SYM)
        check('HUGE: CR held through the load does not repeat', text[24].startswith('Path: /HUGE '),
              'load %d frames, %r' % (n, text[24]))
        check('HUGE: too many files', 'too many files' in text[22], repr(text[22]))
        check('HUGE: 799 files + ..', emu.word(SYM['dir_count']) == 800, str(emu.word(SYM['dir_count'])))
        press(emu, 'RIGHT', shift=True)
        text, attrs = screen(emu, SYM)
        check('HUGE: 23 pages', 'page 23/23' in text[22], repr(text[22]))
        check('HUGE: sorted to the end', slots(text)[bar(attrs)][0] == 'h0798.mzf', repr(slots(text)[bar(attrs)]))
        press(emu, 'BREAK')
        # long name: first 25 characters, '~', the extension
        press(emu, 'LEFT', shift=True)
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('long name shortened', slots(text)[3][0] == 'A very long name of a gam~.mzf', repr(slots(text)[3]))
        # logos (no animation with TBF_NOFX): MZ-800 logo at the top left, Sharp logo at the bottom right
        p3 = emu.region('vram_phys_plane', 0, 8000, 2)
        check('MZ-800 logo in plane III', p3[0] == 0x7F, '%02X' % p3[0])
        p4 = emu.region('vram_phys_plane', 0, 8000, 3)
        a = 185 * 80 + 70               # a full line of the ship
        check('Sharp logo in planes III / IV', any(p3[a >> 1:(a + 10) >> 1]) and any(p4[a >> 1:(a + 10) >> 1]))
    # effects run: after enough frames the same picture as without them
    with Emu(unicard_sd=fresh_sd()) as emu:
        start(emu)
        check('effects running', emu.byte(SYM['fx_state']) != 0)
        emu.run(500)
        check('effects done', emu.byte(SYM['fx_state']) == 0 and emu.byte(SYM['fx_shown']) == 1)
        text, _ = screen(emu, SYM)
        check('effects: title typed with the firmware, the cursor off after it',
              text[0][17:].startswith('> Unicard Manager ' + VERSION + ' (fw 0.26) '), repr(text[0]))
        p3 = emu.region('vram_phys_plane', 0, 8000, 2)
        check('effects: MZ-800 logo at column 0', p3[0] == 0x7F)
        before = screen(emu, SYM)[0]
        # FX_AGAIN frames without a key: no slide-in again (the author 2026-11-14), the wave of the MZ-800 logo
        emu.poke(SYM['fx_idle'], (SYM['FX_AGAIN'] - 3).to_bytes(2, 'little'))
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('a while without a key: the wave, not the start effects again', emu.byte(SYM['fx_anim']) == 1
              and emu.byte(SYM['fx_state']) == 0 and text[0][17:38] == '> Unicard Manager 3.0', repr(text[0]))
        emu.run(150)
        check('the wave over: the same picture', emu.byte(SYM['fx_anim']) == 0 and screen(emu, SYM)[0][1:] == before[1:]
              and screen(emu, SYM)[0][0][:70] == before[0][:70]
              and emu.region('vram_phys_plane', 0, 8000, 2)[0] == 0x7F)
        # a key keeps them off
        emu.poke(SYM['fx_idle'], (SYM['FX_AGAIN'] - 30).to_bytes(2, 'little'))
        press(emu, 'DOWN')
        emu.run(40)
        check('a key: no animation for another while', emu.byte(SYM['fx_anim']) == 0
              and emu.word(SYM['fx_idle']) < 100, str(emu.word(SYM['fx_idle'])))
        # a key during an animation (the help, then the oars by turns): it ends at once
        emu.poke(SYM['fx_idle'], (SYM['FX_AGAIN'] - 3).to_bytes(2, 'little'))
        emu.run(10)
        anim = emu.byte(SYM['fx_anim'])
        press(emu, '?')
        check('the help opened during the oars: they ended', anim == 2 and emu.byte(SYM['fx_anim']) == 0, str(anim))
        press(emu, 'BREAK')
        check('the help closed: the title and the logos', screen(emu, SYM)[0][0][17:38] == '> Unicard Manager 3.0'
              and emu.region('vram_phys_plane', 0, 8000, 2)[0] == 0x7F)
    # mono: no logos, no effects
    with Emu(unicard_sd=fresh_sd()) as emu:
        start(emu, tb_flags=TBF_NOEXT)
        check('mono: no effects', emu.byte(SYM['fx_state']) == 0 and emu.byte(SYM['fx_shown']) == 0)
        text, _ = screen(emu, SYM)
        check('mono: title', text[0][17:38] == '> Unicard Manager 3.0')
    finish()


if __name__ == '__main__':
    main()
