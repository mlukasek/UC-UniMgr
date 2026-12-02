"""The terminal (src/mod/term, SHIFT+B) against a telnet server on this computer (the own emulator build: the TCP
of the card on the host's sockets). The server negotiates like a BBS (DO TTYPE, DO NAWS, WILL ECHO, WILL SGA,
TTYPE SEND) and records what the terminal sends.

Checked: the prompt, the telnet answers (TTYPE ANSI, NAWS 80 x 24), text, colours, the fonts (SGR 1 bold, 3 italic,
4 underlined, all three; 93 bright not bold; bold box characters as they are), UTF-8 Czech and CP437 box
characters, the cursor position and its report (ESC [ 6 n), scrolling (HW scroll of the whole screen), a scroll
region with a deleted line, erasing, a burst of 3 KB, the keys (text, CR NUL, arrows, ESC), a short F1 during a
stream of escape sequences (the menu at once), the menu (D disconnects), the server closing, term.cfg, a refused connection, an unknown host. The release 2.0.7 has no TCP:
there only the prompt and ESC.

    python tests/emu/run_term.py      (after build.cmd)
"""
import os
import socket
import threading
import time

from common import DEV_EMU, Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, start, type_text

TBF_NOFX = 2
IAC, DONT, DO, WONT, WILL, SB, SE = 255, 254, 253, 252, 251, 250, 240
TTYPE, NAWS, ECHO, SGA = 24, 31, 1, 3


class Server:
    """One telnet connection at a time on 127.0.0.1; what the client sends goes to rx."""

    def __init__(self):
        self.sock = socket.socket()
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(('127.0.0.1', 0))
        self.sock.listen(1)
        self.port = self.sock.getsockname()[1]
        self.conn = None
        self.rx = b''
        self.closed = False
        threading.Thread(target=self._accept, daemon=True).start()

    def _accept(self):
        while True:
            c, _ = self.sock.accept()
            self.conn, self.rx, self.closed = c, b'', False
            c.sendall(bytes([IAC, DO, TTYPE, IAC, DO, NAWS, IAC, WILL, ECHO, IAC, WILL, SGA]))
            threading.Thread(target=self._read, args=(c,), daemon=True).start()

    def _read(self, c):
        while True:
            try:
                d = c.recv(4096)
            except OSError:
                d = b''
            if not d:
                self.closed = True
                return
            self.rx += d

    def send(self, data):
        self.conn.sendall(data)

    def wait_rx(self, part, sec=5):
        t0 = time.time()
        while part not in self.rx and time.time() - t0 < sec:
            time.sleep(0.02)
        return part in self.rx


def run_until(emu, cond, sec=10):
    t0 = time.time()
    while not cond() and time.time() - t0 < sec:
        emu.run(10)
    return cond()


def text(emu):
    return screen(emu, SYM)[0]


def main():
    if not DEV_EMU:
        with Emu(unicard_sd=fresh_sd('sd-test-term')) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            alt(emu, 'B')
            check('release: the prompt', text(emu)[0].startswith(' Connect to:'), repr(text(emu)[0]))
            press(emu, 'ESC')
            check('release: ESC back in the browser', text(emu)[24].startswith('Path:'), repr(text(emu)[24]))
        finish()

    srv = Server()
    sd = fresh_sd('sd-test-term')
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        alt(emu, 'B')
        t = text(emu)
        check('the prompt on the status line, the help below', t[0].startswith(' Connect to:')
              and 'Simple ANSI terminal' in t[1], repr(t[0]) + repr(t[1]))
        type_text(emu, '127.0.0.1:%d' % srv.port)
        press(emu, 'CR')
        check('connected', run_until(emu, lambda: 'connected' in text(emu)[0]), repr(text(emu)[0]))
        run_until(emu, lambda: bytes([IAC, SB, NAWS]) in srv.rx, 5)
        check('telnet: WILL TTYPE, WILL NAWS, DO ECHO, DO SGA',
              all(bytes(s) in srv.rx for s in ([IAC, WILL, TTYPE], [IAC, WILL, NAWS], [IAC, DO, ECHO],
                                                [IAC, DO, SGA])), repr(srv.rx))
        check('telnet: NAWS 80 x 24', bytes([IAC, SB, NAWS, 0, 80, 0, 24, IAC, SE]) in srv.rx)
        srv.send(bytes([IAC, SB, TTYPE, 1, IAC, SE]))
        run_until(emu, lambda: b'ANSI' in srv.rx, 5)
        check('telnet: TTYPE IS ANSI', bytes([IAC, SB, TTYPE, 0]) + b'ANSI' + bytes([IAC, SE]) in srv.rx)

        # a BBS page: text, colours, CP437 box characters (auto: CP437 from then on), the cursor, its report
        srv.rx = b''
        page = (b'\x1b[2J\x1b[HHello MZ-800\r\n'
                b'\x1b[31mred\x1b[0m \x1b[33myellow\x1b[0m \x1b[7mreverse\x1b[0m \x1b[30;43mon yellow\x1b[0m\r\n'
                b'\x1b[1mbold\x1b[22m \x1b[3mitalic\x1b[23m \x1b[4munder\x1b[24m \x1b[1;3;4mall\x1b[0m \x1b[93mbright\x1b[0m\r\n'
                b'\x1b[1m\xc9\xcd\xcd\xbb \xc4\xc4\xc4 \xb0\xb1\xb2\xdb\x1b[0m\r\n'
                b'\x1b[10;20HX\x1b[6n')
        srv.send(page)
        check('the cursor report ESC [ 10 ; 21 R', run_until(emu, lambda: b'\x1b[10;21R' in srv.rx), repr(srv.rx))
        t, a, st = screen(emu, SYM, styles=True)
        check('the fonts: SGR 1 bold, 3 italic, 4 underlined, 1;3;4 all; 93 bright yellow, not bold',
              t[3].startswith('bold italic under all bright ')
              and st[3][:29] == '1111' '0' '222222' '0' '44444' '0' '777' '0' '000000' '0' and a[3][22:28] == 'hhhhhh',
              repr(t[3]) + ' ' + st[3][:30] + ' ' + a[3][:30])
        check('bold box characters and shades as they are', st[4][:13] == '0' * 13, st[4][:14])
        check('text from the top left', t[1].startswith('Hello MZ-800'), repr(t[1]))
        check('colours: red (plane III only: no text in plane I), yellow (A_HI), reverse, black on yellow',
              t[2].startswith('    yellow reverse on yellow') and a[2][4:10] == 'hhhhhh' and a[2][11:18] == 'rrrrrrr'
              and a[2][19:28] == 'eeeeeeeee', repr(t[2]) + ' ' + a[2][:30])
        check('CP437 box characters (auto: CP437 from the first of them on; the full block is an inverted space)',
              t[4].startswith('╔══╗ ─── ░▒▓ ') and a[4][12] == 'r', repr(t[4]) + ' ' + a[4][:14])
        check('ESC [ 10 ; 20 H: X in row 10, column 20', t[10][19] == 'X', repr(t[10][:24]))
        # the menu: U = UTF-8 by hand, then Czech in UTF-8
        press(emu, 'F1')
        check('F1: the menu on the status line', text(emu)[0].startswith(' D disconnect'), repr(text(emu)[0]))
        press(emu, 'U')
        srv.send(b'\x1b[3;1H' + 'Příliš žluťoučký kůň úpěl ďábelské ódy'.encode('utf-8'))
        check('U: UTF-8 Czech', run_until(emu, lambda: text(emu)[3].startswith('Příliš žluťoučký kůň úpěl ďábelské')),
              repr(text(emu)[3]))

        # scrolling: 40 lines (the HW scroll of the whole screen), then a burst of 3 KB
        srv.send(b'\x1b[2J\x1b[H' + b''.join(b'line %02d\r\n' % i for i in range(1, 41)))
        check('40 lines: line 40 on the last but one row',
              run_until(emu, lambda: text(emu)[23].startswith('line 40')), repr(text(emu)[22:25]))
        t = text(emu)
        check('scrolled: line 18 at the top, the bottom row empty', t[1].startswith('line 18')
              and t[24].strip() == '', repr(t[1]) + repr(t[24]))
        burst = b''.join(b'%04d ' % i + b'abcdefghij' * 7 + b'\r\n' for i in range(40))
        srv.send(burst)
        check('a burst of 3 KB: the last line at the bottom',
              run_until(emu, lambda: text(emu)[23].startswith('0039 abcdefghij')), repr(text(emu)[23]))
        check('a burst of 3 KB: the lines before it whole', text(emu)[22].startswith('0038 abcdefghij')
              and text(emu)[22][5:75] == 'abcdefghij' * 7, repr(text(emu)[22]))

        # a scroll region: rows 2-3, a line deleted at row 2; erase to the end of a row
        srv.send(b'\x1b[2J\x1b[H1\r\n2\r\n3\r\n4\x1b[2;3r\x1b[2;1H\x1b[M\x1b[r\x1b[4;1H\x1b[K5')
        check('region 2-3, ESC [ M: rows 1, 3, empty, then 5 over 4',
              run_until(emu, lambda: [r[0] for r in text(emu)[1:5]] == ['1', '3', ' ', '5']),
              repr([r[:3] for r in text(emu)[1:5]]))

        # keys: text with CR (CR NUL), an arrow, ESC
        srv.rx = b''
        type_text(emu, 'ls')
        press(emu, 'CR')
        press(emu, 'UP')
        press(emu, 'ESC')
        check('keys: ls CR NUL, ESC [ A, ESC', srv.wait_rx(b'ls\r\x00\x1b[A\x1b'), repr(srv.rx))

        # a stream of escape sequences (as telehack's aquarium: about 30 bytes a character, more than the Z80
        # draws): a short F1 (4 frames) shows the menu at once; D disconnects, the prompt again with the host
        fish = b''.join(b'\x1b[%d;%dH\x1b[1m\x1b[3%dm%c\x1b[39m\x1b[22m' % (2 + i % 22, 1 + i * 7 % 79, i % 8,
                                                                            97 + i % 26) for i in range(4000))

        def stream():
            try:
                srv.conn.sendall(fish)
            except OSError:
                pass
        threading.Thread(target=stream, daemon=True).start()
        emu.run(50)
        emu.call('input_press_key', {'key': 'F1'})
        emu.run(4)
        emu.call('input_release_key', {'key': 'F1'})
        n = 4
        while not text(emu)[0].startswith(' D disconnect') and n < 100:
            emu.run(1)
            n += 1
        check('a stream of escape sequences: a short F1, the menu in %d frames (at most 10)' % n, n <= 10)
        press(emu, 'D')
        # (both: the server may see the close before the prompt is drawn; since 2026-11-16 the data are read a byte
        # every 42 T, the close comes earlier in the frame)
        check('D: disconnected, the prompt again', run_until(emu, lambda: srv.closed
                                                             and text(emu)[0].startswith(' Connect to:'), 3),
              repr(text(emu)[0]))
        cfg = os.path.join(sd, 'unicard', 'umgr', 'term.cfg')
        check('term.cfg keeps the host', os.path.exists(cfg)
              and open(cfg, 'rb').read() == b'127.0.0.1:%d\r\n' % srv.port)
        check('the prompt has it', ('127.0.0.1:%d' % srv.port) in text(emu)[0], repr(text(emu)[0]))

        # connected again (CR on the host offered), then the server closes
        press(emu, 'CR')
        check('connected again', run_until(emu, lambda: 'connected' in text(emu)[0]), repr(text(emu)[0]))
        run_until(emu, lambda: bytes([IAC, SB, NAWS]) in srv.rx, 5)
        srv.send('čeština v UTF-8\r\nbye\r\n'.encode('utf-8'))
        srv.conn.shutdown(socket.SHUT_WR)
        check('the server closed: said, its last data shown (auto: UTF-8 on a fresh connection)',
              run_until(emu, lambda: 'Connection closed' in text(emu)[0]) and text(emu)[1].startswith('čeština v UTF-8')
              and text(emu)[2].startswith('bye'), repr(text(emu)[0]) + repr(text(emu)[1:3]))
        press(emu, 'CR')
        check('a key: the prompt', text(emu)[0].startswith(' Connect to:'), repr(text(emu)[0]))

        # a refused connection, an unknown host
        s2 = socket.socket()
        s2.bind(('127.0.0.1', 0))
        p2 = s2.getsockname()[1]
        s2.close()
        for _ in range(len(':%d' % srv.port)):
            press(emu, 'DEL')
        type_text(emu, ':%d' % p2)
        press(emu, 'CR')
        check('refused: said', run_until(emu, lambda: 'refused' in text(emu)[0]), repr(text(emu)[0]))
        press(emu, 'CR')
        for _ in range(30):
            press(emu, 'DEL')
        type_text(emu, 'no.such.host.invalid')
        press(emu, 'CR')
        check('unknown host: said', run_until(emu, lambda: 'Unknown host' in text(emu)[0]), repr(text(emu)[0]))
        press(emu, 'CR')
        press(emu, 'ESC')
        check('ESC: back in the browser', text(emu)[24].startswith('Path:'), repr(text(emu)[24]))
    finish()


if __name__ == '__main__':
    main()
