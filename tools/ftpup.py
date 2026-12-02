"""Upload to the Unicard over its FTP server (docs/vyvoj.md, "Nahrání na kartu přes FTP").

    python tools/ftpup.py --list [path]          list a folder of the card
    python tools/ftpup.py --mgr                  the manager: build/sd/unicard/umgr800.mzf and umgr/*.umx
    python tools/ftpup.py --fw FILE.app          the firmware as /unicard.app; an /unicard.app there first becomes
                                                 /unicard.<its version> (UNICARD_0.32 in its header: unicard.032),
                                                 so the previous firmware stays at hand (the author 2026-11-14)
    python tools/ftpup.py --get path [local]     download a file
    python tools/ftpup.py --put FILE path        upload a file (build/uctest.mzf /MZF/uctest.mzf)

The card: UNICARD_FTP_HOST (default 192.168.1.111), user UNICARD_FTP_USER (default unicard), the password in
%USERPROFILE%\\.ssh\\unicard-ftp.pass (never printed). A new unicard.app is flashed at the next power-on of the
Sharp (the card restarts by itself afterwards).
"""
import argparse
import ftplib
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
HOST = os.environ.get('UNICARD_FTP_HOST', '192.168.1.111')
USER = os.environ.get('UNICARD_FTP_USER', 'unicard')
PASS_FILE = os.path.join(os.path.expanduser('~'), '.ssh', 'unicard-ftp.pass')


def connect():
    pw = open(PASS_FILE, encoding='utf-8').read().strip() if os.path.exists(PASS_FILE) else ''
    f = ftplib.FTP()
    f.connect(HOST, 21, timeout=20)
    f.login(USER, pw)
    return f


def _type_i(f):
    """TYPE I when the server knows it (the ftpd of the mk3b answers TYPE A with 502)."""
    try:
        f.voidcmd('TYPE I')
    except ftplib.error_perm:
        pass


def _recv(f, cmd):
    """The data of cmd (LIST, NLST, RETR) without TYPE A."""
    _type_i(f)
    out = bytearray()
    with f.transfercmd(cmd) as conn:
        while True:
            d = conn.recv(8192)
            if not d:
                break
            out += d
    f.voidresp()
    return bytes(out)


def _cwd(f, folder):
    """CWD one level at a time (the ftpd of the mk3b: CWD /a/b goes wrong, LIST and NLST ignore a path, and CWD /
    in the root breaks the next LIST)."""
    if f.pwd() != '/':
        f.cwd('/')
    for part in folder.strip('/').split('/'):
        if part:
            f.cwd(part)


def _cd(f, path):
    """CWD to the folder of path. Out: its last part."""
    folder, name = os.path.split(path.rstrip('/') or '/')
    _cwd(f, folder or '/')
    return name


def listing(f, path):
    _cwd(f, path or '/')
    return _recv(f, 'LIST').decode('latin-1').splitlines()


def names(f, path):
    """The names in the folder path (from LIST: the last field)."""
    return [ln.split(None, 8)[-1] for ln in listing(f, path) if len(ln.split(None, 8)) == 9]


def put(f, local, remote):
    name = _cd(f, remote)
    _type_i(f)
    with open(local, 'rb') as fh, f.transfercmd('STOR ' + name) as conn:
        while True:
            d = fh.read(8192)
            if not d:
                break
            conn.sendall(d)
    f.voidresp()
    print('ftpup: %s -> %s (%d B)' % (os.path.relpath(local, ROOT), remote, os.path.getsize(local)))


def fw_version(data):
    """'032' from the header 'UNICARD_0.32' of a unicard.app, None when it is not one."""
    head = data[:16]
    if not head.startswith(b'UNICARD_'):
        return None
    v = head[8:12].decode('ascii', 'replace')
    return v.replace('.', '') if len(v) == 4 and v[1] == '.' else None


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--list', nargs='?', const='/', metavar='PATH')
    ap.add_argument('--mgr', action='store_true')
    ap.add_argument('--fw', metavar='FILE')
    ap.add_argument('--get', nargs='+', metavar='PATH')
    ap.add_argument('--put', nargs=2, metavar=('FILE', 'PATH'))
    a = ap.parse_args()
    f = connect()
    try:
        if a.list is not None:
            for line in listing(f, a.list):
                print(line)
        if a.get:
            data = _recv(f, 'RETR ' + _cd(f, a.get[0]))
            out = a.get[1] if len(a.get) > 1 else os.path.basename(a.get[0])
            open(out, 'wb').write(data)
            print('ftpup: %s -> %s (%d B)' % (a.get[0], out, len(data)))
        if a.put:
            put(f, a.put[0], a.put[1])
        if a.fw:
            new = open(a.fw, 'rb').read()
            if fw_version(new) is None:
                sys.exit('ftpup: %s is not a unicard.app (no UNICARD_x.yy header)' % a.fw)
            if 'unicard.app' in [n.lower() for n in names(f, '/')]:
                f.cwd('/')
                old = fw_version(_recv(f, 'RETR unicard.app'))
                if old is None:
                    sys.exit('ftpup: /unicard.app on the card has no version header, left as it is')
                keep = 'unicard.%s' % old
                if keep in [n.lower() for n in names(f, '/')]:
                    f.cwd('/')
                    f.delete(keep)
                f.cwd('/')
                f.rename('unicard.app', keep)
                print('ftpup: /unicard.app (%s) -> /%s' % (old, keep))
            put(f, a.fw, '/unicard.app')
            print('ftpup: firmware %s: it flashes at the next power-on of the Sharp' % fw_version(new))
        if a.mgr:
            sd = os.path.join(ROOT, 'build', 'sd', 'unicard')
            put(f, os.path.join(sd, 'umgr800.mzf'), '/unicard/umgr800.mzf')
            for m in sorted(glob.glob(os.path.join(sd, 'umgr', '*.umx'))):
                put(f, m, '/unicard/umgr/' + os.path.basename(m))
    finally:
        try:
            f.quit()
        except (ftplib.Error, OSError):
            f.close()


if __name__ == '__main__':
    main()
