"""Remote keys (UC API RKEY 9Ch, docs/api.md 4.9): the core takes the key codes the card got over the network in
kbd_poll, as if typed. The own build of the emulator fills the card's queue from the host file MZ800EMU_UNICARD_RKEY
(tools/emu/devemu.py); there: CAP_RKEY, a cursor key, CR into a directory, ESC back, the file read and deleted.
The release 2.0.7 has no RKEY: no CAP_RKEY (the core never sends 9Ch).
"""
import os

from common import skip_cloud, DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, screen, start

TBF_NOFX = 2
CAP_RKEY = 0x40
K_DOWN = 0x80 | 2
CR, ESC = 0x0D, 0x1B


def keys_file():
    tag = os.environ.get('UC_TEST_TAG', '')
    p = os.path.join(ROOT, 'work', 'rkey-' + tag + '.bin' if tag else 'rkey.bin')
    if os.path.exists(p):
        os.remove(p)
    return p


def send(emu, path, codes):
    """the codes to the card's queue (written whole: the emulator reads the file at once), then frames"""
    with open(path + '.tmp', 'wb') as f:
        f.write(bytes(codes))
    os.replace(path + '.tmp', path)
    emu.run(5 + 2 * len(codes))
    idle(emu)


def cursor_name(emu):
    """The name on row 23 (the entry under the cursor)."""
    return screen(emu, SYM)[0][23][1:30].rstrip()


def main():
    extra = {'AAA/a.txt': b'a', 'BBB/b.txt': b'b', 'CCC/c.txt': b'c'}
    if not DEV_EMU:
        with Emu(unicard_sd=fresh_sd('sd-test-rkey', extra), unicard_rev2=False) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            check('release: no CAP_RKEY', not emu.word(SYM['uc_caps']) & CAP_RKEY, '%04X' % emu.word(SYM['uc_caps']))
        finish()
    path = keys_file()
    os.environ['MZ800EMU_UNICARD_RKEY'] = path
    with Emu(unicard_sd=fresh_sd('sd-test-rkey', extra), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        caps = emu.word(SYM['uc_caps'])
        check('rev 2 with RKEY: CAP_RKEY', caps & CAP_RKEY, '%04X' % caps)
        skip_cloud(emu)
        first = cursor_name(emu)
        check('root: the cursor on AAA', first == 'AAA', repr(first))
        send(emu, path, [K_DOWN])
        check('remote DOWN: the cursor on BBB', cursor_name(emu) == 'BBB', repr(cursor_name(emu)))
        check('the keys file read and deleted', not os.path.exists(path))
        send(emu, path, [K_DOWN, CR])
        text = screen(emu, SYM)[0]
        check('remote DOWN, CR: in /CCC', text[24].startswith('Path: /CCC'), repr(text[24]))
        send(emu, path, [ESC])
        text = screen(emu, SYM)[0]
        check('remote ESC: back in the root', text[24].startswith('Path: /') and not text[24].startswith('Path: /CCC'),
              repr(text[24]))
    del os.environ['MZ800EMU_UNICARD_RKEY']
    finish()


if __name__ == '__main__':
    main()
