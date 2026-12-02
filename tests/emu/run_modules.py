"""Modules and menus (M5): the module table from /unicard/umgr/*.umx (a bad header and a module needing
capabilities the card does not have are left out), the menus F1 Help, F2 Apps, F5 Tools (the core's and the
modules' items; Tools: the groups File, Disk, Setup), the F-keys of the modules (F3 view, F4 edit, SHIFT+F1 = F6 the
file manager), a module run by its hotkey and from a menu, V on an MZF (the module prog: its records); a window closed over the browser
draws only its rows again (the screen as before it), a module drawing in windows only returns without drawing the
browser again.

    python tests/emu/run_modules.py      (after build.cmd)
"""
import os

from common import ROOT, VERSION, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start

TBF_NOFX = 2


def find(text, s):
    return any(s in line for line in text)


def mzf():
    hdr = bytearray(128)
    hdr[0] = 1
    hdr[1:8] = b'TEST\x92\x8f\r'            # "TESTkc" no: 92h = 'e', 8Fh unknown
    hdr[0x12:0x14] = (0x1234).to_bytes(2, 'little')
    hdr[0x14:0x16] = (0x2000).to_bytes(2, 'little')
    hdr[0x16:0x18] = (0x2003).to_bytes(2, 'little')
    return bytes(hdr) + bytes(0x1234)


def vram(emu):
    """All four planes, the clock (row 0, columns 72-79) cleared out."""
    planes = [bytearray(emu.region('vram_phys_plane', 0, 8000, p)) for p in range(4)]
    for p in planes:
        for line in range(8):
            for c in range(72, 80):
                p[(line * 80 + c) >> 1] = 0
    return planes


def item(key, title, acc):
    """A menu item: " K title" and the accelerator at the right (9 cells with a space after it)."""
    return ' %s %-20s%8s ' % (key, title, acc)


def settle(emu):
    idle(emu)
    emu.run(20)
    idle(emu)


def closing(emu):
    """Windows over the browser closed: the screen as before; the network module back without br_repaint."""
    settle(emu)
    before = vram(emu)
    for name, keys in (('info', ['@I']), ('help', ['@H']), ('menus', ['F1', 'RIGHT', 'RIGHT', 'F1']), ('mounts', ['@U']),
                       ('reboot dialog (ALPHA+R)', ['@R'])):
        for k in keys:
            if k.startswith('@'):
                alt(emu, k[1])          # ALPHA+letter: a command
            else:
                press(emu, k)
        press(emu, 'BREAK')
        settle(emu)
        check('closed %s: the screen as before' % name, vram(emu) == before)
    alt(emu, 'N')
    bp = emu.call('bp_add', {'addr': SYM['br_repaint']})['id']
    emu.call('input_press_key', {'key': 'BREAK'})
    r = emu.run(3)
    emu.call('input_release_key', {'key': 'BREAK'})
    if r.get('stopped_by') != 'breakpoint':
        r = emu.run(40)
    emu.call('bp_remove', {'id': bp})
    check('network module closed: the browser not drawn whole again', r.get('stopped_by') != 'breakpoint',
          str(r.get('stopped_by')))
    settle(emu)
    check('network module closed: the screen as before', vram(emu) == before)


def main():
    umx = open(os.path.join(ROOT, 'build', 'mod', 'info.umx'), 'rb').read()
    bad = b'XXX' + umx[3:]
    needs = bytearray(umx)
    needs[0x0E] = 0x02                      # CAP_REV2: not on fw 0.26
    needs[0x10:0x28] = b'Needs rev 2'.ljust(24, b'\0')
    needs[6] = ord('Z')
    extra = {'unicard/umgr/bad.umx': bad, 'unicard/umgr/needs.umx': bytes(needs), 'GAMES/game.mzf': mzf(),
             'GAMES/readme.txt': b'hello'}
    with Emu(unicard_sd=fresh_sd(extra=extra)) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        caps = emu.word(SYM['uc_caps'])     # the modules the card can run (header +0Eh: CAP_* they need)
        n = 0
        for f in os.listdir(os.path.join(ROOT, 'build', 'mod')):
            if f.endswith('.umx'):
                h = open(os.path.join(ROOT, 'build', 'mod', f), 'rb').read(16)
                n += not (h[14] | h[15] << 8) & ~caps
        check('modules of the build in the table (bad, needs and those for other cards left out)',
              emu.byte(SYM['mod_count']) == n, '%d of %d' % (emu.byte(SYM['mod_count']), n))
        # F1: Help menu with its modules (Reboot only on the menu line; the development tools diag and busload in no
        # menu, the author 2026-12-01: only their keys)
        press(emu, 'F1')
        text, attrs = screen(emu, SYM)
        check('F1: Help menu', find(text, ' H Keys') and find(text, ' I Information')
              and not find(text, 'Diagnostics') and not find(text, 'Bus load') and not find(text, ' R Reboot'),
              repr([l for l in text if 'Reboot' in l or 'Diag' in l or 'Bus' in l]))
        check('F1: the accelerators at the right', find(text, item('I', 'Information', 'SHIFT+I'))
              and find(text, item('H', 'Keys', 'SHIFT+H')), repr([l for l in text if 'SHIFT' in l]))
        check('F1: first item selected', 'r' * 10 in attrs[4], attrs[4])
        row = [i for i, l in enumerate(text) if ' I Information' in l][0]
        col = text[row].index(' I Information') + 1
        k0 = text[4].index('║') + 2         # the key of the first (selected) item
        check('F1: the keys reverse, on the selected item normal (the bar)', attrs[row][col] == 'r'
              and attrs[row][col + 2] == 'n' and attrs[4][k0] == 'n' and attrs[4][k0 + 2] == 'r',
              repr((attrs[row][col - 1:col + 4], attrs[4][k0 - 1:k0 + 4])))
        press(emu, 'RIGHT')
        text, _ = screen(emu, SYM)
        check('RIGHT: Apps menu, without apps.cfg empty and where they come from',
              find(text, '(empty) /unicard/umgr/apps.cfg'), repr([l for l in text if 'empty' in l]))
        press(emu, 'RIGHT')
        text, _ = screen(emu, SYM)
        rows = {k: [i for i, l in enumerate(text) if k in l] for k in
                (' S Sort', ' F File manager', ' B Terminal', ' U Mounted', ' C Card settings', ' T Date and time')}
        check('RIGHT: Tools menu, the sort first (SHIFT+S), then File, Disk, Setup',
              find(text, item('S', 'Sort: next order', 'SHIFT+S')) and all(rows.values())
              and rows[' S Sort'][0] < rows[' F File manager'][0] < rows[' U Mounted'][0] < rows[' C Card settings'][0]
              and not find(text, ' V View') and not find(text, ' E Edit') and not find(text, ' Q QD'),
              repr([l for l in text if '║ ' in l]))
        press(emu, 'RIGHT')
        check('RIGHT: Help again', find(screen(emu, SYM)[0], ' H Keys'))
        press(emu, 'LEFT')
        check('LEFT: Tools', find(screen(emu, SYM)[0], ' S Sort'))
        press(emu, 'F2')
        check('F2 in a menu: Apps', find(screen(emu, SYM)[0], '(empty) /unicard/umgr/apps.cfg'))
        press(emu, 'BREAK')
        check('ESC closes', not find(screen(emu, SYM)[0], '(empty)'))
        press(emu, 'F1')
        press(emu, 'D')
        check('Help, D: nothing (the diagnostics in no menu)', not find(screen(emu, SYM)[0], 'Display: '))
        press(emu, 'BREAK')
        check('ESC: back in the browser', screen(emu, SYM)[0][24].startswith('Path: /'))
        press(emu, 'F1')
        press(emu, 'H')
        text, _ = screen(emu, SYM)
        check('help: the keys of the core and of the modules', find(text, 'U  Mounted images')
              and find(text, 'SHIFT+CR, INST     what to do with the entry')
              and find(text, 'F  File manager') and not find(text, 'CTRL+D')
              and not find(text, 'Dump'), 
              repr([l for l in text if '  ' in l][:20]))
        press(emu, 'BREAK')
        press(emu, 'F1')
        press(emu, 'I')
        check('letter in a menu runs the item', find(screen(emu, SYM)[0], 'Unicard Manager ' + VERSION))
        check('Info: the credits', find(screen(emu, SYM)[0], 'Based on the work of Michal Hucik (ORDOZ), nobomi and Mikes'))
        press(emu, 'BREAK')
        # V on an MZF file: the module view hands it to prog, an MZF with one record shows its information (the
        # author 2026-12-02: "MZF ať zobrazí informace o daném souboru"; an MZT the list of its records, run_run)
        press(emu, 'CR')                # GAMES (first directory)
        press(emu, 'DOWN')              # game.mzf
        alt(emu, 'V')
        text, attrs = screen(emu, SYM)
        check('V on an MZF: its information (prog)', text[0].startswith('Program file /GAMES/game.mzf')
              and text[1].startswith('File:    /GAMES/game.mzf'), repr(text[:2]))
        check('V: the Sharp name converted, the bar on it', text[2].rstrip() == 'Name:    TESTe'
              and attrs[2][:14] == 'r' * 14, repr(text[2]) + repr(attrs[2][:16]))
        check('V: type, size, addresses', text[3].rstrip() == 'Type:    01h OBJ'
              and text[4].rstrip() == 'Size:    4660 bytes (1234h)'
              and text[5].rstrip() == 'Load:    2000h   End: 3233h   Exec: 2003h', repr(text[3:6]))
        check('V: the header in hex', text[7].rstrip() == 'The header (128 bytes):'
              and text[8].startswith('00: 01 54 45 53 54 92 8F 0D') and text[15].startswith('70: '), repr(text[7:9]))
        press(emu, 'CR')
        check('V: CR asks to run it', find(screen(emu, SYM)[0], 'Run TESTe?'))
        press(emu, 'N')
        check('V: N back on the page', screen(emu, SYM)[0][0].startswith('Program file /GAMES/game.mzf'))
        press(emu, 'BREAK')
        text, _ = screen(emu, SYM)
        check('back in the browser', text[24].startswith('Path: /GAMES') and not find(text, 'Program file'))
        # from the Tools menu: DOWN to the module, CR
        press(emu, 'F5')
        text = screen(emu, SYM)[0]
        first = [i for i, l in enumerate(text) if ' S Sort' in l][0]
        for _ in range([i for i, l in enumerate(text) if ' I Information' in l or ' F File manager' in l][0] - first):
            press(emu, 'DOWN')
        press(emu, 'CR')
        check('menu item runs the module', screen(emu, SYM)[0][0].startswith(' File manager'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'F5', shift=True)    # F10: back
        idle(emu)
        # CR on a TXT: the module with this extension (view)
        press(emu, 'DOWN')              # readme.txt
        press(emu, 'CR')
        check('CR on TXT opens the viewer', find(screen(emu, SYM)[0], '/GAMES/readme.txt   TEXT'))
        press(emu, 'BREAK')
        press(emu, 'F3')
        check('F3: the viewer', find(screen(emu, SYM)[0], '/GAMES/readme.txt   TEXT'))
        press(emu, 'BREAK')
        press(emu, 'F5')
        text, _ = screen(emu, SYM)
        check('F5: Tools with the setting modules', find(text, ' C Card settings') and find(text, ' N Network and FTP')
              and find(text, ' T Date and time'))
        press(emu, 'BREAK')
        press(emu, 'F1', shift=True)    # F6: the file manager
        check('SHIFT+F1 = F6: the file manager', screen(emu, SYM)[0][0].startswith(' File manager'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'F5', shift=True)    # F10 of the file manager: back to the browser (in GAMES)
        idle(emu)
        check('F10: back in the browser in GAMES', screen(emu, SYM)[0][24].startswith('Path: /GAMES'),
              repr(screen(emu, SYM)[0][24]))
        closing(emu)
        # CTRL+D in the browser: the diagnostic screen, ESC back to the same directory
        emu.call('input_press_key', {'key': 'CTRL'})
        press(emu, 'D')
        emu.call('input_release_key', {'key': 'CTRL'})
        check('CTRL+D: the diagnostic screen', find(screen(emu, SYM)[0], 'Display: '))
        press(emu, 'BREAK')
        check('ESC: back in the same directory', screen(emu, SYM)[0][24].startswith('Path: /GAMES'))
        check('core still running', emu.byte(SYM['core_state']) == 1)
    finish()


if __name__ == '__main__':
    main()
