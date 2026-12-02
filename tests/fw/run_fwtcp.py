"""Host test of the TCP client of the mk3b firmware 0.33 (..\\unicard-mk3b\\src\\emu_TCP.c, commands 80h-86h) on the
stub of lwIP (lwip_host.c), without the hardware: the state of TCPSTATUS byte 1 (0 none, 1 connecting, 2 connected,
3 failed, 4 closed), the whole pbuf chain received, the flow control (tcp_recved only for what the MZ read, refused
data when the buffer is full, nothing lost), sending, the server closing (its data still readable), no Nagle, a reset (the
pcb lwIP freed is not touched), TCPOPEN while connecting, TCPCLOSE.

    python tests/fw/run_fwtcp.py      (MSYS2 gcc)
"""
import sys

import fwhost
from fwhost import Drv, check, rx_cmd, tx

BUFMAX = 3072
TCP_WND = 2920


def status(d):
    for e in d.cmd('status'):
        if e.startswith('status '):
            return tuple(int(x) for x in e.split()[1:])
    return None


def recv(d, n):
    ev = d.cmd('recv %d' % n)
    data = b''.join(bytes.fromhex(e[5:]) for e in ev if e.startswith('recv '))
    recved = sum(int(e.split()[1]) for e in ev if e.startswith('recved '))
    return data, recved


def main():
    exe = fwhost.build('fwtcp', ('emu_TCP.c', 'emu_TCP.h'), 'test_fwtcp.c')
    d = Drv(exe, 'tcp')

    name = 'connect'
    check(status(d) == (0, 0, 0), '%s: nothing at the start' % name)
    ev = d.cmd('open 192.168.1.10 23')
    check('tcp_new' in ev and 'connect 192.168.1.10 23' in ev, '%s: tcp_new, connect %r' % (name, ev))
    check(status(d) == (0, 1, 0), '%s: connecting (1)' % name)
    d.cmd('send 41')
    check(tx(d.cmd('status')) == b'', '%s: nothing sent while connecting' % name)
    d.cmd('connected')
    check(status(d) == (1, 2, 0), '%s: connected (2)' % name)
    check('flags 64' in d.cmd('flags'), '%s: no Nagle (TF_NODELAY): every key at once' % name)

    name = 'receive'
    ev = d.cmd(rx_cmd(b'hi', b' m', b'z!'))
    check('cbret 0' in ev and status(d) == (1, 2, 6), '%s: the whole chain of three pbufs (6 B) %r' % (name, ev))
    check(not any(e.startswith('recved') for e in ev), '%s: not acknowledged before the MZ reads' % name)
    data, rcv = recv(d, 3)
    check(data == b'hi ' and rcv == 3, '%s: read 3, the window opens by 3 (%r, %d)' % (name, data, rcv))
    data, rcv = recv(d, 253)
    check(data == b'mz!' and rcv == 3 and status(d) == (1, 2, 0), '%s: the rest (%r, %d)' % (name, data, rcv))

    name = 'flow control'
    win = bytes(i & 0xFF for i in range(TCP_WND))
    ev = d.cmd(rx_cmd(*[win[i:i + 512] for i in range(0, TCP_WND, 512)]))
    check('cbret 0' in ev and status(d) == (1, 2, TCP_WND), '%s: a whole window in 6 pbufs kept' % name)
    big = bytes(range(200))
    ev = d.cmd(rx_cmd(big))
    check('refused' in ev and status(d) == (1, 2, TCP_WND), '%s: more than fits refused, not dropped %r' % (name, ev))
    got, rcv_all = b'', 0
    for _ in range(4):
        data, rcv = recv(d, 253)
        got += data
        rcv_all += rcv
    check(got == win[:1012] and rcv_all == 1012, '%s: 4 x 253 read and acknowledged' % name)
    ev = d.cmd(rx_cmd(big))
    check('cbret 0' in ev and status(d) == (1, 2, TCP_WND - 1012 + 200), '%s: delivered again: taken' % name)
    while True:
        data, rcv = recv(d, 253)
        if not data:
            break
        got += data
    check(got == win + big, '%s: all of it in order, nothing lost' % name)

    name = 'send'
    ev = d.cmd('send 6c730d00')
    check(tx(ev) == b'ls\r\x00', '%s: TCPSEND %r' % (name, ev))

    name = 'the server closes'
    d.cmd(rx_cmd(b'bye\r\n'))
    ev = d.cmd('fin')
    check('close' in ev and 'cbret 0' in ev, '%s: closed on FIN %r' % (name, ev))
    check(status(d) == (0, 4, 5), '%s: closed (4), its data still there' % name)
    data, rcv = recv(d, 253)
    check(data == b'bye\r\n' and rcv == 0, '%s: read without tcp_recved on the closed pcb' % name)
    check(tx(d.cmd('send 41')) == b'', '%s: nothing sent' % name)

    name = 'reset'
    d.cmd('open 10.0.0.1 2323')
    check(status(d) == (0, 1, 0), '%s: the old data gone, connecting' % name)
    d.cmd('connected')
    d.cmd(rx_cmd(b'xyz'))
    ev = d.cmd('err')
    check(not any(e.startswith('BUG') for e in ev), '%s: the freed pcb not touched %r' % (name, ev))
    check(status(d) == (0, 3, 3), '%s: failed (3), the data kept' % name)
    check(recv(d, 10) == (b'xyz', 0), '%s: readable' % name)

    name = 'refused while connecting'
    d.cmd('open 10.0.0.2 23')
    ev = d.cmd('err')
    check(status(d) == (0, 3, 0), '%s: failed (3) %r' % (name, ev))

    name = 'TCPOPEN while connecting'
    d.cmd('open 10.0.0.3 23')
    ev = d.cmd('open 10.0.0.4 23')
    check(ev[:2] == ['close', 'tcp_new'] and 'connect 10.0.0.4 23' in ev,
          '%s: the first attempt closed, a new one %r' % (name, ev))
    d.cmd('connected')
    check(status(d) == (1, 2, 0), '%s: the second connected' % name)

    name = 'TCPCLOSE'
    ev = d.cmd('close')
    check('close' in ev and status(d) == (0, 0, 0), '%s: closed, state 0 %r' % (name, ev))
    d.close()

    print('run_fwtcp: %d checks, %d failed' % (fwhost.stats['checks'], fwhost.stats['failed']))
    return 1 if fwhost.stats['failed'] else 0


if __name__ == '__main__':
    sys.exit(main())
