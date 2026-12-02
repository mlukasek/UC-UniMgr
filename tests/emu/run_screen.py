"""Screen of the core (M1): title with the clock of the card, menu line and the card on the browser; on the
diagnostic screen (the module diag, CTRL+D) the font (ASCII from the CG-ROM, CP852), attributes in the colour and
the mono mode, the keyboard, dialogs and the input line.

    python tests/emu/run_screen.py      (after build.cmd)
"""
import string
import time

from common import DEV_EMU, VERSION, Emu, SYM, check, finish, fresh_sd, idle, press, screen, start
from vramtext import _planes as planes
from vramtext import glyphs

TBF_NOEXT, TBF_NOFX = 1, 2


def diag(emu):
    """CTRL+D in the browser: the diagnostic screen (the module diag)."""
    idle(emu)
    emu.call('input_press_key', {'key': 'CTRL'})
    press(emu, 'D')
    emu.call('input_release_key', {'key': 'CTRL'})
    emu.run(3)
    return idle(emu)


def main():
    with Emu(unicard_sd=fresh_sd()) as emu:
        check('colour: core running', start(emu, tb_flags=TBF_NOFX))
        t0 = time.time()                # fw 0.26 (no STATUS): no network pictogram in the browser after seconds
        while time.time() - t0 < 2.2:
            emu.run(25)
        check('fw 0.26: nothing left of the clock', emu.byte(SYM['net_state']) == 0
              and screen(emu, SYM)[0][0][69:71] == '  ', repr(screen(emu, SYM)[0][0][66:72]))
        check('colour: VRAM extension found', emu.byte(SYM['scr_color']) == 1)
        idle(emu)
        text, attrs = screen(emu, SYM)
        check('title', text[0][17:38] == '> Unicard Manager 3.0', repr(text[0]))
        clock = text[0][72:80]
        check('clock HH:MM:SS', len(clock) == 8 and clock[2] == ':' and clock[5] == ':'
              and clock.replace(':', '').isdigit(), repr(clock))
        check('clock reverse, ends at column 79', attrs[0][72:80] == 'r' * 8, attrs[0])
        check('menu from column 19 as the title', text[2][19:].startswith('F1Help F2Apps F3View F4Edit F5Tools ')
              and text[0][19:38] == 'Unicard Manager 3.0', repr(text[:3]))
        check('menu keys F1-F5 reversed', attrs[2][19:21] == 'rr' and attrs[2][21] == 'n' and attrs[2][26:28] == 'rr'
              and attrs[2][33:35] == 'rr' and attrs[2][40:42] == 'rr' and attrs[2][47:49] == 'rr'
              and attrs[2][49] == 'n', attrs[2][:56])
        # SHIFT held alone: at once F6-F10 (the modules' F-keys, SHIFT+F1-F5; the author 2026-11-25), released: F1-F5
        emu.call('input_press_key', {'key': 'SHIFT'})
        emu.run(3)
        line = screen(emu, SYM)[0][2]
        check('SHIFT held: F6-F10 at once', line[19:].startswith('F6Files F7Fav F8Card F9Mount F10Term ')
              and line[74:80] == 'Reboot', repr(line))
        emu.call('input_release_key', {'key': 'SHIFT'})
        emu.run(3)
        check('SHIFT released: F1-F5 again', screen(emu, SYM)[0][2][19:].startswith('F1Help F2Apps'),
              repr(screen(emu, SYM)[0][2]))
        check('the title with the card and its firmware, below it the mounted images (none)',
              text[0][17:].startswith('> Unicard Manager ' + VERSION + ' (fw 0.26) ')
              and text[1][19:].split() == ['R:-', 'Q:-', 'A:-', 'B:-'], repr(text[0]) + repr(text[1]))
        check('row 1: the labels normal (not like keys)', attrs[1][19:63] == 'n' * 44, attrs[1][19:63])
        diag(emu)
        text, attrs = screen(emu, SYM)
        check('diagnostics: the header reversed, the clock at its end',
              text[0].startswith(' Diagnostics: font and keyboard') and attrs[0][:80] == 'r' * 80
              and text[0][74] == ':' and text[0][77] == ':', repr(text[0]) + attrs[0])
        grid = ''.join(text[r][6:6 + 32:2] for r in range(8, 14))
        want = ''.join(chr(c) for c in range(0x20, 0x80)).replace(chr(0x7F), ' ')
        check('ASCII glyphs from the CG-ROM', grid == want, repr(grid))
        # CP852 glyphs: every code 80h-FFh drawn (decoded back to itself or to a twin with the same bitmap)
        font = glyphs(emu, SYM)
        empty = [c for c in range(0x80, 0x100) if c != 0xFF and not any(font[c])]
        check('CP852 80h-FEh all have a glyph', not empty, ' '.join('%02X' % c for c in empty))
        def g(ch):
            return font[ch.encode('cp852')[0]]
        check('c with caron: Lamac rows 0-1 + rows 2-7 of c', g('č')[:2] == bytes([0x28, 0x10])
              and g('č')[2:] == g('c')[2:])
        check('C with caron: rows 0-1 from the table', g('Č')[:2] == bytes([0x28, 0x3C])
              and g('Č')[2:] == g('C')[2:])
        check('box drawing from the CG-ROM', g('─') == bytes([0, 0, 0, 0, 0xFF, 0, 0, 0]))
        check('attributes NORM BAR HI REV', attrs[4][50:74] == 'nnnnnnrrrrrrnhhhhnrrrrrr', attrs[4][50:74])
        # the clock runs: the second changes. The card's RTC follows the host clock, and at full speed the
        # emulator may run 2 s of frames in less than 1 s: emulate until it changes, at most 3 s of host time.
        t0 = time.time()
        while True:
            emu.run(25)
            text2, _ = screen(emu, SYM)
            if text2[0][72:80] != clock or time.time() - t0 > 3:
                break
        check('clock ticks', text2[0][72:80] != clock, '%s -> %s' % (clock, text2[0][72:80]))
        check('fw 0.26: no network pictogram', emu.byte(SYM['net_state']) == 0, str(emu.byte(SYM['net_state'])))
        # keyboard
        emu.key('A')
        check('key a', 'Key: 61 \'a\'' in screen(emu, SYM)[0][23])
        emu.call('input_press_key', {'key': 'SHIFT'})
        emu.key('B')
        emu.call('input_release_key', {'key': 'SHIFT'})
        emu.run(3)
        check('key SHIFT+B: a command (special K_ALT + 1)', 'Key: special 21' in screen(emu, SYM)[0][23],
              screen(emu, SYM)[0][23])
        emu.key('F3')
        check('key F3', 'Key: special 12' in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        emu.call('input_press_key', {'key': 'ALPHA'})      # ALPHA+V: special 20h + 21
        emu.run(2)
        emu.key('V')
        emu.call('input_release_key', {'key': 'ALPHA'})
        emu.run(3)
        check('key ALPHA+V', 'Key: special 35' in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        emu.key('ALPHA')
        emu.run(3)
        check('ALPHA alone: no key', 'Key: special 35' in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        emu.call('input_press_key', {'key': 'SHIFT'})      # SHIFT+CR: special K_SCR (0Fh)
        emu.key('CR')
        emu.call('input_release_key', {'key': 'SHIFT'})
        emu.run(3)
        check('key SHIFT+CR', 'Key: special 0F' in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        # autorepeat: holding a key for 40 frames gives more than one key
        emu.call('input_press_key', {'key': 'DOWN'})
        n0 = emu.word(SYM['frame_cnt'])
        emu.run(40)
        emu.call('input_release_key', {'key': 'DOWN'})
        check('frames counted', emu.word(SYM['frame_cnt']) - n0 >= 39)
    # windows and dialogs: message box over the screen, closed by a key, the screen below repainted
    with Emu(unicard_sd=fresh_sd()) as emu:
        start(emu, tb_flags=TBF_NOFX)
        diag(emu)
        before, _ = screen(emu, SYM)
        press(emu, 'M')
        text, _ = screen(emu, SYM)
        check('message box frame', text[9][27:52] == '╔' + '═' * 23 + '╗', repr(text[9][27:52]))
        check('message box text', text[11][29:48] == 'Unicard Manager 3.0', repr(text[11]))
        check('message box bottom', text[15][27] == '╚' and text[15][51] == '╝')
        press(emu, 'SPACE')
        after, _ = screen(emu, SYM)
        check('closed, screen repainted', after[1:23] == before[1:23])
        # progress bars (API_PBAR, the author 2026-11-16): 40 cells at row 10-14, column 20: 0, 7, 50, 99, 100 %
        press(emu, 'P')
        text, attrs = screen(emu, SYM)
        dots = '░'
        check('bar 0 %: the dots, the percent in the middle', text[10][20:60] == dots * 17 + ' 0 % ' + dots * 18
              and attrs[10][20:60] == 'n' * 40, repr(text[10][20:60]))
        check('bar 7 %: 22 pixels (2 cells and 6 pixels)', attrs[11][20:22] == 'rr' and text[11][22] == '?'
              and text[11][23:60] == dots * 14 + ' 7 % ' + dots * 18, repr(text[11][20:60]) + attrs[11][20:60])
        lin = planes(emu, SYM)[0]
        check('bar 7 %: the part cell, its left 6 pixels', [lin[11 * 640 + 22 + k * 80] for k in range(8)] == [0x3F] * 8,
              repr([lin[11 * 640 + 22 + k * 80] for k in range(8)]))
        check('bar 50 %: 20 cells inverse, the percent across the edge', attrs[12][20:60] == 'r' * 20 + 'n' * 20
              and text[12][37:43] == ' 50 % ' and text[12][43:60] == dots * 17, repr(text[12][20:60]))
        check('bar 99 %: 316 pixels', attrs[13][20:59] == 'r' * 39 and text[13][36:43] == '  99 % '
              and [lin[13 * 640 + 59 + k * 80] for k in range(8)] == [0x0F] * 8, attrs[13][20:60])
        check('bar 100 %: all inverse', attrs[14][20:60] == 'r' * 40 and text[14][36:43] == ' 100 % ',
              repr(text[14][20:60]))
        press(emu, 'SPACE')
        check('bars closed, screen repainted', screen(emu, SYM)[0][1:23] == before[1:23])
        press(emu, 'Q')
        text, attrs = screen(emu, SYM)
        check('question', '[Y]es   [N]o' in text[13])
        y = text[13].index('[Y]es')
        # the keys Y, N black on yellow, the rest yellow; the button for CR (the first) marked inverse: its yellow
        # cells read 'r', its key 'n' (the author 2026-11-26: a default choice shown, the arrows change it)
        check('question: Yes marked, the keys black on yellow', attrs[13][y:y + 12] == 'rnrrrnnnhehh',   # (spaces read 'n')
              attrs[13][y:y + 12])
        press(emu, 'RIGHT')
        check('question: RIGHT marks No', screen(emu, SYM)[1][13][y:y + 12] == 'hehhhnnnrnrr', screen(emu, SYM)[1][13][y:y + 12])
        press(emu, 'RIGHT')
        check('question: RIGHT again: round to Yes', screen(emu, SYM)[1][13][y:y + 12] == 'rnrrrnnnhehh',
              screen(emu, SYM)[1][13][y:y + 12])
        press(emu, 'LEFT')
        press(emu, 'CR')
        check('CR on No: No', "Key: 4E 'N'" in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        press(emu, 'Q')
        press(emu, 'CR')
        check('CR at once: Yes', "Key: 59 'Y'" in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        press(emu, 'Q')
        press(emu, 'Y')
        check('answer Yes', "Key: 59 'Y'" in screen(emu, SYM)[0][23], screen(emu, SYM)[0][23])
        press(emu, 'Q')
        press(emu, 'BREAK')
        check('answer ESC = No', "Key: 4E 'N'" in screen(emu, SYM)[0][23])
        # input line: cursor to the end, two left, insert, delete forward, backspace, CR
        press(emu, 'E')
        for k in ('LEFT', 'LEFT', '7'):
            press(emu, k)
        check('input insert', screen(emu, SYM)[0][23][40:53] == '192.168.1.710', repr(screen(emu, SYM)[0][23]))
        press(emu, 'INSERT', shift=True)
        press(emu, 'DEL')
        press(emu, 'CR')
        line = screen(emu, SYM)[0][23]
        check('input delete + backspace + CR', line[40:52] == '192.168.1.0 ' and "Key: 2B '+'" in line, repr(line))
        press(emu, 'BREAK')
        check('ESC: back to the browser', screen(emu, SYM)[0][24].startswith('Path: /'))
    with Emu(unicard_sd=fresh_sd()) as emu:
        check('mono: core running', start(emu, tb_flags=TBF_NOEXT | TBF_NOFX))
        check('mono: no colour', emu.byte(SYM['scr_color']) == 0)
        idle(emu)
        check('mono: title', screen(emu, SYM)[0][0][17:38] == '> Unicard Manager 3.0')
        diag(emu)
        text, attrs = screen(emu, SYM)
        check('mono: attributes n r n r', attrs[4][50:74] == 'nnnnnnrrrrrrnnnnnnrrrrrr', attrs[4][50:74])
        check('mono: display line', '640x200 mono' in text[4])
    if DEV_EMU:                         # the UC API rev 2: STATUS LINK=1, the wired pictogram left of the clock
        with Emu(unicard_sd=fresh_sd(), unicard_rev2=True) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            t0 = time.time()            # (it looks every 5 s of the card's clock, which is the host's)
            while emu.byte(SYM['net_state']) == 0 and time.time() - t0 < 8:
                emu.run(25)
            text = screen(emu, SYM)[0]
            check('rev 2: wired network up', emu.byte(SYM['net_state']) == 1, str(emu.byte(SYM['net_state'])))
            check('rev 2: its pictogram in columns 69-70', text[0][69:71].strip() != '' and text[0][71] == ' ',
                  repr(text[0][66:72]))
            press(emu, 'F1')            # a window: the pictogram stays (row 0 is not under it)
            press(emu, 'BREAK')
            check('rev 2: after a window still there', screen(emu, SYM)[0][0][69:71] == text[0][69:71])
            # the cable out (LINK 0, kept + 1): the pictogram crossed out in red (plane III), then back
            def red():
                p3 = emu.region('vram_phys_plane', 0, 8000, 2)
                return [p3[(l * 80 + 64) >> 1:(l * 80 + 80) >> 1] for l in range(8)]
            red_up = red()
            emu.poke(SYM['net_link'], bytes([1]))
            t0 = time.time()
            while emu.byte(SYM['net_state']) != 2 and time.time() - t0 < 3:
                emu.run(25)
            emu.run(10)                 # (the state is set before its drawing: a run may stop between them)
            check('the cable out: state 2, the red cross over the pictogram', emu.byte(SYM['net_state']) == 2
                  and red() != red_up and screen(emu, SYM)[0][0][72:80].count(':') == 2, str(emu.byte(SYM['net_state'])))
            t0 = time.time()
            while emu.byte(SYM['net_state']) != 1 and time.time() - t0 < 7:
                emu.run(25)
            emu.run(10)
            check('the cable back (STATUS again): no red', emu.byte(SYM['net_state']) == 1 and red() == red_up)
            # after the start the PHY link takes seconds: LINK 0 blinks, no cross, until it was up or NET_GRACE s
            t0 = time.time()            # poked just after a STATUS (the next one 5 s later)
            while emu.byte(SYM['net_cnt']) != 4 and time.time() - t0 < 7:
                emu.run(5)
            emu.poke(SYM['net_grace'], bytes([0]))
            emu.poke(SYM['net_link'], bytes([1]))
            seen = set()
            t0 = time.time()
            while time.time() - t0 < 2.5:
                emu.run(5)
                seen.add(emu.byte(SYM['net_state']))
            check('after the start the cable down blinks, no cross', 0 in seen and 1 in seen and 2 not in seen
                  and red() == red_up, str(seen))
            t0 = time.time()
            while emu.byte(SYM['net_grace']) != 15 and time.time() - t0 < 4:
                emu.run(25)
            emu.run(50)
            check('the link up: the blinking over', emu.byte(SYM['net_state']) == 1
                  and emu.byte(SYM['net_grace']) == 15, str(emu.byte(SYM['net_grace'])))
            # a Wi-Fi card (CAP_WIFI) without WIFISTATUS (the emulator): LINK=1, no RSSI: the whole fan (state 6);
            # the clock keeps ticking (the unknown command's error cleared)
            emu.poke(SYM['uc_caps'], bytes([emu.byte(SYM['uc_caps']) | 0x08]))
            clock = screen(emu, SYM)[0][0][72:80]
            t0 = time.time()
            while emu.byte(SYM['net_state']) != 6 and time.time() - t0 < 4:
                emu.run(25)
            check('Wi-Fi without WIFISTATUS: LINK, the whole fan', emu.byte(SYM['net_state']) == 6,
                  str(emu.byte(SYM['net_state'])))
            t0 = time.time()
            while time.time() - t0 < 1.5:
                emu.run(25)
            check('Wi-Fi: the clock still ticks', screen(emu, SYM)[0][0][72:80] != clock)
    finish()


if __name__ == '__main__':
    main()
