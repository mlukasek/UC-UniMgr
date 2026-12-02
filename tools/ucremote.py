"""Remote control of the manager on a Unicard (docs/api.md 4.9): key codes into the card's queue over its shell (telnet,
command KEY), the manager takes them as typed (kbd_poll, RKEY 9Ch). Needs the firmware with RKEY (mk3b 0.37).

    python tools/ucremote.py [--host H] ITEM ...

ITEM, in order:
    UP DOWN LEFT RIGHT PGUP PGDN LHOME LEND HOME INS DEL GRAPH BLANK ALPHA SCR F1 .. F10   special keys (keys.inc)
    CR ESC BS TAB SPACE                    CR also ENTER, ESC also BREAK
    ALT+X                                  a command (ALPHA+letter, docs/ovladani.md), CTRL+X the control code
    0xNN                                   a raw code (bit 7: special key K_*)
    wait                                   until the manager took every key (the queue is empty; 10 s at most)
    sleep=S                                a pause of S seconds
    boot                                   reset of the MZ (shell BOOT); then e.g. sleep=6 for the manager to start
    shot=FILE                              the screen of the card (http://H/vga.bmp) into FILE (.bmp, or .png)
    anything else                          typed as text (characters 20h-7Eh), e.g. "game.mzf"

Example: python tools/ucremote.py boot sleep=6 DOWN DOWN CR wait shot=work/after.bmp
The card: --host or UNICARD_FTP_HOST (default 192.168.1.111), the shell on port 23.
"""
import os
import re
import socket
import struct
import sys
import time
import urllib.request
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KEYS_INC = os.path.join(ROOT, 'build', 'gen', 'keys.inc')
CHARS = {'CR': 0x0D, 'ENTER': 0x0D, 'ESC': 0x1B, 'BREAK': 0x1B, 'BS': 0x08, 'TAB': 0x09, 'SPACE': 0x20}
CHUNK = 32                      # codes in one KEY command (the card's queue has 64)


def special_keys():
    """K_* of the manager (build/gen/keys.inc, tools/genkbd.py): name -> number"""
    keys = {}
    with open(KEYS_INC, encoding='utf-8') as f:
        for line in f:
            m = re.match(r'K_(\w+)\s+equ\s+(\d+)', line)
            if m:
                keys[m.group(1)] = int(m.group(2))
    return keys


def codes_of(item, keys):
    """the key codes of a key ITEM, or None when it is not one"""
    if item in CHARS:
        return [CHARS[item]]
    if item in keys and item != 'ALT':
        return [0x80 | keys[item]]
    m = re.fullmatch(r'ALT\+([A-Za-z])', item)
    if m:
        return [0x80 | (keys['ALT'] + ord(m.group(1).upper()) - ord('A'))]
    m = re.fullmatch(r'CTRL\+([A-Za-z])', item)
    if m:
        return [ord(m.group(1).upper()) - 0x40]
    m = re.fullmatch(r'0x([0-9A-Fa-f]{1,2})', item)
    if m:
        return [int(m.group(1), 16)]
    return None


def bmp_to_png(d):
    """the card's vga.bmp (uncompressed, 4 bits with a palette) as PNG bytes, without PIL"""
    off = struct.unpack_from('<I', d, 10)[0]
    hs, w, h, _, bpp, comp = struct.unpack_from('<IiiHHI', d, 14)
    if comp != 0 or bpp not in (1, 4, 8):
        raise ValueError('not a palette BMP')
    n = struct.unpack_from('<I', d, 46)[0] or (1 << bpp)
    pal = [bytes(d[14 + hs + 4 * i:17 + hs + 4 * i][::-1]) for i in range(n)]
    stride = ((w * bpp + 31) // 32) * 4
    rows = []
    for y in range(abs(h)):
        row = d[off + y * stride:off + (y + 1) * stride]
        px = bytearray()
        for x in range(w):
            bit = x * bpp
            px += pal[(row[bit // 8] >> (8 - bpp - bit % 8)) & ((1 << bpp) - 1)]
        rows.append(b'\0' + bytes(px))
    if h > 0:
        rows.reverse()              # (bottom-up)

    def chunk(t, c):
        return struct.pack('>I', len(c)) + t + c + struct.pack('>I', zlib.crc32(t + c) & 0xffffffff)

    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, abs(h), 8, 2, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(b''.join(rows), 6)) + chunk(b'IEND', b''))


class Shell:
    def __init__(self, host):
        self.s = socket.create_connection((host, 23), timeout=10)
        self.s.settimeout(0.3)
        time.sleep(0.3)
        try:
            self.s.recv(4096)       # (a greeting, if any)
        except socket.timeout:
            pass

    def cmd(self, line, timeout=5.0):
        self.s.sendall(line.encode('latin-1') + b'\n')
        buf, end = b'', time.time() + timeout
        while time.time() < end:
            try:
                chunk = self.s.recv(4096)
            except socket.timeout:
                continue
            if not chunk:
                break
            buf += chunk
            m = re.search(rb'(?:^|\n)((?:OK|ERR):[^\r\n]*)', buf)
            if m:
                return m.group(1).decode('latin-1')
        raise RuntimeError('no reply to %r' % line)

    def queued(self):
        m = re.search(r'queued=(\d+)', self.cmd('KEY'))
        return int(m.group(1)) if m else 0

    def send(self, codes):
        while codes:
            r = self.cmd('KEY ' + ' '.join('%02X' % c for c in codes[:CHUNK]))
            m = re.search(r'added=(\d+)', r)
            if not m:
                raise RuntimeError('the card has no remote keys (firmware 0.37 and later): %s' % r)
            codes = codes[int(m.group(1)):]
            if codes:
                time.sleep(0.1)     # the queue is full: the manager takes 50 a second at most

    def close(self):
        self.s.close()


def main():
    args = sys.argv[1:]
    host = os.environ.get('UNICARD_FTP_HOST', '192.168.1.111')
    if '--host' in args:
        i = args.index('--host')
        host = args[i + 1]
        del args[i:i + 2]
    if not args:
        print(__doc__)
        return 1
    keys = special_keys()
    sh = Shell(host)
    try:
        for item in args:
            codes = codes_of(item, keys)
            if codes is not None:
                sh.send(codes)
            elif item == 'wait':
                end = time.time() + 10
                while sh.queued() and time.time() < end:
                    time.sleep(0.1)
            elif item.startswith('sleep='):
                time.sleep(float(item[6:]))
            elif item == 'boot':
                print(sh.cmd('BOOT'))
            elif item.startswith('shot='):
                with urllib.request.urlopen('http://%s/vga.bmp' % host, timeout=20) as r:
                    data = r.read()
                if item.lower().endswith('.png'):
                    data = bmp_to_png(data)
                with open(item[5:], 'wb') as f:
                    f.write(data)
                print('shot %s (%d B)' % (item[5:], len(data)))
            else:
                bad = [c for c in item if not 0x20 <= ord(c) <= 0x7E]
                if bad:
                    raise SystemExit('ucremote: %r has characters outside 20h-7Eh' % item)
                sh.send([ord(c) for c in item])
    finally:
        sh.close()
    return 0


if __name__ == '__main__':
    sys.exit(main())
