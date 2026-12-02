"""Host test of the cloud client of the mk3b firmware (src/emu_CLOUD.c): the volume cloud: of MZPico, files from
http://api.mzpico.com (/list?path=, /download?path=).

    python tests/fw/run_fwcloud.py           offline scenarios on stubs of lwIP and FatFs
    python tests/fw/run_fwcloud.py --live    and the real server: the root, a folder, one MZF downloaded and
                                             compared with a download made by this script

Builds emu_CLOUD.c with test_fwcloud.c, lwip_host.c and tests/fw/stub (MSYS2 MINGW64 gcc). The offline scenarios
play the server: the listing JSON (as api.mzpico.com sends it, cut at every awkward place, escapes, chunked),
the FILELIST text made of it, a download with the chunked body behind Content-Length (api.mzpico.com does that),
progress, MZF length check, HTTP errors, a full card, write errors, DNS, timeout, busy, cancel, CLOUDHOST.
The check of the cloud (fw 0.32, the key CLOUD of GETCONFIG STATUS): 2 s after the network, then every minute, the
status line is enough; a request of the MZ makes it give way and sets the state too; the listing stays; OFF without
the network.
Ends with "0 failed".
"""
import json
import os
import socket
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fwhost import Bridge, Drv, check, ret, rx_cmd, stats, tx  # noqa: E402
import fwhost  # noqa: E402

E_NOCONN, E_TIMEOUT, E_FAILED, E_TOOBIG, E_BUSY, E_NOMEM, E_INVALID, E_FS = 1, 2, 3, 4, 5, 6, 7, 128

ROOT_JSON = b'{"path":"","folders":["featured","languages","mz-700","mz-800","mz-800-zx","tools"],"files":[]}'
FEAT_JSON = (b'{"path":"featured/","folders":[],"files":[{"name":"Bomber_Man.mzf","size":8336},'
             b'{"name":"BomberNet.mzf","size":32369},{"name":"Brouk.mzf","size":24705}]}')


def resp(body, status='200 OK', ctype='application/json', length=True, extra=''):
    h = 'HTTP/1.1 %s\r\nDate: Thu, 12 Nov 2026 23:52:14 GMT\r\nContent-Type: %s\r\n' % (status, ctype)
    if length:
        h += 'Content-Length: %d\r\n' % len(body)
    h += extra + 'Connection: close\r\nServer: cloudflare\r\n\r\n'
    return h.encode() + body


def chunk(body, sizes):
    out = b''
    i = 0
    for n in sizes:
        if i >= len(body):
            break
        out += b'%x\r\n' % min(n, len(body) - i) + body[i:i + n] + b'\r\n'
        i += n
    if i < len(body):
        out += b'%x\r\n' % (len(body) - i) + body[i:] + b'\r\n'
    return out + b'0\r\n\r\n'


def filelist(entries):
    return b''.join((n.encode('utf-8') + (b'/' if d else b'') + b'\r' + str(s).encode() + b'\r')
                    for n, d, s in entries)


def mzf(body_len, fill=0x5a, name=b'TEST'):
    hdr = bytearray(128)
    hdr[0] = 1
    hdr[1:1 + len(name)] = name
    hdr[1 + len(name)] = 0x0d
    hdr[18] = body_len & 255
    hdr[19] = body_len >> 8
    hdr[20:22] = b'\x00\x12'
    return bytes(hdr) + bytes((fill + i) & 255 for i in range(body_len))


def result(d):
    for e in d.cmd('result'):
        if e.startswith('result '):
            p = e.split()
            return tuple(int(x) for x in p[1:])
    return None


def hexline(ev, tag):
    for e in ev:
        if e.startswith(tag + ' '):
            return bytes.fromhex(e[len(tag) + 1:])
    return b''


def text(d):
    return hexline(d.cmd('text'), 'text')


def filedata(d):
    return hexline(d.cmd('file'), 'file')


def request(d, path, name, what='list', ip='104.21.2.3'):
    """Start, answer DNS, connect; returns the HTTP request the client sent."""
    ev = d.cmd('%s %s' % (what, path))
    check(ret(ev)[0] == 0, '%s: started %r' % (name, ev))
    d.cmd('dns ' + ip)
    return tx(d.cmd('connected')).decode('latin-1')


def feed(d, data, cuts):
    """data in rx commands cut at the given offsets, several pbufs per command"""
    pos = [0] + sorted(c for c in cuts if 0 < c < len(data)) + [len(data)]
    parts = [data[a:b] for a, b in zip(pos, pos[1:])]
    ev = []
    for i in range(0, len(parts), 3):
        ev += d.cmd(rx_cmd(*parts[i:i + 3]))
        if 'close' in ev or 'abort' in ev:      # the client is done: lwIP delivers nothing more
            break
    return ev


def s_list(exe):
    name = 'list root'
    d = Drv(exe, name)
    ev = d.cmd('list cloud:/')
    check(ret(ev)[0] == 0 and 'dnsq api.mzpico.com' in ev, '%s: DNS of api.mzpico.com: %r' % (name, ev))
    check(result(d) == (-1,), '%s: running' % name)
    ev = d.cmd('dns 104.21.2.3')
    check('connect 104.21.2.3 80' in ev, '%s: port 80' % name)
    req = tx(d.cmd('connected')).decode('latin-1')
    check(req == 'GET /list?path=/ HTTP/1.1\r\nHost: api.mzpico.com\r\nUser-Agent: Unicard\r\nConnection: close\r\n\r\n',
          '%s: request %r' % (name, req))
    data = resp(ROOT_JSON)
    ev = feed(d, data, range(7, len(data), 13))
    check('close' in ev, '%s: closed after the body' % name)
    check(result(d) == (0,), '%s: OK' % name)
    want = filelist([(f, 1, 0) for f in ('featured', 'languages', 'mz-700', 'mz-800', 'mz-800-zx', 'tools')])
    check(text(d) == want, '%s: FILELIST %r' % (name, text(d)))
    check(result(d) == (3,), '%s: no request after the result' % name)

    name = 'list folder, cut everywhere'
    for step in (1, 2, 5):
        req = request(d, 'cloud:/featured', name)
        check(req.startswith('GET /list?path=/featured HTTP/1.1\r\n'), '%s: path' % name)
        data = resp(FEAT_JSON)
        feed(d, data, range(step, len(data), step))
        check(result(d) == (0,), '%s %d: OK' % (name, step))
        check(text(d) == filelist([('Bomber_Man.mzf', 0, 8336), ('BomberNet.mzf', 0, 32369), ('Brouk.mzf', 0, 24705)]),
              '%s %d: FILELIST %r' % (name, step, text(d)))

    name = 'list chunked, escapes'
    body = (b'{ "path" : "x/", "count": 3, "folders" : [ "a\\"b", "\\u00e9t\\u00E9" ] , "meta": {"name": "no", '
            b'"files": [1]}, "files" : [ {"size" : 12, "name" : "p q.mzf", "extra": [1, {"name": "z"}]}, '
            b'{"name":"tab\\tx\\/y.mzf","size":0}, {"name":"","size":5}, {"name":"nosize.mzf"} ] }')
    request(d, 'cloud:/x', name)
    data = resp(chunk(body, (7, 1, 30, 2, 100)), length=False, extra='Transfer-Encoding: chunked\r\n')
    feed(d, data, range(3, len(data), 11))
    check(result(d) == (0,), '%s: OK' % name)
    want = filelist([('a"b', 1, 0), ('été', 1, 0), ('p q.mzf', 0, 12), ('tab_x/y.mzf', 0, 0),
                     ('nosize.mzf', 0, 0)])
    check(text(d) == want, '%s: %r' % (name, text(d)))

    name = 'list encoded path'
    req = request(d, 'cloud:/mz 800/a+b&c%é', name)
    # the driver gets the path in cp1252: the byte E9 goes as %E9 (names from a listing go back as they came)
    check(req.startswith('GET /list?path=/mz%20800/a%2Bb%26c%25%E9 HTTP/1.1'), '%s: %r' % (name, req[:60]))
    d.cmd('cancel')
    req = request(d, 'tools', name)
    check(req.startswith('GET /list?path=/tools HTTP/1.1'), '%s: without cloud: %r' % (name, req[:40]))
    d.cmd('cancel')

    name = 'list 404 / not HTTP / too big'
    request(d, 'cloud:/none', name)
    ev = d.cmd(rx_cmd(resp(b'not found', '404 Not Found', 'text/plain')))
    check('close' in ev and result(d) == (E_FAILED,), '%s: 404 = FAILED' % name)
    request(d, 'cloud:/none', name)
    d.cmd(rx_cmd(b'SSH-2.0-OpenSSH\r\n'))
    check(result(d) == (E_INVALID,), '%s: not HTTP = INVALID' % name)
    big = json.dumps({'path': 'big/', 'folders': [],
                      'files': [{'name': 'file_number_%04d_with_a_long_name.mzf' % i, 'size': 40000 + i}
                                for i in range(250)]}).encode()
    request(d, 'cloud:/big', name)
    feed(d, resp(big), range(1400, len(big) + 400, 1400))
    check(result(d) == (E_TOOBIG,), '%s: TOO_LARGE' % name)
    fit = json.dumps({'path': 'mz-700/', 'folders': [],
                      'files': [{'name': 'Game_%03d.mzf' % i, 'size': 9000 + i} for i in range(200)]}).encode()
    request(d, 'cloud:/mz-700', name)
    feed(d, resp(fit), range(1400, len(fit) + 400, 1400))
    check(result(d) == (0,) and text(d).count(b'\r') == 400, '%s: 200 entries fit' % name)

    name = 'list errors'
    request(d, 'cloud:/', name)
    d.cmd(rx_cmd(resp(ROOT_JSON)[:60]))
    ev = d.cmd('fin')
    check('close' in ev and result(d) == (E_FAILED,), '%s: closed in the headers = FAILED' % name)
    request(d, 'cloud:/', name)
    d.cmd('err')
    check(result(d) == (E_FAILED,), '%s: lwIP error = FAILED' % name)
    ev = d.cmd('list cloud:/')
    d.cmd('dns fail')
    check(result(d) == (E_NOCONN,), '%s: DNS failed = NOT_CONNECTED' % name)
    ev = d.cmd('list cloud:/')
    check(ret(d.cmd('list cloud:/'))[0] == E_BUSY, '%s: second request = BUSY' % name)
    d.cmd('time 9000')
    d.cmd('poll')
    check(result(d) == (-1,), '%s: waits 9 s' % name)
    d.cmd('time 1500')
    ev = d.cmd('poll')
    check(result(d) == (E_TIMEOUT,), '%s: TIMEOUT after 10 s' % name)
    request(d, 'cloud:/', name)
    d.cmd('time 6000')
    d.cmd(rx_cmd(resp(ROOT_JSON)[:100]))
    d.cmd('time 6000')
    d.cmd('poll')
    check(result(d) == (-1,), '%s: the timeout counts from the last data' % name)
    d.cmd('cancel')
    d.cmd('eth 0')
    check(ret(d.cmd('list cloud:/'))[0] == E_NOCONN, '%s: no ethernet' % name)
    d.cmd('eth 1')
    d.cmd('sndbuf 50')
    request(d, 'cloud:/', name)
    check(result(d) == (E_FAILED,), '%s: request not sent' % name)
    d.cmd('sndbuf 5840')
    d.close()


def s_get(exe):
    name = 'get MZF'
    d = Drv(exe, name)
    m = mzf(8336)
    req = request(d, 'cloud:/featured/Bomber_Man.mzf', name, 'get')
    check(req.startswith('GET /download?path=/featured/Bomber_Man.mzf HTTP/1.1\r\n'), '%s: %r' % (name, req[:60]))
    # api.mzpico.com: a chunked body behind Content-Length, without Transfer-Encoding
    data = resp(chunk(m, (len(m),)), ctype='application/octet-stream')
    d.cmd(rx_cmd(data[:400]))
    p = ret(d.cmd('percent'), 'percent')[0]
    check(0 < p < 10, '%s: progress %r' % (name, p))
    feed(d, data[400:], range(1460, len(data) - 400 - 5, 1460))   # the end of the last chunk in one piece
    check(result(d) == (0,), '%s: OK' % name)
    check(filedata(d) == m, '%s: file equal' % name)

    name = 'get chunked, cut'
    m = mzf(3000, 0x11)
    request(d, 'cloud:/x.MZF', name, 'get')
    data = resp(chunk(m, (1, 127, 1000, 5)), length=False, extra='Transfer-Encoding: chunked\r\n')
    feed(d, data, range(1, len(data), 7))
    check(result(d) == (0,) and filedata(d) == m, '%s: file equal' % name)

    name = 'get plain'
    m = mzf(2000, 0x22)
    request(d, 'cloud:/y.mzf', name, 'get')
    feed(d, resp(m, ctype='application/octet-stream'), (100, 300, 1000))
    check(result(d) == (0,) and filedata(d) == m, '%s: Content-Length body' % name)
    request(d, 'cloud:/y.mzf', name, 'get')
    feed(d, resp(m, length=False), (100, 300, 1000))
    check(result(d) == (-1,), '%s: body to the end of the connection: waits' % name)
    ev = d.cmd('fin')
    check(result(d) == (0,) and filedata(d) == m and 'close' in ev, '%s: ended by FIN' % name)
    txt = b'hello\r\nworld\r\n'
    request(d, 'cloud:/doc/readme.txt', name, 'get')
    d.cmd(rx_cmd(resp(txt, ctype='text/plain')))
    check(result(d) == (0,) and filedata(d) == txt, '%s: a short text file is no MZF' % name)

    name = 'get bad MZF'
    m = mzf(5000)
    request(d, 'cloud:/z.mzf', name, 'get')
    d.cmd(rx_cmd(resp(chunk(m[:3000], (3000,)))))
    check(result(d) == (E_INVALID,), '%s: header says more = INVALID' % name)
    request(d, 'cloud:/z.mzf', name, 'get')
    d.cmd(rx_cmd(resp(chunk(m, (5128,)))[:2000]))
    d.cmd('fin')
    check(result(d) == (E_FAILED,), '%s: connection lost = FAILED' % name)
    request(d, 'cloud:/z.mzf', name, 'get')
    d.cmd(rx_cmd(resp(b'not found', '404 Not Found', 'text/plain')))
    check(result(d) == (E_FAILED,) and filedata(d) == b'', '%s: 404, nothing written' % name)
    request(d, 'cloud:/z.mzf', name, 'get')
    d.cmd(rx_cmd(resp(b'%x\r\n' % 5 + b'\x01ABCD\r\n0\r\n\r\n')))
    check(result(d) == (E_INVALID,), '%s: shorter than a header = INVALID' % name)
    request(d, 'cloud:/z.mzf', name, 'get')
    d.cmd(rx_cmd(resp(b'zz\r\n')))
    check(result(d) == (E_INVALID,), '%s: bad chunk size' % name)

    # a formally good end with a wrong body (UC-UniMgr 2026-11-25: a copy on a failing network ended well with a
    # broken file); api.mzpico.com 2026-11-25: one chunk of the whole file, Content-Length = the chunked body
    name = 'get chunked behind Content-Length'
    disk = bytes((i * 7) & 255 for i in range(6000))
    full = chunk(disk, (len(disk),))
    request(d, 'cloud:/img/a.dsk', name, 'get')
    feed(d, resp(full, ctype='application/octet-stream'), (700, 3000))
    check(result(d) == (0,) and filedata(d) == disk, '%s: the length where the last chunk ends: OK' % name)
    short = chunk(disk[:3000], (3000,))
    request(d, 'cloud:/img/a.dsk', name, 'get')
    data = resp(short).replace(b'Content-Length: %d' % len(short), b'Content-Length: %d' % len(full))
    feed(d, data, range(1460, len(data), 1460))
    check(result(d) == (E_INVALID,), '%s: the last chunk before the length = INVALID' % name)
    request(d, 'cloud:/img/a.dsk', name, 'get')
    d.cmd(rx_cmd(resp(full).replace(b'Content-Length: %d' % len(full), b'Content-Length: %d' % len(short))))
    check(result(d) == (E_INVALID,), '%s: more than the length = INVALID' % name)
    request(d, 'cloud:/img/a.dsk', name, 'get')
    data = resp(full)[:-2]
    feed(d, data, range(1460, len(data), 1460))
    check(result(d) == (0,) and filedata(d) == disk, '%s: the last empty line not yet there: OK' % name)
    name = 'get without a length'
    request(d, 'cloud:/img/a.dsk', name, 'get')
    data = resp(disk[:4000], length=False)
    feed(d, data, range(1460, len(data), 1460))
    d.cmd('fin')
    check(result(d) == (E_INVALID,), '%s: not an MZF, to the end of the connection = INVALID' % name)
    name = 'list without a length'
    request(d, 'cloud:/', name, 'list')
    d.cmd(rx_cmd(resp(ROOT_JSON, length=False)))
    d.cmd('fin')
    check(result(d) == (0,) and text(d).startswith(b'featured/'), '%s: a whole JSON to the end: OK' % name)
    request(d, 'cloud:/', name, 'list')
    d.cmd(rx_cmd(resp(ROOT_JSON[:50], length=False)))
    d.cmd('fin')
    check(result(d) == (E_INVALID,), '%s: a cut JSON = INVALID' % name)

    name = 'get SD errors'
    m = mzf(6000)
    request(d, 'cloud:/w.mzf', name, 'get')
    d.cmd('room 4000')
    ev = feed(d, resp(chunk(m, (len(m),))), (1400, 2800, 4200, 5600))
    check(result(d) == (E_FS, 7) and 'close' in ev, '%s: full card = FS FR_DENIED' % name)
    request(d, 'cloud:/w.mzf', name, 'get')
    d.cmd('wfail 1')
    d.cmd(rx_cmd(resp(chunk(m, (len(m),)))[:1000]))
    check(result(d) == (E_FS, 1), '%s: write error = FS FR_DISK_ERR' % name)

    name = 'get cancel'
    request(d, 'cloud:/w.mzf', name, 'get')
    d.cmd(rx_cmd(resp(chunk(m, (len(m),)))[:1000]))
    ev = d.cmd('cancel')
    check('close' in ev, '%s: closed' % name)
    check(ret(d.cmd('list cloud:/'))[0] == 0, '%s: free for the next request' % name)
    d.close()

    name = 'CLOUDHOST'
    d = Drv(exe, name)
    d.cmd('host http://10.0.0.5:8080/ ; test')
    ev = d.cmd('list cloud:/')
    check('dnsq 10.0.0.5 literal' in ev and 'connect 10.0.0.5 8080' in ev, '%s: IP and port: %r' % (name, ev))
    check('Host: 10.0.0.5:8080\r\n' in tx(d.cmd('connected')).decode(), '%s: Host with the port' % name)
    d.cmd('cancel')
    d.cmd('host')
    ev = d.cmd('list cloud:/')
    check('dnsq api.mzpico.com' in ev, '%s: empty = api.mzpico.com' % name)
    d.close()


def s_live(exe):
    import socket as so

    def direct(path):
        s = so.create_connection(('api.mzpico.com', 80), timeout=15)
        s.sendall(('GET %s HTTP/1.1\r\nHost: api.mzpico.com\r\nConnection: close\r\n\r\n' % path).encode())
        data = b''
        while True:
            x = s.recv(65536)
            if not x:
                break
            data += x
        s.close()
        return data.split(b'\r\n\r\n', 1)[1]

    name = 'live'
    d = Drv(exe, name)
    b = Bridge(d)
    ip = socket.gethostbyname('api.mzpico.com')
    res = {}

    def done():
        res['r'] = result(d)
        return res['r'] != (-1,)

    for path in ('cloud:/', 'cloud:/featured', 'cloud:/mz-700'):
        b.cmd('list ' + path)
        b.cmd('dns ' + ip)
        check(b.pump(done, 15) and res['r'] == (0,), '%s: list %s %r' % (name, path, res.get('r')))
        got = text(d).split(b'\r')
        j = json.loads(direct('/list?path=/' + path[7:].lstrip('/')))
        want = [f.encode() + b'/' for f in j['folders']] + [f['name'].encode() for f in j['files']]
        check(got[0:-1:2] == want, '%s: %s names as the server (%d)' % (name, path, len(want)))
        print('live: %s %d entries, %d B of FILELIST' % (path, len(want), len(text(d))))
    b.cmd('get cloud:/featured/Fatty.mzf')     # (Bomber_Man.mzf till 2026-11-25)
    b.cmd('dns ' + ip)
    check(b.pump(done, 30) and res['r'] == (0,), '%s: download %r' % (name, res.get('r')))
    f = filedata(d)
    check(len(f) == 128 + (f[18] | f[19] << 8) if len(f) > 20 else False, '%s: MZF length %d' % (name, len(f)))
    raw = direct('/download?path=/featured/Fatty.mzf')
    i = raw.index(b'\r\n')
    check(f == raw[i + 2:i + 2 + int(raw[:i], 16)], '%s: equal to the direct download' % name)
    print('live: Fatty.mzf %d B' % len(f))
    d.close()


def health(d):
    for e in d.cmd('health'):
        if e.startswith('health '):
            return e.split()[1]
    return None


def dnsq(ev):
    return any(e.startswith('dnsq ') for e in ev)


def s_check(exe):
    name = 'check'
    d = Drv(exe, name)
    check(health(d) == 'WAIT', '%s: the network up, not checked yet: WAIT' % name)
    check(not dnsq(d.cmd('poll')), '%s: no check at once' % name)
    d.cmd('time 1999')
    check(not dnsq(d.cmd('poll')), '%s: not before 2 s' % name)
    d.cmd('time 1')
    check('dnsq api.mzpico.com' in d.cmd('poll'), '%s: the first check 2 s after the network' % name)
    d.cmd('dns 104.21.2.3')
    req = tx(d.cmd('connected')).decode('latin-1')
    check(req.startswith('GET /list?path=/ HTTP/1.1\r\nHost: api.mzpico.com\r\n'), '%s: the request %r' % (name, req))
    ev = d.cmd(rx_cmd(b'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n'))
    check('close' in ev, '%s: closed after the status line' % name)
    d.cmd('poll')
    check(health(d) == 'OK', '%s: 200: OK' % name)
    d.cmd('time 59000')
    check(not dnsq(d.cmd('poll')), '%s: no check before a minute' % name)
    d.cmd('time 1000')
    check(dnsq(d.cmd('poll')), '%s: the next one after a minute' % name)
    d.cmd('dns 104.21.2.3')
    d.cmd('connected')
    d.cmd('time 10001')
    d.cmd('poll')
    check(health(d) == 'FAIL', '%s: no answer in 10 s: FAIL' % name)
    d.cmd('time 50000')
    check(dnsq(d.cmd('poll')), '%s: checked again a minute after the last' % name)
    d.cmd('dns 104.21.2.3')
    d.cmd('connected')
    d.cmd(rx_cmd(resp(ROOT_JSON)))
    d.cmd('poll')
    check(health(d) == 'OK', '%s: OK again' % name)
    d.cmd('time 60000')
    d.cmd('poll')
    d.cmd('dns 104.21.2.3')
    d.cmd('connected')
    d.cmd(rx_cmd(resp(b'busy', '503 Service Unavailable', 'text/plain')))
    d.cmd('poll')
    check(health(d) == 'FAIL', '%s: 503: FAIL' % name)

    name = 'check and the requests of the MZ'
    d.cmd('time 60000')
    check(dnsq(d.cmd('poll')), '%s: a check running' % name)
    ev = d.cmd('list cloud:/featured')
    check(ret(ev)[0] == 0 and dnsq(ev), '%s: a request of the MZ goes first (not BUSY): %r' % (name, ev))
    d.cmd('dns 104.21.2.3')
    req = tx(d.cmd('connected')).decode('latin-1')
    check(req.startswith('GET /list?path=/featured HTTP/1.1'), '%s: its request %r' % (name, req[:40]))
    feed(d, resp(FEAT_JSON), range(50, 400, 50))
    check(result(d) == (0,), '%s: its result' % name)
    check(health(d) == 'OK', '%s: the request answered: OK' % name)
    want = filelist([('Bomber_Man.mzf', 0, 8336), ('BomberNet.mzf', 0, 32369), ('Brouk.mzf', 0, 24705)])
    d.cmd('time 60000')
    d.cmd('poll')
    d.cmd('dns 104.21.2.3')
    d.cmd('connected')
    d.cmd(rx_cmd(resp(ROOT_JSON)))
    d.cmd('poll')
    check(text(d) == want, '%s: a check leaves the listing of the MZ' % name)
    d.cmd('list cloud:/')
    d.cmd('dns fail')
    check(result(d) == (E_NOCONN,) and health(d) == 'FAIL', '%s: DNS failed: FAIL' % name)
    request(d, 'cloud:/none', name)
    d.cmd(rx_cmd(resp(b'not found', '404 Not Found', 'text/plain')))
    check(result(d) == (E_FAILED,) and health(d) == 'OK', '%s: 404 answered: OK' % name)

    name = 'check without the network'
    d.cmd('eth 0')
    d.cmd('poll')
    check(health(d) == 'OFF', '%s: the cable out: OFF' % name)
    d.cmd('time 120000')
    check(not dnsq(d.cmd('poll')), '%s: no check' % name)
    d.cmd('eth 1')
    d.cmd('poll')
    check(health(d) == 'WAIT', '%s: back: WAIT' % name)
    d.cmd('time 2000')
    check(dnsq(d.cmd('poll')), '%s: checked 2 s later' % name)
    d.cmd('eth 0')
    d.cmd('poll')
    check(health(d) == 'OFF', '%s: the cable out during a check: OFF' % name)
    d.close()


def main():
    exe = fwhost.build('fwcloud', ('emu_CLOUD.c', 'emu_CLOUD.h', 'emu_FTPC.h'), 'test_fwcloud.c')
    s_list(exe)
    s_get(exe)
    s_check(exe)
    if '--live' in sys.argv:
        s_live(exe)
    print('run_fwcloud: %d checks, %d failed' % (stats['checks'], stats['failed']))
    return 1 if stats['failed'] else 0


if __name__ == '__main__':
    sys.exit(main())
