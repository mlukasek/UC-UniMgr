"""Host test of the FTP client of the mk3b firmware (src/emu_FTPC.c, the volume ftp:, docs/api.md 4.10).

    python tests/fw/run_fwftpc.py      (MSYS2 MINGW64 gcc)

Builds emu_FTPC.c and emu_CLOUD.c (its listing buffer) with test_fwftpc.c, lwip_host.c and tests/fw/stub. The script
plays the FTP server on the control and the data connection: ftp.cfg (servers, comments, bad sections, LISTVOL),
"ftp:/" (the servers), the login (USER, PASS, 530), multi-line and split replies, TYPE I, EPSV and PASV (to the
address of the control connection), LIST in the Unix and the DOS form (spaces, links, ".", "..", no group), RETR with
SIZE (a wrong length = INVALID), STOR in pieces of at most 2 segments, MKD, DELE (a directory: RMD), RNFR + RNTO,
550, DNS, the time limit, cancel, a full card, busy against the cloud. Ends with "0 failed".
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fwhost import Drv, check, ret, rx_cmd, stats  # noqa: E402
import fwhost  # noqa: E402

E_NOCONN, E_TIMEOUT, E_FAILED, E_TOOBIG, E_BUSY, E_INVALID, E_LOGIN, E_FS = 1, 2, 3, 4, 5, 7, 8, 128
HOST = '10.0.0.5'
CFG = ('; the FTP servers of the card\r\n'
       'HOST=ignored.before.a.section\r\n'
       '[home]\r\n'
       'HOST=10.0.0.5\r\n'
       'user = martin\r\n'
       'PASS=secret\r\n'
       '# a comment\r\n'
       '[a/b]\r\n'
       'HOST=1.2.3.4\r\n'
       '[a name longer than 16]\r\n'
       '[nas]\r\n'
       'HOST=nas.local\r\n'
       'PORT=2121\r\n'
       '[other]\r\n'
       'HOST=10.0.0.6').encode()


def tx(ev, pid):
    tag = 'tx@%d ' % pid
    return b''.join(bytes.fromhex(e[len(tag):]) for e in ev if e.startswith(tag))


def new_pcb(ev):
    for e in ev:
        if e.startswith('tcp_new@'):
            return int(e[8:])
    return None


def result(d):
    for e in d.cmd('result'):
        if e.startswith('result '):
            return tuple(int(x) for x in e.split()[1:])
    return None


def text(d):
    for e in d.cmd('text'):
        if e.startswith('text '):
            return bytes.fromhex(e[5:])
    return b''


def filedata(d):
    for e in d.cmd('file'):
        if e.startswith('file '):
            return bytes.fromhex(e[5:])
    return b''


def filelist(entries):
    return b''.join(n.encode() + (b'/' if dr else b'') + b'\r' + str(s).encode() + b'\r' for n, dr, s in entries)


def on(d, pid, data=None):
    d.cmd('pcb %d' % pid)
    if data is None:
        return []
    return d.cmd(rx_cmd(data))


def login(d, start, name, user=b'martin', pw=b'secret', host=HOST, port=21):
    """start (a command of the driver) up to the reply to TYPE I; returns (control pcb, its last events)."""
    ev = d.cmd(start)
    check(ret(ev)[0] == 0, '%s: started %r' % (name, ev))
    c = new_pcb(ev)
    check(c and ('connect@%d %s %d' % (c, host, port)) in ev, '%s: the control connection %r' % (name, ev))
    on(d, c)
    d.cmd('connected')
    ev = d.cmd(rx_cmd(b'220-Welcome\r\n220-to the test\r\n'))
    check(tx(ev, c) == b'', '%s: a multi-line greeting: no answer yet' % name)
    ev = d.cmd(rx_cmd(b'22', b'0 ready\r\n'))
    check(tx(ev, c) == b'USER ' + user + b'\r\n', '%s: USER %r' % (name, tx(ev, c)))
    ev = d.cmd(rx_cmd(b'331 Password required\r\n'))
    check(tx(ev, c) == b'PASS ' + pw + b'\r\n', '%s: PASS' % name)
    ev = d.cmd(rx_cmd(b'230 Logged in\r\n'))
    check(tx(ev, c) == b'TYPE I\r\n', '%s: TYPE I' % name)
    return c, d.cmd(rx_cmd(b'200 Type set to I\r\n'))


def data_epsv(d, c, ev, name, port=40000):
    """After EPSV: 229, the data connection connected; returns (data pcb, the events of connected)."""
    check(tx(ev, c) == b'EPSV\r\n', '%s: EPSV %r' % (name, tx(ev, c)))
    ev = on(d, c, b'229 Entering Extended Passive Mode (|||%d|)\r\n' % port)
    p = new_pcb(ev)
    check(p and ('connect@%d %s %d' % (p, HOST, port)) in ev, '%s: the data connection %r' % (name, ev))
    on(d, p)
    return p, d.cmd('connected')


def quit_closed(ev_or_d, c, name):
    ev = ev_or_d
    check(tx(ev, c) == b'QUIT\r\n' and ('close@%d' % c) in ev, '%s: QUIT and closed %r' % (name, ev))


def s_cfg(exe):
    name = 'ftp.cfg'
    d = Drv(exe, name)
    d.cmd('ids 1')
    check(ret(d.cmd('avail'), 'avail')[0] == 0, '%s: no ftp.cfg: no volume' % name)
    d.cmd('cfg ' + CFG.hex())
    check(ret(d.cmd('avail'), 'avail')[0] == 1, '%s: a server: the volume' % name)
    d.cmd('eth 0')
    check(ret(d.cmd('avail'), 'avail')[0] == 0, '%s: no network: no volume' % name)
    d.cmd('eth 1')
    ev = d.cmd('list ftp:/')
    check(ret(ev)[0] == 0 and not any(e.startswith('tcp_new') for e in ev), '%s: ftp:/ without the network' % name)
    check(result(d) == (0,), '%s: ftp:/ done at once' % name)
    check(text(d) == filelist([('home', 1, 0), ('nas', 1, 0), ('other', 1, 0)]),
          '%s: the servers (bad sections left out) %r' % (name, text(d)))
    check(ret(d.cmd('list ftp:/nope/dir'))[0] == E_FAILED, '%s: an unknown server' % name)
    ev = d.cmd('list ftp://nas/x')
    check(ret(ev)[0] == 0 and 'dnsq nas.local' in ev, '%s: a server by name, its PORT %r' % (name, ev))
    ev = d.cmd('dns 10.0.0.7')
    check(any(e.startswith('connect@') and e.endswith(' 10.0.0.7 2121') for e in ev), '%s: port 2121 %r' % (name, ev))
    d.cmd('cancel')
    ev = d.cmd('list ftp:/other')
    c = new_pcb(ev)
    on(d, c)
    d.cmd('connected')
    ev = d.cmd(rx_cmd(b'220 hi\r\n'))
    check(tx(ev, c) == b'USER anonymous\r\n', '%s: USER anonymous by default %r' % (name, tx(ev, c)))
    d.cmd('cancel')
    d.close()


def s_list(exe):
    name = 'LIST'
    d = Drv(exe, name)
    d.cmd('ids 1')
    d.cmd('cfg ' + CFG.hex())
    c, ev = login(d, 'list ftp:/home/games/', name)
    p, ev = data_epsv(d, c, ev, name)
    check(tx(ev, c) == b'LIST /games\r\n', '%s: LIST of the path %r' % (name, tx(ev, c)))
    check(ret(d.cmd('busy'), 'busy')[0] == 1, '%s: busy' % name)
    check(ret(d.cmd('cloudlist cloud:/'))[0] == E_BUSY, '%s: the cloud waits' % name)
    on(d, c, b'150 Here comes the listing\r\n')
    listing = (b'total 12\r\n'
               b'drwxr-xr-x    2 user     group        4096 Nov 25 13:30 games\r\n'
               b'-rw-r--r--    1 user     group       48563 Nov 25 13:30 highway.mzt\r\n'
               b'-rw-r--r--    1 user     group         123 Jan  1  2025 name with spaces.txt\r\n'
               b'lrwxrwxrwx    1 user     group          10 Nov 25 13:30 link -> highway.mzt\r\n'
               b'drwxr-xr-x    2 user     group        4096 Nov 25 13:30 .\r\n'
               b'drwxr-xr-x    2 user     group        4096 Nov 25 13:30 ..\r\n'
               b'-rw-r--r-- 1 owner 77 Feb 3 2024 nogroup.bin\r\n'
               b'11-25-26  01:30PM       <DIR>          dosdir\r\n'
               b'11-25-26  01:30PM                 1234 dos file.txt')     # (the last line without its end)
    on(d, p)
    for i in range(0, len(listing), 37):
        d.cmd(rx_cmd(listing[i:i + 37]))
    ev = d.cmd('fin')
    check(('close@%d' % p) in ev, '%s: the data connection closed at its end' % name)
    check(result(d) == (-1,), '%s: waits for 226' % name)
    on(d, c, b'226 Directory send OK\r\n')
    ev = d.cmd('result')
    check('result 0' in ev, '%s: OK %r' % (name, ev))
    quit_closed(ev, c, name)
    check(text(d) == filelist([('games', 1, 4096), ('highway.mzt', 0, 48563), ('name with spaces.txt', 0, 123),
                                ('link', 0, 10), ('nogroup.bin', 0, 77), ('dosdir', 1, 0), ('dos file.txt', 0, 1234)]),
          '%s: the FILELIST text %r' % (name, text(d)))
    check(ret(d.cmd('busy'), 'busy')[0] == 0, '%s: free' % name)

    name = 'LIST, EPSV refused: PASV'
    c, ev = login(d, 'list ftp:/home', name)
    check(tx(ev, c) == b'EPSV\r\n', '%s: EPSV' % name)
    ev = on(d, c, b'500 EPSV not understood\r\n')
    check(tx(ev, c) == b'PASV\r\n', '%s: PASV' % name)
    ev = d.cmd(rx_cmd(b'227 Entering Passive Mode (192,168,1,99,156,64).\r\n'))
    p = new_pcb(ev)
    check(('connect@%d %s 40000' % (p, HOST)) in ev, '%s: to the control address, port 156*256+64 %r' % (name, ev))
    on(d, p)
    ev = d.cmd('connected')
    check(tx(ev, c) == b'LIST /\r\n', '%s: LIST of the root' % name)
    on(d, c, b'150 ok\r\n')
    on(d, p)
    d.cmd('fin')
    on(d, c, b'226 ok\r\n')
    check(result(d) == (0,) and text(d) == b'', '%s: an empty listing' % name)

    name = 'login refused'
    ev = d.cmd('list ftp:/home/x')
    c = new_pcb(ev)
    on(d, c)
    d.cmd('connected')
    d.cmd(rx_cmd(b'220 hi\r\n'))
    d.cmd(rx_cmd(b'331 pw\r\n'))
    d.cmd(rx_cmd(b'530 Login incorrect.\r\n'))
    ev = d.cmd('result')
    check('result %d' % E_LOGIN in ev and ('close@%d' % c) in ev and tx(ev, c) == b'',
          '%s: 8, closed without QUIT %r' % (name, ev))

    name = 'LIST 550'
    c, ev = login(d, 'list ftp:/home/missing', name)
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'550 Failed to open directory\r\n')
    ev = d.cmd('result')
    check('result %d' % E_FAILED in ev and ('abort@%d' % p) in ev, '%s: FAILED, the data aborted %r' % (name, ev))
    d.close()


def s_get(exe):
    name = 'RETR'
    d = Drv(exe, name)
    d.cmd('ids 1')
    d.cmd('cfg ' + CFG.hex())
    body = bytes((i * 7 + 1) & 255 for i in range(6000))
    c, ev = login(d, 'get ftp:/home/games/highway.mzt', name)
    check(tx(ev, c) == b'SIZE /games/highway.mzt\r\n', '%s: SIZE %r' % (name, tx(ev, c)))
    ev = on(d, c, b'213 6000\r\n')
    p, ev = data_epsv(d, c, ev, name)
    check(tx(ev, c) == b'RETR /games/highway.mzt\r\n', '%s: RETR' % name)
    on(d, c, b'150 Opening BINARY mode data connection\r\n')
    on(d, p, body[:3000])
    check(ret(d.cmd('percent'), 'percent')[0] == 50, '%s: 50 %%' % name)
    d.cmd(rx_cmd(body[3000:4000], body[4000:]))
    d.cmd('fin')
    on(d, c, b'226 Transfer complete\r\n')
    check(result(d) == (0,), '%s: OK' % name)
    check(filedata(d) == body, '%s: the file equal' % name)

    name = 'RETR, not the size of SIZE'
    c, ev = login(d, 'get ftp:/home/a.bin', name)
    ev = on(d, c, b'213 7000\r\n')
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'150 ok\r\n')
    on(d, p, body)
    d.cmd('fin')
    on(d, c, b'226 ok\r\n')
    check(result(d) == (E_INVALID,), '%s: INVALID' % name)

    name = 'RETR without SIZE'
    c, ev = login(d, 'get ftp:/home/a.bin', name)
    ev = on(d, c, b'550 Could not get file size.\r\n')
    p, ev = data_epsv(d, c, ev, name)
    on(d, p, body[:100])
    d.cmd('fin')
    on(d, c, b'226 ok\r\n')
    check(result(d) == (0,), '%s: OK (226 after the data end)' % name)

    name = 'RETR 550'
    c, ev = login(d, 'get ftp:/home/none.bin', name)
    ev = on(d, c, b'550 no\r\n')
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'550 Failed to open file.\r\n')
    check(result(d) == (E_FAILED,), '%s: FAILED' % name)

    name = 'RETR, a full card'
    c, ev = login(d, 'get ftp:/home/a.bin', name)
    ev = on(d, c, b'213 6000\r\n')
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'150 ok\r\n')
    d.cmd('room 2000')
    on(d, p, body[:3000])
    ev = d.cmd('result')
    check('result 128 7' in ev and ('abort@%d' % p) in ev, '%s: FS FR_DENIED, the data aborted %r' % (name, ev))

    name = 'RETR cancelled'
    c, ev = login(d, 'get ftp:/home/a.bin', name)
    ev = on(d, c, b'213 6000\r\n')
    p, ev = data_epsv(d, c, ev, name)
    ev = d.cmd('cancel')
    check(('abort@%d' % p) in ev and ('close@%d' % c) in ev and ret(d.cmd('busy'), 'busy')[0] == 0,
          '%s: the connections away, free %r' % (name, ev))

    name = 'time limit'
    ev = d.cmd('list ftp:/home/slow')
    c = new_pcb(ev)
    on(d, c)
    d.cmd('connected')
    d.cmd('time 9000')
    d.cmd('poll')
    check(result(d) == (-1,), '%s: 9 s: runs' % name)
    d.cmd('time 2000')
    ev = d.cmd('poll')
    check(('close@%d' % c) in ev, '%s: 11 s: closed %r' % (name, ev))
    check(result(d) == (E_TIMEOUT,), '%s: TIMEOUT' % name)

    name = 'DNS'
    ev = d.cmd('list ftp:/nas/x')
    check('dnsq nas.local' in ev, name)
    d.cmd('dns fail')
    check(result(d) == (E_NOCONN,), '%s: no address = NOT_CONNECTED' % name)
    d.close()


def s_put(exe):
    name = 'STOR'
    d = Drv(exe, name)
    d.cmd('ids 1')
    d.cmd('cfg ' + CFG.hex())
    body = bytes((i * 13 + 5) & 255 for i in range(7000))
    c, ev = login(d, 'put ftp:/home/up/new.bin|' + body.hex(), name)
    p, ev = data_epsv(d, c, ev, name)
    check(tx(ev, c) == b'STOR /up/new.bin\r\n', '%s: STOR %r' % (name, tx(ev, c)))
    ev = d.cmd('poll')
    check(tx(ev, p) == b'', '%s: no data before 150' % name)
    on(d, c, b'150 Ok to send data\r\n')
    sent, most, unacked = b'', 0, 0
    for _ in range(60):
        ev = d.cmd('poll')
        piece = tx(ev, p)
        sent += piece
        unacked += len(piece)
        most = max(most, unacked)
        if ('close@%d' % p) in ev:
            break
        if unacked:
            on(d, p)
            d.cmd('acked %d' % unacked)
            unacked = 0
        if len(sent) == 3500:
            pass
    check(sent == body, '%s: the data equal (%d of %d B)' % (name, len(sent), len(body)))
    check(most <= 2 * 1460, '%s: at most 2 segments in TCP (%d B)' % (name, most))
    check(result(d) == (-1,), '%s: waits for 226' % name)
    on(d, c, b'226 Transfer complete\r\n')
    check(result(d) == (0,), '%s: OK' % name)

    name = 'STOR refused'
    c, ev = login(d, 'put ftp:/home/ro/x.bin|0102', name)
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'553 Could not create file.\r\n')
    check(result(d) == (E_FAILED,), '%s: FAILED' % name)

    name = 'STOR, an SD read error'
    c, ev = login(d, 'put ftp:/home/x.bin|' + body.hex(), name)
    p, ev = data_epsv(d, c, ev, name)
    on(d, c, b'150 ok\r\n')
    d.cmd('rfail 1')
    d.cmd('poll')
    check(result(d) == (E_FS, 1), '%s: FS FR_DISK_ERR' % name)
    d.close()


def s_cmd(exe):
    d = Drv(exe, 'commands')
    d.cmd('ids 1')
    d.cmd('cfg ' + CFG.hex())
    name = 'MKD'
    c, ev = login(d, 'mkd ftp:/home/new dir', name)
    check(tx(ev, c) == b'MKD /new dir\r\n', '%s: %r' % (name, tx(ev, c)))
    on(d, c, b'257 "/new dir" created\r\n')
    ev = d.cmd('result')
    check('result 0' in ev, name)
    quit_closed(ev, c, name)
    name = 'DELE of a directory: RMD'
    c, ev = login(d, 'dele ftp:/home/old', name)
    check(tx(ev, c) == b'DELE /old\r\n', name)
    ev = on(d, c, b'550 Delete operation failed.\r\n')
    check(tx(ev, c) == b'RMD /old\r\n', '%s: RMD %r' % (name, tx(ev, c)))
    on(d, c, b'250 Remove directory operation successful.\r\n')
    check(result(d) == (0,), name)
    name = 'DELE of nothing'
    c, ev = login(d, 'dele ftp:/home/none', name)
    on(d, c, b'550 no\r\n')
    on(d, c, b'550 no\r\n')
    check(result(d) == (E_FAILED,), '%s: FAILED' % name)
    name = 'RNFR, RNTO'
    c, ev = login(d, 'ren ftp:/home/a.txt|ftp:/home/sub/b.txt', name)
    check(tx(ev, c) == b'RNFR /a.txt\r\n', name)
    ev = on(d, c, b'350 Ready for RNTO.\r\n')
    check(tx(ev, c) == b'RNTO /sub/b.txt\r\n', '%s: %r' % (name, tx(ev, c)))
    on(d, c, b'250 Rename successful.\r\n')
    check(result(d) == (0,), name)
    check(ret(d.cmd('ren ftp:/home/a.txt|ftp:/nas/a.txt'))[0] == E_INVALID, 'RNTO to another server: INVALID')
    check(ret(d.cmd('ren ftp:/home/a.txt|/a.txt'))[0] == E_INVALID, 'RNTO to the SD: INVALID')
    d.close()


def main():
    exe = fwhost.build('fwftpc', ('emu_FTPC.c', 'emu_FTPC.h', 'emu_CLOUD.c', 'emu_CLOUD.h'), 'test_fwftpc.c')
    s_cfg(exe)
    s_list(exe)
    s_get(exe)
    s_put(exe)
    s_cmd(exe)
    print('run_fwftpc: %d checks, %d failed' % (stats['checks'], stats['failed']))
    sys.exit(1 if stats['failed'] else 0)


if __name__ == '__main__':
    main()
