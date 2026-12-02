"""The FTP server of the Unicard mk3b on the card (src/ftpd.c of ..\\unicard-mk3b): functions, the fixes of
2026-11-25, the speed and the lwIP heap (shell HEAP). docs/vyvoj.md, "FTP server mk3b".

    python tools/ftptest.py                  all: functions, fixes, speed (about 3 minutes)
    python tools/ftptest.py --bench          only the speed (also on an older firmware: the baseline)
    python tools/ftptest.py --quick          functions without the 30 s waits of the fixes

The card: UNICARD_FTP_HOST (default 192.168.1.111), user UNICARD_FTP_USER (default unicard), the password from
%USERPROFILE%\\.ssh\\unicard-ftp.pass (never printed; curl gets it on its standard input). Test files go to
/UCTEST/FTP (made and deleted here). Ends with "N ok, 0 FAIL".
"""
import argparse
import ftplib
import io
import os
import socket
import subprocess
import sys
import time
import urllib.request

HOST = os.environ.get('UNICARD_FTP_HOST', '192.168.1.111')
USER = os.environ.get('UNICARD_FTP_USER', 'unicard')
PASS_FILE = os.path.join(os.path.expanduser('~'), '.ssh', 'unicard-ftp.pass')
DIR = '/UCTEST/FTP'
results = []


def password():
    with open(PASS_FILE, encoding='utf-8') as f:
        return f.read().strip()


def check(name, cond, info=''):
    results.append((name, bool(cond)))
    print('%-4s %s %s' % ('ok' if cond else 'FAIL', name, info), flush=True)


def conn(cwd=DIR):
    f = ftplib.FTP(encoding='latin-1')
    f.connect(HOST, 21, timeout=20)
    f.login(USER, password())
    if cwd:
        f.cwd(cwd)
    return f


def resp(f, cmd):
    try:
        return f.sendcmd(cmd)
    except ftplib.all_errors as e:
        return str(e)


def alive():
    try:
        return urllib.request.urlopen('http://%s/' % HOST, timeout=8).status == 200
    except Exception:
        return False


def shell(*cmds):
    """The card's shell over telnet (port 23): the reply line of each command (OK:... or ERR:...)."""
    out = []
    try:
        s = socket.create_connection((HOST, 23), timeout=10)
    except OSError as e:
        return ['ERR:shell %s' % e]
    s.settimeout(0.5)
    time.sleep(0.3)
    try:
        s.recv(4096)
    except socket.timeout:
        pass
    for c in cmds:
        s.sendall(c.encode('latin-1') + b'\n')
        buf, end = b'', time.time() + 5
        while time.time() < end:
            try:
                d = s.recv(4096)
            except socket.timeout:
                continue
            if not d:
                break
            buf += d
            lines = buf.replace(b'\r', b'').split(b'\n')
            hit = [l for l in lines if l.startswith((b'OK:', b'ERR:'))]
            if hit:
                out.append(hit[-1].decode('latin-1'))
                break
        else:
            out.append('ERR:no reply')
    s.close()
    return out


def heap(reset=False):
    r = shell('HEAP 0' if reset else 'HEAP')[0]
    if not r.startswith('OK:HEAP'):
        return None
    return dict(kv.split('=') for kv in r[8:].split())


def pattern(n, seed=7):
    return bytes((i * seed + 3) & 0xFF for i in range(n))


def setup():
    f = conn(cwd=None)
    for d in ('/UCTEST', DIR):
        resp(f, 'MKD ' + d)
    f.cwd(DIR)
    return f


def functions(f, big_name):
    print('---- functions ----')
    r = resp(f, 'FEAT')
    check('FEAT', r.startswith('211') and 'SIZE' in r and 'EPSV' in r, r.replace('\r\n', ' | ')[:80])
    for cmd, code in [('TYPE A', '200'), ('TYPE A N', '200'), ('TYPE a', '200'), ('TYPE I', '200'),
                      ('TYPE L 8', '200'), ('TYPE E', '504'), ('TYPE A T', '504'), ('TYPE L 7', '504'),
                      ('TYPE X', '501'), ('TYPE', '501')]:
        r = resp(f, cmd)
        check(cmd, r.startswith(code), r)
    check('EPSV', resp(f, 'EPSV').startswith('229'))
    check('EPSV 1', resp(f, 'EPSV 1').startswith('229'))
    check('EPSV 2', resp(f, 'EPSV 2').startswith('522'))
    f.sendcmd('TYPE I')
    small = pattern(1234)
    f.storbinary('STOR small.bin', io.BytesIO(small))
    r = resp(f, 'SIZE small.bin')
    check('SIZE', r == '213 1234', r)
    check('SIZE of a missing file', resp(f, 'SIZE none.bin').startswith('550'))
    r = resp(f, 'MDTM small.bin')
    check('MDTM', r.startswith('213 ') and len(r) == 18, r)
    try:
        f.storbinary('APPE small.bin', io.BytesIO(small))
        r = resp(f, 'SIZE small.bin')
    except ftplib.Error as e:       # (mk3b 8dda641: 451 after 10 s, FA_OPEN_APPEND with FF_FS_TINY)
        r = str(e)
    check('APPE', r == '213 2468', r)
    if r != '213 2468':             # the file for REST as APPE would have made it
        f.storbinary('STOR small.bin', io.BytesIO(small + small))
    buf = io.BytesIO()
    f.retrbinary('RETR small.bin', buf.write, rest=1000)
    check('REST 1000 + RETR', buf.getvalue() == (small + small)[1000:], '%d B' % len(buf.getvalue()))
    check('PWD', resp(f, 'PWD') == '257 "%s" is current directory.' % DIR, resp(f, 'PWD'))
    check('CWD .. and back', resp(f, 'CWD ..').startswith('250') and resp(f, 'PWD').startswith('257 "/UCTEST"')
          and resp(f, 'CWD FTP').startswith('250'))
    check('CWD to a missing directory', resp(f, 'CWD nodir').startswith('550'))
    names = f.nlst()
    check('NLST', 'small.bin' in names, repr(names))
    lines = []
    f.retrlines('LIST /unicard', lines.append)
    check('LIST with a path', any('mzfloader.cfg' in l for l in lines), '%d lines' % len(lines))
    # EPSV by hand and RETR
    f.sendcmd('TYPE I')
    r = f.sendcmd('EPSV')
    port = int(r.split('|||')[1].split('|')[0])
    s = socket.create_connection((HOST, port), timeout=10)
    f.putcmd('RETR small.bin')
    r1 = f.getresp()
    data = b''
    while True:
        d = s.recv(4096)
        if not d:
            break
        data += d
    s.close()
    r2 = f.getresp()
    check('EPSV + RETR', r1.startswith('150') and r2.startswith('226') and data == small + small, '%d B' % len(data))
    # leaks: PASV/EPSV without a transfer
    for i in range(12):
        resp(f, 'PASV' if i & 1 else 'EPSV')
        resp(f, 'RETR none_%d.bin' % i)
    check('PASV after 12x PASV/EPSV + 550', resp(f, 'PASV').startswith('227'))
    check('NLST after the leaks', 'small.bin' in f.nlst())
    check('HTTP after the leaks', alive())
    r = resp(f, 'RETR small.bin')
    check('RETR without PASV', r.startswith('425') or r.startswith('150'), r)
    if r.startswith('150'):
        try:
            f.getresp()
        except ftplib.all_errors:
            pass
    # STOR, RETR, compare; TYPE A unchanged; DELE
    payload = pattern(70000) + b'\r\n\n\r'
    f.storbinary('STOR ftptest.bin', io.BytesIO(payload))
    buf = io.BytesIO()
    f.retrbinary('RETR ftptest.bin', buf.write)
    check('STOR + RETR binary', buf.getvalue() == payload, '%d B' % len(buf.getvalue()))
    f.sendcmd('TYPE A')
    buf = io.BytesIO()
    f.retrbinary('RETR ftptest.bin', buf.write)
    check('RETR in TYPE A unchanged', buf.getvalue() == payload)
    f.sendcmd('TYPE I')
    check('DELE', resp(f, 'DELE ftptest.bin').startswith('250'))
    # ABOR during a download
    sock = f.transfercmd('RETR ' + big_name)
    got = 0
    while got < 200000:
        d = sock.recv(8192)
        if not d:
            break
        got += len(d)
    try:
        r = f.abort()
    except ftplib.all_errors as e:
        r = str(e)
    sock.close()
    try:
        if r.startswith('426'):
            f.getresp()
    except ftplib.all_errors:
        pass
    check('ABOR during RETR', r.startswith('426') or r.startswith('226'), '%s (%d B)' % (r, got))
    check('NLST after ABOR', 'small.bin' in f.nlst())
    r = resp(f, 'ABOR')
    check('ABOR without a transfer', r.startswith('226') or r.startswith('225'), r)
    resp(f, 'PASV')
    f.quit()
    time.sleep(1)
    check('PASV + QUIT', alive())
    for _ in range(5):
        g = conn()
        g.sendcmd('TYPE I')
        sk = g.transfercmd('RETR ' + big_name)
        sk.recv(30000)
        sk.close()
        g.sock.close()
    time.sleep(2)
    check('5x disconnected in RETR', alive())
    g = conn()
    check('a new session after them', 'small.bin' in g.nlst())
    g.set_pasv(False)
    try:
        lines = []
        g.retrlines('LIST', lines.append)
        check('PORT + LIST', any('small.bin' in l for l in lines), '%d lines' % len(lines))
    except ftplib.all_errors as e:
        check('PORT + LIST (the PC firewall)', str(e).startswith('425'), str(e))
    g.set_pasv(True)
    check('PASV after PORT', 'small.bin' in g.nlst())
    g.quit()
    try:
        r = subprocess.run(['curl', '-s', '-m', '20', '-K', '-', 'ftp://%s%s/' % (HOST, DIR)],
                           input='user = "%s:%s"\n' % (USER, password()), capture_output=True, text=True)
        check('curl LIST', 'small.bin' in r.stdout, '%d B' % len(r.stdout))
    except FileNotFoundError:
        print('     (no curl)')
    check('HTTP', alive())


def fixes(big_name):
    print('---- the fixes of 2026-11-25 (30 s waits) ----')
    # 1a: PASV, RETR, the client never connects: 426 or 425 after 30 s without moving data
    f = conn()
    f.sendcmd('TYPE I')
    f.sendcmd('PASV')
    f.putcmd('RETR ' + big_name)
    t0 = time.time()
    f.sock.settimeout(60)
    try:
        r1 = f.getresp()
        r2 = f.getresp() if r1.startswith('150') else r1
    except ftplib.all_errors as e:
        r2 = str(e)
    dt = time.time() - t0
    check('a data connection never connected: ends (426/425)', r2[:3] in ('426', '425') and 25 < dt < 50,
          '%s after %.0f s' % (r2, dt))
    check('the session goes on (NOOP)', resp(f, 'NOOP').startswith('200'))
    # 1b: connected, the client stops reading (a small receive buffer, set before connecting): 426 after 30 s
    f.sendcmd('TYPE I')
    host, port = ftplib.parse227(f.sendcmd('PASV'))
    sock = socket.socket()
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 2048)
    sock.settimeout(10)
    sock.connect((HOST, port))
    f.putcmd('RETR ' + big_name)
    r1 = f.getresp()
    sock.recv(2048)
    t0 = time.time()
    f.sock.settimeout(90)
    try:
        r = f.getresp()
    except ftplib.all_errors as e:
        r = str(e)
    dt = time.time() - t0
    sock.close()
    check('a stalled data connection: 426', r1.startswith('150') and r.startswith('426') and dt < 75,
          '%s, %s after %.0f s' % (r1[:3], r, dt))
    check('the session goes on (NOOP)', resp(f, 'NOOP').startswith('200'))
    f.quit()
    # 2a: 60 commands in one go: all answered (the replies go into TCP at once)
    s = login_raw()
    s.sendall(b'NOOP\r\n' * 60)
    got = read_for(s, 5)
    s.close()
    check('60 commands at once: all answered', got.count(b'200 ') == 60, '%d replies' % got.count(b'200 '))
    # 2b: 3000 commands, the replies not read (a receive buffer of 1 KB): the replies cannot all wait in the card;
    # the session ends (QUIT, aborted 10 s later) instead of dropping a reply and waiting for ever. The lwIP heap
    # (10 KB for all) runs out meanwhile: a failed allocation is how the server sees it, so failures are allowed
    # here only (the author 2026-11-26: rather this than holding the unread commands in the receive pool of 6 KB,
    # which would stop the whole network of the card); after it the heap must be back and the count 0 again
    hb = heap()
    if hb:
        check('the lwIP heap: no failed allocation before the flood', hb['err'] == '0', 'err %s' % hb['err'])
    s = login_raw(rcvbuf=1024)
    s.sendall(b'NOOP\r\n' * 3000)
    time.sleep(20)
    got = read_for(s, 10)
    closed = getattr(s, 'closed_by_card', False)
    s.close()
    n = got.count(b'200 ')
    check('3000 commands, replies not read: the session ends', n < 3000 and closed, '%d replies, %s' % (
        n, 'closed' if closed else 'open'))
    check('a new session after it', 'small.bin' in conn().nlst())
    if hb:
        t0 = time.time()
        ha = heap()
        while int(ha['used']) > int(hb['used']) + 256 and time.time() - t0 < 15:
            time.sleep(1)
            ha = heap()
        check('the lwIP heap back after the flood', int(ha['used']) <= int(hb['used']) + 256,
              'used %s (before %s), most %s of %s, %s failed allocations in the flood' % (
                  ha['used'], hb['used'], ha['max'], ha['size'], ha['err']))
        heap(reset=True)                # (the final check: none after the flood)


class Raw(socket.socket):
    closed_by_card = False


def login_raw(rcvbuf=None):
    s = Raw()
    if rcvbuf:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, rcvbuf)
    s.settimeout(20)
    s.connect((HOST, 21))
    s.recv(4096)
    s.sendall(('USER %s\r\n' % USER).encode('latin-1'))
    time.sleep(0.5)
    s.recv(4096)
    s.sendall(('PASS %s\r\n' % password()).encode('latin-1'))
    time.sleep(0.5)
    s.recv(4096)
    return s


def read_for(s, sec):
    """What comes within sec seconds; s.closed_by_card when the card closes or resets the connection."""
    got, t0 = b'', time.time()
    s.settimeout(0.5)
    while time.time() - t0 < sec:
        try:
            d = s.recv(65536)
        except socket.timeout:
            continue
        except OSError:
            s.closed_by_card = True
            break
        if not d:
            s.closed_by_card = True
            break
        got += d
    return got


def bench(f, mb=1):
    print('---- speed ----')
    data = pattern(mb << 20, 13)
    f.sendcmd('TYPE I')
    t0 = time.time()
    f.storbinary('STOR bench.bin', io.BytesIO(data), blocksize=8192)
    st = time.time() - t0
    buf = io.BytesIO()
    t0 = time.time()
    f.retrbinary('RETR bench.bin', buf.write, blocksize=8192)
    rt = time.time() - t0
    check('STOR %d MB' % mb, True, '%.0f KB/s' % (len(data) / 1024 / st))
    check('RETR %d MB, equal' % mb, buf.getvalue() == data, '%.0f KB/s' % (len(data) / 1024 / rt))
    t0 = time.time()
    lines = []
    f.retrlines('LIST /unicard', lines.append)
    check('LIST /unicard', len(lines) > 0, '%d lines, %.0f ms' % (len(lines), (time.time() - t0) * 1000))
    return 'bench.bin'


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--bench', action='store_true', help='only the speed')
    ap.add_argument('--quick', action='store_true', help='without the 30 s waits of the fixes')
    a = ap.parse_args()
    h0 = heap(reset=True)
    print('shell HEAP:', h0 if h0 else '(not in this firmware)')
    f = setup()
    big = bench(f)
    if not a.bench:
        functions(f, big)
        if not a.quick:
            fixes(big)
    h1 = heap()
    if h1:
        check('the lwIP heap: no failed allocation' + ('' if a.bench or a.quick else ' (after the flood)'), h1['err'] == '0', 'used %s, most %s of %s, err %s' % (
            h1['used'], h1['max'], h1['size'], h1['err']))
    g = conn()
    for n in ('bench.bin', 'small.bin'):
        resp(g, 'DELE ' + n)
    g.cwd('/UCTEST')
    resp(g, 'RMD FTP')
    g.quit()
    print('\n%d ok, %d FAIL' % (sum(1 for _, c in results if c), sum(1 for _, c in results if not c)))


if __name__ == '__main__':
    main()
