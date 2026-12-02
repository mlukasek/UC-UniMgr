"""The context menu of an entry (SHIFT+CR, INST; docs/ovladani-navrh.md part 4): at the entry, Open (what CR does),
for a file View, View as text, View as hex (the F3 module view), Edit (F4), the other modules for its extension (not
the viewers: View hands the file to them), then the other modules of the File group; a directory gets only Open and
those. V (ALPHA+V, F3): the best viewer of the file (the image contents for DSK and MZQ, the text for TXT).

    python tests/emu/run_ctx.py      (after build.cmd)
"""
from common import Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2


def mzf():
    head = bytes([1]) + b'GAME\r' + bytes(12) + (16).to_bytes(2, 'little') + (0x1200).to_bytes(2, 'little') \
        + (0x1200).to_bytes(2, 'little')
    return head + bytes(128 - len(head)) + bytes(16)


FILES = {
    'C/game.mzf': mzf(),
    'C/note.txt': b'hello\r\n',
    'C/q.mzq': b'Hello, not an image\r\n' * 4,
    'C/x.dsk': b'MV - CPX' + bytes(300),
    'C/SUB/a.txt': b'a\r\n',
}


def cur(emu):
    return screen(emu, SYM)[0][23][1:20].rstrip()


def items(emu):
    """The context menu's items: (row, letter, title, accelerator)."""
    out = []
    for r, l in enumerate(screen(emu, SYM)[0]):
        i = l.find('║ ')
        if i >= 0 and l.find('║', i + 1) == i + 33:
            body = l[i + 1:i + 33]
            out.append((r, body[1], body[3:23].rstrip(), body[23:].strip()))
    return out


def ctx(emu, key='SCR'):
    if key == 'SCR':
        press(emu, 'CR', shift=True)
    else:
        press(emu, 'INSERT')
    return items(emu)


def main():
    with Emu(unicard_sd=fresh_sd('sd-test-ctx', extra=FILES)) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'CR')                        # C
        check('in C', screen(emu, SYM)[0][24].startswith('Path: /C'), repr(screen(emu, SYM)[0][24]))
        before = screen(emu, SYM)[0]
        press(emu, 'DOWN')                      # SUB
        check('SUB selected', cur(emu) == 'SUB', cur(emu))
        it = ctx(emu)
        names = [t for _, _, t, _ in it]
        check('SHIFT+CR on a directory: Open first, no View, Edit, extension modules', names[:1] == ['Open']
              and 'File manager' in names and 'QD image contents' not in names and 'View' not in names
              and 'Edit text' not in names, repr(it))
        check('the window under the entry (row 5: the frame on 6, Open on 7)', it and it[0][0] == 7, repr(it[:1]))
        press(emu, 'LEFT')
        check('LEFT: the context menu stays', [t for _, _, t, _ in items(emu)] == names)
        press(emu, 'CR')                        # Open: into SUB
        check('Open: into SUB', screen(emu, SYM)[0][24].startswith('Path: /C/SUB'), repr(screen(emu, SYM)[0][24]))
        press(emu, 'BREAK')
        press(emu, 'DOWN')                      # game.mzf
        check('game.mzf selected', cur(emu) == 'game.mzf', cur(emu))
        it = ctx(emu, 'INST')
        names = [t for _, _, t, _ in it]
        check('INST on an MZF: Open, View, as text, as hex, Edit, then the File group (the program viewer in View)',
              names[:5] == ['Open', 'View', 'View as text', 'View as hex', 'Edit text']
              and 'File manager' in names and 'Program file' not in names and 'Disk image contents' not in names,
              repr(names))
        check('the accelerators', ('F', 'File manager', 'SHIFT+F') in [x[1:] for x in it]
              and ('O', 'Open', '') == it[0][1:] and ('V', 'View', 'SHIFT+V') == it[1][1:]
              and ('T', 'View as text', '') == it[2][1:] and ('X', 'View as hex', '') == it[3][1:], repr(it[:4]))
        press(emu, 'V')
        check('View on an MZF: the program viewer', screen(emu, SYM)[0][0].startswith('Program file /C/game.mzf'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'BREAK')
        press(emu, 'DOWN')
        press(emu, 'DOWN')                      # q.mzq
        it = ctx(emu)
        names = [t for _, _, t, _ in it]
        check('SHIFT+CR on an MZQ: View for the QD contents, the viewer not listed',
              names[:5] == ['Open', 'View', 'View as text', 'View as hex', 'Edit text']
              and 'QD image contents' not in names, repr(it))
        press(emu, 'V')
        check('View on an MZQ: the QD module', any('Not an MZQ image' in l for l in screen(emu, SYM)[0]))
        press(emu, 'BREAK')
        idle(emu)
        after = screen(emu, SYM)[0]
        check('ESC: closed, the list as before', after[4:22] == before[4:22])
        # V: the best viewer of the file
        alt(emu, 'V')
        check('ALPHA+V on an MZQ: the QD module', any('Not an MZQ image' in l for l in screen(emu, SYM)[0]))
        press(emu, 'BREAK')
        press(emu, 'DOWN')                      # x.dsk
        press(emu, 'F3')
        check('F3 on a DSK: the DSK module', any('Not a DSK image' in l for l in screen(emu, SYM)[0]))
        press(emu, 'BREAK')
        press(emu, 'UP')
        press(emu, 'UP')                        # note.txt
        check('note.txt selected', cur(emu) == 'note.txt', cur(emu))
        alt(emu, 'V')
        text = screen(emu, SYM)[0]
        check('ALPHA+V on a TXT: the text', '/C/note.txt' in text[0] and 'TEXT' in text[0]
              and text[1].startswith('hello'), repr(text[:2]))
        press(emu, 'TAB')
        check('TAB: hex', 'HEX' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'TAB')
        check('TAB: text again (no special viewer)', 'TEXT' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'BREAK')
        idle(emu)
        ctx(emu)
        press(emu, 'X')
        check('View as hex on a TXT', 'HEX' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'BREAK')
        idle(emu)
        press(emu, 'UP')                        # game.mzf: the program viewer, TAB text, hex, back to it
        press(emu, 'F3')
        check('F3 on an MZF: the program viewer', screen(emu, SYM)[0][0].startswith('Program file /C/game.mzf'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'TAB')
        press(emu, 'TAB')
        check('TAB TAB: hex', 'HEX' in screen(emu, SYM)[0][0], repr(screen(emu, SYM)[0][0]))
        press(emu, 'TAB')
        check('TAB: the program viewer again', screen(emu, SYM)[0][0].startswith('Program file /C/game.mzf'),
              repr(screen(emu, SYM)[0][0]))
        press(emu, 'BREAK')
    finish()


if __name__ == '__main__':
    main()
