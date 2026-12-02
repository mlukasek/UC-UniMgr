"""The volume ftp: (the FTP client of the mk3b firmware 0.38, docs/api.md 4.10) with the own emulator build, twice:
- the folder of MZ800EMU_UNICARD_FTP (each subfolder is one server) instead of FTP servers;
- real FTP: the emulator reads /unicard/ftp.cfg of the SD card as the card does and talks to tools/ftpsrv.py on
  this computer (a server pc, and bad with a wrong password).

Checked: CAP_FTP; "ftp:" in the root after "cloud:" (LISTVOL); ftp:/ lists the servers; a server's directory; the
viewer on a file there (downloaded first, once); the file manager: a download from ftp: (its size checked against the
listing), an upload to it (COPY to ftp:), F7 a new directory and F8 delete on the server (the card does them in the
background: the manager waits for them); the overwrite question for an upload (STAT on ftp:: a fresh listing of the
server's directory), N keeps the server's file; F6 moves a file to the server and back and a directory to it (the
source deleted after the copy), N to overwrite keeps the source with a message, a broken upload (the real server
keeps a byte less of short.txt) is deleted there and the source stays; a refused login: "FTP: the server refused the login." and back on
"ftp:"; without the folder and ftp.cfg no "ftp:". The release 2.0.7 has no ftp:.

    python tests/emu/run_ftp.py      (after build.cmd)
"""
import os
import shutil
import socket
import subprocess
import sys
import time

from common import DEV_EMU, ROOT, SYM, Emu, alt, check, finish, fresh_sd, idle, press, screen, start, type_text
from run_fileman import goto, info, names, path, shift_f

TBF_NOFX = 2
README = b'Hello from the FTP server\r\nsecond line\r\n'
UP = b'uploaded by the MZ-800\r\n'
MV = b'moved to the server and back\r\n'
A = b'a file in a moved directory\r\n'
KEEP = b'kept on the SD card\r\n'
SKEEP = b'kept on the server\r\n'
SHORT = b'the server keeps a byte less of this\r\n'
SD_FILES = {'up.txt': UP, 'mv.txt': MV, 'mdir/a.txt': A, 'keep.txt': KEEP, 'short.txt': SHORT}
TAG = os.environ.get('UC_TEST_TAG', '')


def server_dir(name):
    d = os.path.join(ROOT, 'work', name + ('-' + TAG if TAG else ''))
    if os.path.isdir(d):
        shutil.rmtree(d)
    return d


def fill(d):
    for rel, data in {'readme.txt': README, 'sub/x.txt': b'x', 'keep.txt': SKEEP}.items():
        p = os.path.join(d, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f:
            f.write(data)


def cursor_name(emu):
    return screen(emu, SYM)[0][23][1:30].rstrip()


def text_has(text, s):
    return any(s in line for line in text)


def to(emu, name, limit=20):
    for _ in range(limit):
        if cursor_name(emu) == name:
            return True
        press(emu, 'DOWN')
    return False


def wait_for(emu, cond, frames=600, secs=20):
    """Until cond: at least frames emulated frames and, for a real server (its own process, slow when the tests
    run side by side), secs seconds."""
    t0 = time.time()
    n = 0
    while not cond():
        if n >= frames and time.time() - t0 > secs:
            return False
        emu.run(10)
        n += 10
    return True


def settle(emu):
    """No window of the card's background work (the titles FTP, Cloud, Copy) for 15 frames (the core shows its window
    from the 10th frame of a wait, src/core/cloud.asm bg_wait): the manager takes keys again."""
    def busy():
        return any(('═ FTP ═' in l) or ('═ Cloud ═' in l) or ('═ Copy ═' in l) for l in screen(emu, SYM)[0])
    t0 = time.time()
    while time.time() - t0 < 60:
        wait_for(emu, lambda: not busy())
        emu.run(15)
        if not busy():
            break
    idle(emu)


def wait_file(emu, p, data):
    return wait_for(emu, lambda: os.path.exists(p) and open(p, 'rb').read() == data)


def scenario(emu, p, sd, server, host, servers, short=False):
    """The browser and the file manager on the server (host: its folder on this computer). short: the server keeps a
    byte less of short.txt (ftpsrv.py --short)."""
    check(p + 'root: cloud: first', cursor_name(emu) == 'cloud:', cursor_name(emu))
    press(emu, 'DOWN')
    check(p + 'root: then ftp:', cursor_name(emu) == 'ftp:', cursor_name(emu))
    press(emu, 'CR')
    emu.run(10)
    text = screen(emu, SYM)[0]
    check(p + 'ftp:/ the servers', text[24].startswith('Path: ftp:/') and all(text_has(text, s) for s in servers),
          repr(text[24]))
    check(p + server, to(emu, server))
    press(emu, 'CR')
    wait_for(emu, lambda: screen(emu, SYM)[0][24].startswith('Path: ftp:/' + server))
    idle(emu)
    text = screen(emu, SYM)[0]
    check(p + 'the server listed', text[24].startswith('Path: ftp:/' + server) and text_has(text, 'readme.txt')
          and text_has(text, 'sub'), repr(text[24]))
    check(p + 'readme.txt', to(emu, 'readme.txt'))
    alt(emu, 'V')
    wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'Hello from the FTP server'))
    text = screen(emu, SYM)[0]
    check(p + 'the viewer on a file of the server', text_has(text, 'Hello from the FTP server'), repr(text[:3]))
    press(emu, 'ESC')
    wait_for(emu, lambda: screen(emu, SYM)[0][24].startswith('Path: ftp:/' + server))
    idle(emu)
    alt(emu, 'F')
    wait_for(emu, lambda: info(emu) == 'readme.txt')
    settle(emu)
    check(p + 'the left panel on the server', path(emu, 0) == 'ftp:/' + server and info(emu) == 'readme.txt',
          repr((path(emu, 0), info(emu))))
    press(emu, 'F5')
    press(emu, 'CR')
    check(p + 'download: the file on the SD card', wait_file(emu, os.path.join(sd, 'readme.txt'), README))
    settle(emu)
    check(p + 'download: no message (the size as listed)', not text_has(screen(emu, SYM)[0], 'broken'))
    press(emu, 'TAB')
    check(p + 'up.txt on the SD card', goto(emu, 'up.txt'))
    press(emu, 'F5')
    text = screen(emu, SYM)[0]
    check(p + 'upload: ftp:/%s/up.txt offered' % server, text_has(text, 'ftp:/%s/up.txt' % server),
          repr([l for l in text if 'up.txt' in l]))
    press(emu, 'CR')
    check(p + 'upload: the file on the server', wait_file(emu, os.path.join(host, 'up.txt'), UP))
    settle(emu)
    press(emu, 'TAB')
    wait_for(emu, lambda: 'up.txt' in names(emu, 0))
    settle(emu)
    check(p + 'upload: the left panel shows it', 'up.txt' in names(emu, 0), repr(names(emu, 0)))
    # the overwrite question on ftp: (STAT: a fresh listing of the server's directory); N keeps the server's file
    with open(os.path.join(host, 'up.txt'), 'wb') as f:
        f.write(SKEEP)
    press(emu, 'TAB')
    settle(emu)
    check(p + 'up.txt on the SD card again', goto(emu, 'up.txt'))
    press(emu, 'F5')
    press(emu, 'CR')
    wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'Overwrite it?'))
    check(p + 'upload again: the question', text_has(screen(emu, SYM)[0], 'up.txt exists. Overwrite it?'),
          repr(screen(emu, SYM)[0][8:16]))
    press(emu, 'N')
    settle(emu)
    check(p + 'upload again, N: the server keeps its file', open(os.path.join(host, 'up.txt'), 'rb').read() == SKEEP)
    press(emu, 'TAB')
    settle(emu)
    shift_f(emu, 7)
    type_text(emu, 'newdir')
    press(emu, 'CR')
    wait_for(emu, lambda: os.path.isdir(os.path.join(host, 'newdir')))
    wait_for(emu, lambda: 'newdir' in names(emu, 0))
    settle(emu)
    check(p + 'F7: a directory on the server', os.path.isdir(os.path.join(host, 'newdir')), repr(os.listdir(host)))
    check(p + 'F7: no error', not text_has(screen(emu, SYM)[0], 'Cannot'), repr(screen(emu, SYM)[0][10:14]))
    check(p + 'up.txt in the left panel', goto(emu, 'up.txt'))
    shift_f(emu, 8)
    check(p + 'F8: the question', text_has(screen(emu, SYM)[0], 'Delete up.txt?'))
    press(emu, 'Y')
    wait_for(emu, lambda: not os.path.exists(os.path.join(host, 'up.txt')))
    wait_for(emu, lambda: 'up.txt' not in names(emu, 0))
    settle(emu)
    check(p + 'F8: deleted on the server', not os.path.exists(os.path.join(host, 'up.txt')))
    check(p + 'F8: no error', not text_has(screen(emu, SYM)[0], 'Cannot'))
    # F6: the move between the SD card and ftp: (a copy, its size checked, the source deleted)
    press(emu, 'TAB')
    settle(emu)
    check(p + 'mv.txt on the SD card', goto(emu, 'mv.txt'))
    shift_f(emu, 6)
    check(p + 'F6: ftp:/%s/mv.txt offered' % server, text_has(screen(emu, SYM)[0], 'ftp:/%s/mv.txt' % server))
    press(emu, 'CR')
    check(p + 'F6 to ftp:: the file on the server', wait_file(emu, os.path.join(host, 'mv.txt'), MV))
    wait_for(emu, lambda: not os.path.exists(os.path.join(sd, 'mv.txt')))
    settle(emu)
    check(p + 'F6 to ftp:: gone from the SD card', not os.path.exists(os.path.join(sd, 'mv.txt')))
    check(p + 'F6 to ftp:: no message', not any(text_has(screen(emu, SYM)[0], t)
                                                for t in ('stays here', 'Cannot', 'broken')))
    press(emu, 'TAB')
    settle(emu)
    wait_for(emu, lambda: 'mv.txt' in names(emu, 0))
    check(p + 'mv.txt in the server panel', goto(emu, 'mv.txt'))
    shift_f(emu, 6)
    press(emu, 'CR')
    check(p + 'F6 from ftp:: the file on the SD card', wait_file(emu, os.path.join(sd, 'mv.txt'), MV))
    wait_for(emu, lambda: not os.path.exists(os.path.join(host, 'mv.txt')))
    settle(emu)
    check(p + 'F6 from ftp:: gone from the server', not os.path.exists(os.path.join(host, 'mv.txt')))
    press(emu, 'TAB')
    settle(emu)
    check(p + 'mdir on the SD card', goto(emu, 'mdir'))
    shift_f(emu, 6)
    press(emu, 'CR')
    wait_for(emu, lambda: not os.path.exists(os.path.join(sd, 'mdir')))
    settle(emu)
    a = os.path.join(host, 'mdir', 'a.txt')
    check(p + 'F6 a directory to ftp:', os.path.exists(a) and open(a, 'rb').read() == A
          and not os.path.exists(os.path.join(sd, 'mdir')), repr(os.listdir(host)))
    check(p + 'keep.txt on the SD card', goto(emu, 'keep.txt'))
    shift_f(emu, 6)
    press(emu, 'CR')
    wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'Overwrite it?'))
    press(emu, 'N')
    wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'stays here'))
    check(p + 'F6, N: the message', text_has(screen(emu, SYM)[0], 'keep.txt: not all copied, it stays here.'),
          repr(screen(emu, SYM)[0][8:16]))
    press(emu, 'CR')
    settle(emu)
    check(p + 'F6, N: both files kept', open(os.path.join(sd, 'keep.txt'), 'rb').read() == KEEP
          and open(os.path.join(host, 'keep.txt'), 'rb').read() == SKEEP)
    if short:                       # a broken upload: deleted on the server, the source stays
        check(p + 'short.txt on the SD card', goto(emu, 'short.txt'))
        shift_f(emu, 6)
        press(emu, 'CR')
        wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'broken'))
        check(p + 'F6, a broken upload: the message',
              text_has(screen(emu, SYM)[0], 'short.txt: a broken upload (another size on the server). Deleted there.'),
              repr(screen(emu, SYM)[0][8:16]))
        press(emu, 'CR')
        settle(emu)
        check(p + 'F6, a broken upload: the source stays, the server has none',
              open(os.path.join(sd, 'short.txt'), 'rb').read() == SHORT
              and not os.path.exists(os.path.join(host, 'short.txt')))
    press(emu, 'TAB')                   # the server's panel: the browser goes back there
    settle(emu)
    shift_f(emu, 10)
    wait_for(emu, lambda: screen(emu, SYM)[0][24].startswith('Path: ftp:/' + server))
    idle(emu)


def free_port():
    s = socket.socket()
    s.bind(('127.0.0.1', 0))
    port = s.getsockname()[1]
    s.close()
    return port


def main():
    if not DEV_EMU:
        with Emu(unicard_sd=fresh_sd('sd-test-ftp'), unicard_rev2=False) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            check('release: no ftp: in the root', not text_has(screen(emu, SYM)[0], 'ftp:'))
        finish()
    os.environ.pop('MZ800EMU_UNICARD_FTP', None)
    with Emu(unicard_sd=fresh_sd('sd-test-ftp'), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check('CAP_FTP (the UC flag 0200h)', emu.word(SYM['uc_caps']) & 0x80, '%04X' % emu.word(SYM['uc_caps']))
        check('no folder, no ftp.cfg: no ftp: in the root', not text_has(screen(emu, SYM)[0], 'ftp:'))

    # the folder instead of servers
    root = server_dir('ftp')
    fill(os.path.join(root, 'home'))
    os.makedirs(os.path.join(root, 'nas'))
    os.environ['MZ800EMU_UNICARD_FTP'] = root
    sd = fresh_sd('sd-test-ftp', extra=SD_FILES)
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        scenario(emu, 'folder: ', sd, 'home', os.path.join(root, 'home'), ('home', 'nas'))
    os.environ.pop('MZ800EMU_UNICARD_FTP', None)

    # real FTP: tools/ftpsrv.py, ftp.cfg on the SD card
    host = server_dir('ftp-real')
    fill(host)
    port = free_port()
    log = os.path.join(ROOT, 'work', 'ftp-real%s.log' % ('-' + TAG if TAG else ''))
    srv = subprocess.Popen([sys.executable, '-u', os.path.join(ROOT, 'tools', 'ftpsrv.py'), '--port', str(port),
                            '--dir', host, '--short', 'short.txt'], stdout=open(log, 'w'),
                           stderr=subprocess.STDOUT)
    try:
        t0 = time.time()
        while time.time() - t0 < 10:
            try:
                socket.create_connection(('127.0.0.1', port), timeout=1).close()
                break
            except OSError:
                time.sleep(0.2)
        cfg = ('[pc]\r\nHOST=127.0.0.1\r\nPORT=%d\r\nUSER=test\r\nPASS=test\r\n'
               '[bad]\r\nHOST=127.0.0.1\r\nPORT=%d\r\nUSER=test\r\nPASS=wrong\r\n' % (port, port)).encode()
        sd = fresh_sd('sd-test-ftp', extra=dict(SD_FILES, **{'unicard/ftp.cfg': cfg}))
        with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            scenario(emu, 'real: ', sd, 'pc', host, ('pc', 'bad'), short=True)
            retr = open(log).read().count('> RETR /readme.txt')
            check('real: readme.txt downloaded twice (the viewer once, the copy once)', retr == 2, str(retr))
            # a refused login: the reason, back on ftp:
            wait_for(emu, lambda: screen(emu, SYM)[0][24].startswith('Path: ftp:/pc'))
            idle(emu)
            press(emu, 'ESC')                   # (ftp:/pc -> ftp:/)
            wait_for(emu, lambda: screen(emu, SYM)[0][24].startswith('Path: ftp:/ '))
            idle(emu)
            press(emu, 'LEFT', shift=True)      # (the first entry: bad is above pc)
            check('real: bad', to(emu, 'bad'))
            press(emu, 'CR')
            wait_for(emu, lambda: text_has(screen(emu, SYM)[0], 'refused'))
            text = screen(emu, SYM)[0]
            check('real: a refused login: the reason', text_has(text, 'FTP: the server refused the login.'),
                  repr([l for l in text if 'FTP' in l]))
            press(emu, 'CR')
            idle(emu)
            check('real: back on ftp: in the root', cursor_name(emu) == 'ftp:'
                  and screen(emu, SYM)[0][24].startswith('Path: / '), repr(screen(emu, SYM)[0][24]))
    finally:
        srv.terminate()
        srv.wait()
    finish()


if __name__ == '__main__':
    main()
