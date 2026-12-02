"""Host test of the NET relay client of the mk3b firmware (src/emu_NET.c): WebSocket to the production relay
(ws://api.mzpico.com/net, BomberNet docs/net-protocol.md) and the old TCP JSON lines of relay.py.

    python tests/fw/run_fwnet.py           offline scenarios on a stub of lwIP
    python tests/fw/run_fwnet.py --live    and a game against the real relay: the firmware code creates a room,
                                           this script joins it as the second player (game 0x5543, not BomberNet)

Copies emu_NET.c and emu_NET.h of ..\\unicard-mk3b\\src into work/fw/fwnet and builds them with test_fwnet.c, the
lwIP stub lwip_host.c and the stub headers of tests/fw/stub (MSYS2 MINGW64 gcc). The offline scenarios play the relay: the WebSocket handshake,
masked client frames, fragments, ping/pong, close, rejected Upgrade, protocol errors, DNS, timeouts, full send buffer,
the TCP transport. The stub reports breaches of the lwIP rules (a closed pcb used, ERR_ABRT without tcp_abort,
a pbuf not freed). Ends with "0 failed".
"""
import base64
import json
import os
import socket
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fwhost import Bridge, Drv, check, ret, stats, tx  # noqa: E402
import fwhost  # noqa: E402

GAME = 0x5543
NOLINK, READY, INROOM, RUNNING, DESYNC, DROPPED = 0, 1, 2, 3, 4, 5


def build():
    return fwhost.build('fwnet', ('emu_NET.c', 'emu_NET.h'), 'test_fwnet.c')


def client_frames(data, name):
    """Frames sent by the firmware: (fin, opcode, payload); each must be masked."""
    out = []
    i = 0
    while i < len(data):
        if not check(len(data) - i >= 6, '%s: frame header cut' % name):
            break
        b0, b1 = data[i], data[i + 1]
        n, h = b1 & 0x7f, 2
        if n == 126:
            n, h = struct.unpack('>H', data[i + 2:i + 4])[0], 4
        check(n != 127, '%s: client 64-bit length' % name)
        check(b1 & 0x80, '%s: client frame not masked' % name)
        check(not (b0 & 0x70), '%s: RSV bits set' % name)
        mask = data[i + h:i + h + 4]
        pay = bytes(c ^ mask[k & 3] for k, c in enumerate(data[i + h + 4:i + h + 4 + n]))
        check(len(pay) == n, '%s: frame payload cut' % name)
        out.append((bool(b0 & 0x80), b0 & 0x0f, pay))
        i += h + 4 + n
    return out


def texts(ev, name):
    fr = client_frames(tx(ev), name)
    for fin, op, _ in fr:
        if op == 1:
            check(fin, '%s: text frame without FIN' % name)
    return [json.loads(p) for fin, op, p in fr if op == 1]


def srv(op, payload, fin=True, masked=False, len64=False):
    if isinstance(payload, (dict, list)):
        payload = json.dumps(payload, separators=(',', ':'))
    if isinstance(payload, str):
        payload = payload.encode()
    b0 = (0x80 if fin else 0) | op
    n = len(payload)
    if len64:
        hdr = bytes([b0, 127]) + struct.pack('>Q', n)
    elif n < 126:
        hdr = bytes([b0, n | (0x80 if masked else 0)])
    else:
        hdr = bytes([b0, 126 | (0x80 if masked else 0)]) + struct.pack('>H', n)
    if masked:
        m = b'\x01\x02\x03\x04'
        return hdr + m + bytes(c ^ m[k & 3] for k, c in enumerate(payload))
    return hdr + payload


def rx(d, *chunks):
    return d.cmd('rx ' + ','.join(c.hex() for c in chunks))


ACCEPT = (b'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n'
          b'Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n\r\n')


def p_create(game=GAME, build=1, slots=2, nbytes=1, settings=b'\x01\x02'):
    return (struct.pack('<HHBBB', game, build, slots, nbytes, len(settings)) + settings.ljust(16, b'\0')).hex()


def p_join(code, game=GAME, build=1):
    return (struct.pack('<HH', game, build) + code.encode() + b'\0').hex()


def status(d):
    r, out = ret(d.cmd('exec a0'))
    return out


def room(code='ABCD', slot=0, slots=2, nbytes=1, settings='0102'):
    return {'op': 'room', 'code': code, 'slot': slot, 'slots': slots, 'bytes': nbytes, 'settings': settings}


def open_room(d, name):
    """CREATE over the WebSocket up to the room."""
    d.cmd('init')
    ev = d.cmd('exec a1 ' + p_create())
    check(ret(ev)[0] == -1, '%s: CREATE waits' % name)
    d.cmd('dns 1.2.3.4')
    d.cmd('connected')
    ev = rx(d, ACCEPT + srv(1, room()))
    check(texts(ev, name) and texts(ev, name)[0]['op'] == 'create', '%s: create sent' % name)
    check(ret(d.cmd('async'), 'async') == (1, b'ABCD\x0d\x00'), '%s: CREATE answer' % name)


def s_create(exe):
    name = 'ws create'
    d = Drv(exe, name)
    check(status(d)[0] == READY, '%s: READY with the default relay' % name)
    ev = d.cmd('exec a1 ' + p_create())
    check(ret(ev)[0] == -1, '%s: CREATE waits for the relay' % name)
    check('dnsq api.mzpico.com' in ev, '%s: DNS query of api.mzpico.com: %r' % (name, ev))
    check('tcp_new' not in ev, '%s: no TCP before DNS' % name)
    check(ret(d.cmd('async'), 'async')[0] == 0, '%s: async still waits' % name)
    ev = d.cmd('dns 93.184.216.34')
    check('connect 93.184.216.34 80' in ev, '%s: connect to port 80: %r' % (name, ev))
    ev = d.cmd('connected')
    req = tx(ev).decode('latin-1')
    lines = req.split('\r\n')
    check(lines[0] == 'GET /net?game=%d&create=1 HTTP/1.1' % GAME, '%s: request line %r' % (name, lines[0]))
    check(req.endswith('\r\n\r\n'), '%s: request ends with an empty line' % name)
    hdr = {}
    for ln in lines[1:]:
        if ln:
            k, v = ln.split(':', 1)
            hdr[k.strip().lower()] = v.strip()
    check(hdr.get('host') == 'api.mzpico.com', '%s: Host %r' % (name, hdr.get('host')))
    check(hdr.get('upgrade', '').lower() == 'websocket', '%s: Upgrade' % name)
    check(hdr.get('connection', '').lower() == 'upgrade', '%s: Connection' % name)
    check(hdr.get('sec-websocket-version') == '13', '%s: version' % name)
    key = hdr.get('sec-websocket-key', '')
    try:
        raw = base64.b64decode(key, validate=True)
    except ValueError:
        raw = b''
    check(len(key) == 24 and len(raw) == 16, '%s: key %r' % (name, key))
    check(len(set(raw)) > 4, '%s: key looks random' % name)
    check(ret(ev, 'cbret')[0] == 0, '%s: connected returns ERR_OK' % name)
    # the answer cut in three pbufs, the room frame cut between two of them
    frame = srv(1, room())
    ev = rx(d, ACCEPT[:20])
    check(not tx(ev), '%s: nothing sent before the end of the answer' % name)
    ev = rx(d, ACCEPT[20:], frame[:5], frame[5:])
    msgs = texts(ev, name)
    check(len(msgs) == 1 and msgs[0] == {'op': 'create', 'game': GAME, 'build': 1, 'slots': 2, 'bytes': 1,
                                         'settings': '0102'},
          '%s: create message %r' % (name, msgs))
    check(ret(d.cmd('async'), 'async') == (1, b'ABCD\x0d\x00'), '%s: CREATE answer' % name)
    st = status(d)
    check(st[0] == INROOM and st[1] == 0, '%s: in the room, slot 0: %s' % (name, st.hex()))

    name = 'ws game'
    rx(d, srv(1, {'op': 'members', 'count': 2, 'ready': 0}))
    check(status(d)[2] == 2, '%s: 2 members' % name)
    ev = d.cmd('exec a4 01')
    check(ret(ev) == (0, b'\xff\xff\xff\xff'), '%s: READY answer' % name)
    check(texts(ev, name) == [{'op': 'ready', 'ready': 1}], '%s: ready message' % name)
    start = json.dumps({'op': 'start', 'seed': 4660, 'frame': 0, 'mask': 3}, separators=(',', ':')).encode()
    ev = rx(d, srv(1, start[:10], fin=False), srv(9, b'abc'), srv(0, start[10:20], fin=False))
    fr = client_frames(tx(ev), name)
    check(fr == [(True, 10, b'abc')], '%s: pong between fragments: %r' % (name, fr))
    check(status(d)[0] == INROOM, '%s: start not complete yet' % name)
    rx(d, srv(0, start[20:]))
    check(status(d)[0] == RUNNING, '%s: RUNNING after the last fragment' % name)
    ev = d.cmd('exec a4 01')
    check(ret(ev) == (0, b'\x34\x12\x00\x00'), '%s: seed and frame %r' % (name, ret(ev)))
    ev = d.cmd('exec a5 000011')
    check(ret(ev)[0] == 0, '%s: SEND' % name)
    check(texts(ev, name) == [{'op': 'input', 'frame': 0, 'data': '11'}], '%s: input message' % name)
    long_input = {'op': 'input', 'frame': 0, 'slot': 1, 'data': '22', 'pad': 'x' * 100}
    ev = rx(d, srv(1, long_input))
    r = ret(d.cmd('exec a6 0000'))
    check(r == (0, b'\x00\x00\x11\x22'), '%s: POLL after a 16-bit frame: %r' % (name, r))
    rx(d, srv(2, b'\x00\x01binary'), srv(1, '{"op":"msg","from":1,"data":"%s"}' % ('ab' * 200)),
       srv(1, {'op': 'msg', 'from': 1, 'data': '414243'}))
    r, out = ret(d.cmd('exec a9'))
    check(r == 0 and out[:5] == b'\x01\x03ABC', '%s: binary and too long text skipped: %s' % (name, out[:5].hex()))
    ev = d.cmd('exec a8 ff02cafe')
    check(texts(ev, name) == [{'op': 'msg', 'to': -1, 'data': 'cafe'}], '%s: msg message' % name)
    ev = d.cmd('exec a3')
    fr = client_frames(tx(ev), name)
    check(len(fr) == 2 and fr[0][1] == 1 and json.loads(fr[0][2]) == {'op': 'leave'} and fr[1] == (True, 8, b'\x03\xe8'),
          '%s: leave and close 1000: %r' % (name, fr))
    check('close' in ev and ret(ev)[0] == 0, '%s: LEAVE closes' % name)
    check(status(d)[0] == READY, '%s: READY after LEAVE' % name)
    d.close()


def s_join_rejected(exe):
    name = 'ws join rejected'
    d = Drv(exe, name)
    d.cmd('host relay.example')
    d.cmd('port 8080')
    ev = d.cmd('exec a2 ' + p_join('ABCD'))
    check('dnsq relay.example' in ev, '%s: DNS of NETRELAY' % name)
    ev = d.cmd('dns 10.1.2.3')
    check('connect 10.1.2.3 8080' in ev, '%s: NETRELAYPORT: %r' % (name, ev))
    ev = d.cmd('connected')
    req = tx(ev).decode('latin-1')
    check(req.startswith('GET /net?game=%d&code=ABCD HTTP/1.1\r\nHost: relay.example:8080\r\n' % GAME),
          '%s: request %r' % (name, req[:80]))
    ev = rx(d, b'HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n')
    check('close' in ev and not tx(ev), '%s: closed, join not sent: %r' % (name, ev))
    check(ret(d.cmd('async'), 'async')[0] == 9, '%s: NOLINK' % name)
    ev = d.cmd('exec a2 ' + p_join('AB-D'))
    check(ret(ev)[0] == 10, '%s: bad code refused' % name)
    d.close()


def s_errors(exe):
    for name, data in (('ws masked server frame', srv(1, {'op': 'members', 'count': 2}, masked=True)),
                       ('ws 64-bit length', srv(1, b'{}', len64=True))):
        d = Drv(exe, name)
        open_room(d, name)
        ev = rx(d, data)
        check('close' in ev and ret(ev, 'cbret')[0] == 0, '%s: closed %r' % (name, ev))
        check(status(d)[0] == DROPPED, '%s: DROPPED' % name)
        d.close()

    name = 'ws server close'
    d = Drv(exe, name)
    open_room(d, name)
    ev = rx(d, srv(8, b'\x03\xe9bye'))
    check(client_frames(tx(ev), name) == [(True, 8, b'\x03\xe9')], '%s: close answered' % name)
    check('close' in ev, '%s: closed' % name)
    check(status(d)[0] == DROPPED, '%s: DROPPED' % name)
    d.close()

    name = 'ws fin'
    d = Drv(exe, name)
    open_room(d, name)
    ev = d.cmd('fin')
    check('close' in ev and status(d)[0] == DROPPED, '%s: relay closed: DROPPED' % name)
    d.close()

    name = 'ws dns fail'
    d = Drv(exe, name)
    d.cmd('exec a1 ' + p_create())
    ev = d.cmd('dns fail')
    check('tcp_new' not in ev and ret(d.cmd('async'), 'async')[0] == 9, '%s: NOLINK' % name)
    check(status(d)[0] == READY, '%s: still READY' % name)
    d.close()

    name = 'ws timeout'
    d = Drv(exe, name)
    d.cmd('exec a1 ' + p_create())
    d.cmd('time 14000')
    d.cmd('poll')
    check(ret(d.cmd('async'), 'async')[0] == 0, '%s: waits 14 s' % name)
    d.cmd('time 1100')
    d.cmd('poll')
    check(ret(d.cmd('async'), 'async')[0] == 9, '%s: NOLINK after 15 s' % name)
    ev = d.cmd('dns 1.2.3.4')
    check('tcp_new' not in ev, '%s: late DNS answer ignored' % name)
    d.close()

    name = 'ws literal ip'
    d = Drv(exe, name)
    d.cmd('host 192.168.1.5')
    ev = d.cmd('exec a1 ' + p_create())
    check('dnsq 192.168.1.5 literal' in ev and 'connect 192.168.1.5 80' in ev, '%s: no DNS wait: %r' % (name, ev))
    ev = d.cmd('connected')
    check('Host: 192.168.1.5\r\n' in tx(ev).decode('latin-1'), '%s: Host' % name)
    d.close()

    name = 'ws bad name'
    d = Drv(exe, name)
    d.cmd('host bad')
    check(ret(d.cmd('exec a1 ' + p_create()))[0] == 9, '%s: NOLINK at once' % name)
    d.close()

    name = 'ws err in handshake'
    d = Drv(exe, name)
    d.cmd('exec a1 ' + p_create())
    d.cmd('dns 1.2.3.4')
    d.cmd('connected')
    d.cmd('err')
    check(ret(d.cmd('async'), 'async')[0] == 9, '%s: NOLINK' % name)
    ev = d.cmd('exec a1 ' + p_create())
    check(ret(ev)[0] == -1 and 'dnsq api.mzpico.com' in ev, '%s: CREATE again' % name)
    d.close()

    name = 'ws handshake not sent'
    d = Drv(exe, name)
    d.cmd('exec a1 ' + p_create())
    d.cmd('sndbuf 60')
    d.cmd('dns 1.2.3.4')
    ev = d.cmd('connected')
    check('abort' in ev and ret(ev, 'cbret')[0] == -10, '%s: aborted %r' % (name, ev))
    check(ret(d.cmd('async'), 'async')[0] == 9, '%s: NOLINK' % name)
    d.close()

    name = 'ws send buffer full'
    d = Drv(exe, name)
    open_room(d, name)
    rx(d, srv(1, {'op': 'start', 'seed': 1, 'frame': 0, 'mask': 3}))
    d.cmd('sndbuf 10')
    check(ret(d.cmd('exec a5 000011'))[0] == 11, '%s: SEND returns FULL' % name)
    d.close()

    name = 'ws reset while connecting'
    d = Drv(exe, name)
    d.cmd('exec a1 ' + p_create())
    d.cmd('dns 1.2.3.4')
    d.cmd('connected')
    ev = d.cmd('reset')
    check('close' in ev, '%s: closed' % name)
    check(status(d)[0] == READY, '%s: READY' % name)
    d.close()

    name = 'NETRELAY forms'
    d = Drv(exe, name)
    d.cmd('host ws://relay.example:8081/net?x=1')
    ev = d.cmd('exec a1 ' + p_create())
    check('dnsq relay.example' in ev, '%s: ws:// URL: %r' % (name, ev))
    ev = d.cmd('dns 10.9.8.7')
    check('connect 10.9.8.7 8081' in ev, '%s: port from the URL: %r' % (name, ev))
    ev = d.cmd('connected')
    check(tx(ev).decode('latin-1').startswith('GET /net?game=%d&create=1 HTTP/1.1\r\nHost: relay.example:8081\r\n'
                                              % GAME), '%s: path stays /net' % name)
    d.cmd('reset')
    d.cmd('init')
    d.cmd('host')
    ev = d.cmd('exec a1 ' + p_create())
    check('dnsq api.mzpico.com' in ev, '%s: empty NETRELAY = api.mzpico.com: %r' % (name, ev))
    d.close()

    name = 'no ethernet'
    d = Drv(exe, name)
    d.cmd('eth 0')
    check(status(d)[0] == NOLINK, '%s: no ethernet' % name)
    d.close()


def s_tcp(exe):
    name = 'tcp relay.py'
    d = Drv(exe, name)
    d.cmd('addr 10.0.0.2')
    ev = d.cmd('exec a1 ' + p_create())
    check('connect 10.0.0.2 8766' in ev and not any(e.startswith('dnsq') for e in ev),
          '%s: NETRELAYADDR, port 8766: %r' % (name, ev))
    ev = d.cmd('connected')
    line = tx(ev).decode()
    check(line.endswith('\n') and json.loads(line)['op'] == 'create', '%s: JSON line %r' % (name, line))
    rx(d, json.dumps(room()).encode() + b'\r\n')
    check(ret(d.cmd('async'), 'async') == (1, b'ABCD\x0d\x00'), '%s: CREATE answer' % name)
    ev = d.cmd('exec a3')
    check(tx(ev) == b'{"op":"leave"}\n' and 'close' in ev, '%s: leave line, no WebSocket close' % name)
    d.cmd('port 9000')
    ev = d.cmd('exec a1 ' + p_create())
    check('connect 10.0.0.2 9000' in ev, '%s: NETRELAYPORT' % name)
    d.close()

    name = 'tcp 0.0.0.0'
    d = Drv(exe, name)
    d.cmd('addr 0.0.0.0')
    ev = d.cmd('exec a1 ' + p_create())
    check('dnsq api.mzpico.com' in ev, '%s: NETRELAYADDR 0.0.0.0 keeps the WebSocket' % name)
    d.close()


# ---------------- against the real relay ----------------

def ws_open(host, port, path):
    s = socket.create_connection((host, port), timeout=10)
    key = base64.b64encode(os.urandom(16)).decode()
    s.sendall(('GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n'
               'Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n' % (path, host, key)).encode())
    resp = b''
    while b'\r\n\r\n' not in resp:
        d = s.recv(1024)
        if not d:
            raise SystemExit('live: relay closed the handshake')
        resp += d
    return s, [resp.split(b'\r\n\r\n', 1)[1]]


def ws_send(s, obj):
    data = json.dumps(obj, separators=(',', ':')).encode()
    m = os.urandom(4)
    hdr = bytes([0x81, 0x80 | len(data)]) if len(data) < 126 else bytes([0x81, 0x80 | 126]) + struct.pack('>H', len(data))
    s.sendall(hdr + m + bytes(c ^ m[k & 3] for k, c in enumerate(data)))


def ws_recv(s, buf, timeout=5):
    s.settimeout(timeout)
    while True:
        if len(buf[0]) >= 2:
            n, h = buf[0][1] & 0x7f, 2
            if n == 126 and len(buf[0]) >= 4:
                n, h = struct.unpack('>H', buf[0][2:4])[0], 4
            if n != 126 and len(buf[0]) >= h + n:
                op, pay, buf[0] = buf[0][0] & 0x0f, buf[0][h:h + n], buf[0][h + n:]
                if op == 1:
                    return json.loads(pay)
                continue
        try:
            d = s.recv(4096)
        except socket.timeout:
            return None
        if not d:
            return None
        buf[0] += d


def s_live(exe):
    name = 'live'
    d = Drv(exe, name)
    b = Bridge(d)
    ev = b.cmd('exec a1 ' + p_create())
    check('dnsq api.mzpico.com' in ev, '%s: DNS query' % name)
    ip = socket.gethostbyname('api.mzpico.com')
    b.cmd('dns ' + ip)
    res = {}

    def created():
        res['a'] = ret(d.cmd('async'), 'async')
        return res['a'][0] != 0
    check(b.pump(created) and res['a'][0] == 1, '%s: CREATE on the real relay: %r' % (name, res.get('a')))
    code = res['a'][1][:4].decode('latin-1')
    print('live: room', code)
    s2, buf = ws_open('api.mzpico.com', 80, '/net?game=%d&code=%s' % (GAME, code))
    ws_send(s2, {'op': 'join', 'game': GAME, 'build': 1, 'code': code})
    r = ws_recv(s2, buf)
    check(r and r.get('op') == 'room' and r.get('slot') == 1, '%s: second player joined: %r' % (name, r))
    check(b.pump(lambda: status(d)[2] == 2), '%s: firmware sees 2 members' % name)
    b.cmd('exec a4 01')
    ws_send(s2, {'op': 'ready', 'ready': 1})
    check(b.pump(lambda: status(d)[0] == RUNNING), '%s: RUNNING' % name)
    b.cmd('exec a5 000011')
    ws_send(s2, {'op': 'input', 'frame': 0, 'data': '22'})
    check(b.pump(lambda: ret(d.cmd('exec a6 0000')) == (0, b'\x00\x00\x11\x22')),
          '%s: both inputs of frame 0: %r' % (name, ret(d.cmd('exec a6 0000'))))
    got = None
    for _ in range(8):
        m = ws_recv(s2, buf, 3)
        if m is None or (m.get('op') == 'input' and m.get('slot') == 0):
            got = m
            break
    check(got and got.get('data') == '11', '%s: second player got the firmware input: %r' % (name, got))
    b.cmd('exec a3')
    check(b.s is None, '%s: LEAVE closed the socket' % name)
    ws_send(s2, {'op': 'leave'})
    s2.close()
    d.close()


def main():
    exe = build()
    s_create(exe)
    s_join_rejected(exe)
    s_errors(exe)
    s_tcp(exe)
    if '--live' in sys.argv:
        s_live(exe)
    print('run_fwnet: %d checks, %d failed' % (stats['checks'], stats['failed']))
    return 1 if stats['failed'] else 0


if __name__ == '__main__':
    sys.exit(main())
