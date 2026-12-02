"""The module ftpcfg (SHIFT+P, Setup menu: FTP servers): the servers of the volume ftp: in /unicard/ftp.cfg.

Own emulator build (the card has ftp:, CAP_FTP): no ftp.cfg, no "ftp:" in the root; INST adds a server through the
form, the file is written at once ([name], HOST, PORT, USER, PASS; empty USER and PASS left out) and "ftp:" is in
the root after ESC (MF_DIRAREA: the core reads the directory again); wrong values are refused (a duplicate name,
an empty host, a port over 65535); CR edits a server; F8 deletes one after a question (DEL, the backspace, does
not); a file written by hand:
the lines before the first section kept, keys in any case and with spaces, other keys and a section with '/' in
its name dropped. The release 2.0.7 (fw 0.26, no ftp:) does not list the module.

    python tests/emu/run_ftpcfg.py      (after build.cmd)
"""
import os

from common import DEV_EMU, SYM, Emu, alt, check, finish, fresh_sd, idle, press, screen, start, type_text
from run_fileman import shift_f

TBF_NOFX = 2
HEAD = b'# The servers of the volume ftp: (ftp:/name/...), Unicard Manager: Setup, FTP servers.\r\n\r\n'
HAND = (b'# my servers\r\n; second line\r\n\r\n[ pc ]\r\nhost = 10.0.0.1 \r\nPort=2121\r\nuser=me\r\npass=pw\r\n'
        b'DIR=/x\r\n# a comment\r\n[bad/name]\r\nHOST=1.1.1.1\r\n')


def find(text, s):
    return any(s in line for line in text)


def cfg(sd):
    p = os.path.join(sd, 'unicard', 'ftp.cfg')
    return open(p, 'rb').read() if os.path.exists(p) else None


def field(emu, value, downs=0):
    """DOWN downs times, CR on the field, its text away, value typed, CR."""
    for _ in range(downs):
        press(emu, 'DOWN')
    press(emu, 'CR')
    for _ in range(70):
        press(emu, 'DEL')
    type_text(emu, value)
    press(emu, 'CR')


def server(emu, name, host, port=None, user=None, pw=None):
    """The open form: the values (None: left as they are; the bar on the first field), SHIFT+S."""
    field(emu, name)
    field(emu, host, 1)
    if port is not None:
        field(emu, port, 1)
    else:
        press(emu, 'DOWN')
    if user is not None:
        field(emu, user, 1)
    else:
        press(emu, 'DOWN')
    if pw is not None:
        field(emu, pw, 1)
    alt(emu, 'S')
    emu.run(10)


def list_names(emu):
    text = screen(emu, SYM)[0]
    rows = [i for i, l in enumerate(text) if 'Name              Host' in l]
    if not rows:
        return None
    out = []
    for l in text[rows[0] + 1:]:
        cell = l[6:22].strip()
        if not cell or cell.startswith('═') or 'CR edit' in l:
            break
        out.append(cell)
    return out


def main():
    if not DEV_EMU:
        with Emu(unicard_sd=fresh_sd('sd-test-ftpcfg'), unicard_rev2=False) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            alt(emu, 'P')
            check('release: no module FTP servers (no CAP_FTP)', not find(screen(emu, SYM)[0], 'FTP servers'))
        finish()
    os.environ.pop('MZ800EMU_UNICARD_FTP', None)
    sd = fresh_sd('sd-test-ftpcfg')
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check('no ftp.cfg: no ftp: in the root', not find(screen(emu, SYM)[0], 'ftp:'))
        alt(emu, 'P')
        text = screen(emu, SYM)[0]
        check('the list window', find(text, 'FTP servers (/unicard/ftp.cfg)') and find(text, 'No servers yet'),
              repr(text[8:16]))
        press(emu, 'INS')
        text = screen(emu, SYM)[0]
        check('INST: the form', find(text, 'New FTP server') and find(text, 'Port                  21'),
              repr([l for l in text if 'Port' in l]))
        server(emu, 'home', '192.168.1.10', user='martin', pw='secret')
        check('saved: the file', cfg(sd) == HEAD + b'[home]\r\nHOST=192.168.1.10\r\nPORT=21\r\nUSER=martin\r\n'
              b'PASS=secret\r\n\r\n', repr(cfg(sd)))
        text = screen(emu, SYM)[0]
        check('the list: home', list_names(emu) == ['home'] and find(text, '192.168.1.10')
              and find(text, 'martin'), repr(text[8:16]))
        shift_f(emu, 7)                 # (F7 = INST)
        server(emu, 'nas', 'nas.local', port='2121')
        check('the second one: no USER, PASS', cfg(sd).endswith(b'[nas]\r\nHOST=nas.local\r\nPORT=2121\r\n\r\n'),
              repr(cfg(sd)))
        check('the list: home, nas', list_names(emu) == ['home', 'nas'] and find(screen(emu, SYM)[0], 'anonymous'),
              repr(list_names(emu)))
        good = cfg(sd)
        # wrong values: a duplicate name (any case), no host, the port
        press(emu, 'INS')
        server(emu, 'HOME', 'x')
        check('a duplicate name refused', find(screen(emu, SYM)[0], 'A server of this name is already there.'))
        press(emu, 'CR')
        field(emu, 'pc')
        field(emu, '', 1)
        alt(emu, 'S')
        check('an empty host refused', find(screen(emu, SYM)[0], 'The host: a name or an IP address'))
        press(emu, 'CR')
        field(emu, 'pc.local', 1)
        field(emu, '70000', 1)
        alt(emu, 'S')
        check('the port refused', find(screen(emu, SYM)[0], 'The port: a number 1-65535.'))
        press(emu, 'CR')
        press(emu, 'ESC')
        check('ESC: nothing written', cfg(sd) == good)
        check('ESC: the list stays', list_names(emu) == ['home', 'nas'], repr(list_names(emu)))
        # CR edits nas (the bar on the last added one): a user
        press(emu, 'CR')
        check('CR: the form of nas', find(screen(emu, SYM)[0], 'nas.local'))
        server(emu, 'nas', 'nas.local', user='bob')
        check('edited: USER of nas', cfg(sd).endswith(b'[nas]\r\nHOST=nas.local\r\nPORT=2121\r\nUSER=bob\r\n\r\n'),
              repr(cfg(sd)))
        # F8 on home (UP)
        press(emu, 'UP')
        press(emu, 'DEL')
        check('DEL (the backspace) does not delete', not find(screen(emu, SYM)[0], 'Delete the server'))
        shift_f(emu, 8)
        check('F8: the question', find(screen(emu, SYM)[0], 'Delete the server home?'))
        press(emu, 'N')
        check('N: kept', list_names(emu) == ['home', 'nas'])
        shift_f(emu, 8)
        press(emu, 'Y')
        check('Y: deleted', cfg(sd) == HEAD + b'[nas]\r\nHOST=nas.local\r\nPORT=2121\r\nUSER=bob\r\n\r\n',
              repr(cfg(sd)))
        check('the list: nas', list_names(emu) == ['nas'], repr(list_names(emu)))
        press(emu, 'ESC')
        emu.run(20)
        idle(emu)
        check('ESC: ftp: in the root (the directory read again)', find(screen(emu, SYM)[0], 'ftp:'))

    # a file written by hand
    sd = fresh_sd('sd-test-ftpcfg', extra={'unicard/ftp.cfg': HAND})
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        alt(emu, 'P')
        text = screen(emu, SYM)[0]
        check('by hand: pc (trimmed, any case), not bad/name', list_names(emu) == ['pc'] and find(text, '10.0.0.1')
              and find(text, '2121') and find(text, ' me '), repr(text[8:16]))
        press(emu, 'INS')
        server(emu, 'x', 'h')
        check('by hand: the lines before the first section kept, the rest anew',
              cfg(sd) == b'# my servers\r\n; second line\r\n\r\n[pc]\r\nHOST=10.0.0.1\r\nPORT=2121\r\nUSER=me\r\n'
              b'PASS=pw\r\n\r\n[x]\r\nHOST=h\r\nPORT=21\r\n\r\n', repr(cfg(sd)))
        press(emu, 'ESC')
    finish()


if __name__ == '__main__':
    main()
