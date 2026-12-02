"""The module vgm: the VGM player on the PSG (a viewer of .VGM: CR, V; the author 2026-11-25: "VGM player ... zařadit
jako viewer ... nějakou pěknou vizualizaci").

The VGM files are made here: a short one (the PSG state checked through MCP get_periph_sn76489: the tone dividers
made for the PSG clock of the MZ-800 from the SMS clock 3579545 Hz, the attenuations, the noise), the GD3 tag in the
title and the info line, the note names of the meters, the end silent; SPACE pauses (silent) and plays on (the
volumes back); ESC silent and back to the browser; TAB the file as text (view); V opens it as CR. A long one (over
the ring of 16 KB: refilled and wrapped; a data block 67h of 20000 bytes skipped by opening the file further on, the
commands of the YM2612 and the GG stereo skipped; the MZ clock: no correction) with a loop: its end state exact,
"the loop" while looping, the time counted on. A file that is not VGM: its message.

    python tests/emu/run_vgm.py      (after build.cmd)
"""
import struct
import time

from common import DEV_EMU, SYM, Emu, check, finish, fresh_sd, idle, press, screen, skip_cloud, start

TBF_NOFX = 2
SMS = 3579545
MZ = 3546895
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']


def utf16z(t):
    return t.encode('utf-16-le') + b'\0\0'


def vgm(data, clock=SMS, samples=0, loop_at=None, loop_samples=0, gd3=None):
    """A VGM 1.50 file: the header, the data (with its 66h), the GD3 tag. loop_at: an offset in data."""
    hdr = bytearray(0x40)
    hdr[0:4] = b'Vgm '
    hdr[8:12] = struct.pack('<I', 0x150)
    hdr[0x0C:0x10] = struct.pack('<I', clock)
    hdr[0x18:0x1C] = struct.pack('<I', samples)
    hdr[0x24:0x28] = struct.pack('<I', 60)
    hdr[0x28:0x2A] = struct.pack('<H', 9)
    hdr[0x2A] = 16
    hdr[0x34:0x38] = struct.pack('<I', 0x40 - 0x34)
    if loop_at is not None:
        hdr[0x1C:0x20] = struct.pack('<I', 0x40 + loop_at - 0x1C)
        hdr[0x20:0x24] = struct.pack('<I', loop_samples)
    tail = b''
    if gd3:
        body = b''.join(utf16z(t) for t in gd3)
        tail = b'Gd3 ' + struct.pack('<II', 0x100, len(body)) + body
        hdr[0x14:0x18] = struct.pack('<I', 0x40 + len(data) - 0x14)
    hdr[4:8] = struct.pack('<I', 0x40 + len(data) + len(tail) - 4)
    return bytes(hdr) + bytes(data) + tail


def tone(ch, div):
    return bytes([0x50, 0x80 | ch << 5 | div & 15, 0x50, div >> 4 & 0x3F])


def att(ch, a):
    return bytes([0x50, 0x90 | ch << 5 | a])


def wait(n):
    out = b''
    while n:
        k = min(n, 65535)
        out += bytes([0x61, k & 0xFF, k >> 8])
        n -= k
    return out


def short():
    """Two seconds: T1 A4 (254 on the SMS), T2 D5 (190), the noise white /512; then T1 off; 66150 samples."""
    data = (tone(0, 254) + att(0, 0) + tone(1, 190) + att(1, 2) + bytes([0x50, 0xE4]) + att(3, 5)
            + wait(44100) + att(0, 15) + wait(22050) + b'\x66')
    gd3 = ['Test tune', '', 'UniMgr test', '', 'Sega Master System', '', 'Claude', '', '2026', '', '']
    return vgm(data, samples=66150, gd3=gd3)


def long_one():
    """Over the ring: a wait, a data block of 20000 B (past the ring: the file opened further on), YM2612 and GG
    stereo, T3 a ramp of 3000 dividers 1 ms apart (21 KB), a block of 3000 B (in the ring), T3 777; all of it looped."""
    head = tone(1, 300) + att(1, 15) + wait(100)
    loop = bytearray(wait(22050))
    loop += bytes.fromhex('676600') + struct.pack('<I', 20000) + bytes([0x66]) * 20000
    loop += bytes.fromhex('522b804f00')
    for i in range(3000):
        d = 100 + i % 800
        loop += bytes([0x50, 0xC0 | d & 15, 0x50, d >> 4]) + wait(44)
    loop += bytes.fromhex('676600') + struct.pack('<I', 3000) + bytes([0x66]) * 3000
    loop += tone(2, 777) + att(2, 3) + wait(44100)
    data = head + bytes(loop) + bytes([0x66])
    n = 22050 + 3000 * 44 + 44100
    return vgm(data, clock=MZ, samples=100 + n, loop_at=len(head), loop_samples=n)


def demo():
    """A tune for the picture: Am F C G, an arpeggio (T1), the bass (T2), the tune (T3), the hi-hat (noise)."""
    chords = [(57, [69, 72, 76, 81]), (53, [65, 69, 72, 77]), (48, [72, 76, 79, 84]), (55, [67, 71, 74, 79])]
    tune = [[76, 74, 72, 74], [72, 69, 72, 77], [76, 79, 76, 72], [74, 71, 67, 71]]

    def div(m):
        return min(1023, round(SMS / (32 * 440 * 2 ** ((m - 69) / 12))))
    out = bytearray()
    state = [None] * 4
    for bar in range(8):
        root, arp = chords[bar % 4]
        for f in range(128):                    # 60 Hz frames, a 16th = 8 frames
            s16, k = divmod(f, 8)
            arp_n = arp[s16 % 4] + (12 if s16 >= 8 else 0)
            bass_n = root + (12 if s16 // 2 % 2 else 0)
            q, kq = divmod(f, 32)
            want = [(div(arp_n), min(15, 2 + k)), (div(bass_n), min(15, 1 + (f % 16) // 3)),
                    (div(tune[bar % 4][q]), min(15, 3 + kq // 6)),
                    (0xE4 if s16 % 4 != 2 else 0xE5, min(15, (4 if s16 % 4 != 2 else 1) + k * 2))]
            for ch in range(4):
                d, a = want[ch]
                old = state[ch] or (None, None)
                if ch < 3 and d != old[0]:
                    out += tone(ch, d)
                if ch == 3 and d != old[0]:
                    out += bytes([0x50, d])
                if a != old[1]:
                    out += att(ch, a)
                state[ch] = (d, a)
            out += b'\x62'
    out += b'\x66'
    n = 8 * 128 * 735
    gd3 = ['Demo of the player', '', 'Unicard Manager 3.0', '', 'Sharp MZ-800', '', 'UC-UniMgr', '', '2026', '', '']
    return vgm(bytes(out), samples=n, loop_at=0, loop_samples=n, gd3=gd3)


def psg(emu):
    st = emu.call('get_periph_sn76489', {})['psg0']['channels']
    return [(c['attenuation'], c['tone_divider']) for c in st]


def text(emu):
    return screen(emu, SYM)[0]


def corr(p, clock=SMS):
    f = (MZ >> 8) * 65536 // (clock >> 8)
    return max(1, p * f >> 16)


def note(p):
    import math
    m = round(69 + 12 * math.log2(MZ / (32 * p) / 440))
    return '%s%d' % (NAMES[m % 12], m // 12 - 1)


def wait_text(emu, row, s, frames=300):
    for _ in range(frames // 10):
        if s in text(emu)[row]:
            return True
        emu.run(10)
    return s in text(emu)[row]


def open_file(emu, rev2, name_row_down, key='CR'):
    """From the root: into MUSIC, down to the file, open it."""
    press(emu, 'CR')
    for _ in range(name_row_down):
        press(emu, 'DOWN')
    emu.key(key)
    emu.run(25)


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    extra = {'MUSIC/a.vgm': short(), 'MUSIC/b.vgm': long_one(), 'MUSIC/c.vgm': b'not a vgm at all' * 8,
             'MUSIC/demo.vgm': demo()}
    with Emu(unicard_sd=fresh_sd('sd-test-vgm', extra=extra), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        # the short one by CR
        open_file(emu, rev2, 1)
        t = text(emu)
        check(p + 'the title: the GD3 track and game', t[0].startswith(' VGM  Test tune - UniMgr test'), repr(t[0]))
        check(p + 'the info: the system, the author', t[22].rstrip() == 'Sega Master System, Claude', repr(t[22]))
        check(p + 'right of the meters: NTSC 3.58 MHz, [x] Pitch correction, the key T',
              t[18].endswith('NTSC 3.58 MHz') and t[19].endswith('[x] Pitch correction') and 'T pitch' in t[24],
              repr((t[18][50:], t[19][50:], t[24])))
        st = psg(emu)
        check(p + 'the dividers made for the MZ-800 clock', st[0][1] == corr(254) and st[1][1] == corr(190),
              repr(st))
        check(p + 'the attenuations', [a for a, _ in st] == [0, 2, 15, 5], repr(st))
        noise = emu.call('get_periph_sn76489', {})['psg0']['channels'][3]
        check(p + 'the noise white /512', noise.get('noise_type') == 'white' and noise.get('noise_div_type') == 'div_16',
              repr(noise))
        check(p + 'the meters: the note names', t[18].startswith('T1 ' + note(corr(254))) and
              t[19][3:].startswith(note(corr(190))) and t[21].startswith('N  wh/512'), repr(t[18:22]))
        emu.key('T')                            # the original pitch off: the dividers of the VGM as they are
        emu.run(5)
        st = psg(emu)
        check(p + 'T: [ ] Pitch correction, the dividers as in the VGM', st[0][1] == 254 and st[1][1] == 190
              and text(emu)[19].endswith('[ ] Pitch correction'), repr((st, text(emu)[19][50:])))
        emu.key('T')
        emu.run(5)
        st = psg(emu)
        check(p + 'T again: retuned', st[0][1] == corr(254) and text(emu)[19].endswith('[x] Pitch correction'),
              repr((st, text(emu)[19][50:])))
        check(p + 'the time and its length, 0 %', t[23].startswith('0:00 / 0:01  playing') and '   0 % ' in t[23],
              repr(t[23]))
        check(p + 'the keyboard and the octaves', t[17].startswith('   C3          C4'), repr(t[17]))
        ok = wait_text(emu, 23, 'the end', 200)
        st = psg(emu)
        check(p + 'the end: silent, 100 %', ok and all(a == 15 for a, _ in st) and ' 100 % ' in text(emu)[23],
              repr((text(emu)[23], st)))
        emu.run(60)                             # (15 rows of 61 ms: the notes fall out of the picture)
        rows = text(emu)[1:16]
        check(p + 'the end: the falling notes gone, the keys off', all(not r.strip() for r in rows)
              and not text(emu)[16][:72].replace(chr(0x2580), '').replace(chr(0x2584), '').replace(chr(0x2588), '').strip(),
              repr([r for r in rows if r.strip()][:2]))
        emu.key('SPACE')                        # at the end: again (no idle: the player does not wait for frames)
        emu.run(10)
        st = psg(emu)
        check(p + 'SPACE at the end: from the start again', [a for a, _ in st] == [0, 2, 15, 5]
              and 'playing' in text(emu)[23], repr((st, text(emu)[23])))
        emu.key('SPACE')
        emu.run(5)
        st = psg(emu)
        check(p + 'SPACE: paused, silent', all(a == 15 for a, _ in st) and 'paused' in text(emu)[23],
              repr((st, text(emu)[23])))
        emu.run(100)
        check(p + 'paused: the time stands', 'paused' in text(emu)[23] and text(emu)[23].startswith('0:00'),
              repr(text(emu)[23]))
        emu.key('SPACE')
        emu.run(5)
        st = psg(emu)
        check(p + 'SPACE: on, the volumes back', [a for a, _ in st] == [0, 2, 15, 5], repr(st))
        emu.key('ESC')
        idle(emu)
        st = psg(emu)
        t = text(emu)
        check(p + 'ESC: silent, back on the file', all(a == 15 for a, _ in st) and t[24].startswith('Path: /MUSIC')
              and t[23][1:30].rstrip() == 'a.vgm', repr((st, t[23], t[24])))
        # TAB: as text (view)
        emu.key('CR')
        emu.run(25)
        emu.key('TAB')
        idle(emu)
        t = text(emu)
        check(p + 'TAB: the file as text', any('Vgm ' in line for line in t) and not t[0].startswith(' VGM  '),
              repr(t[:3]))
        st = psg(emu)
        check(p + 'TAB: silent', all(a == 15 for a, _ in st), repr(st))
        emu.key('ESC')
        idle(emu)
        # the long one by V: the ring, the block, the loop
        press(emu, 'DOWN')
        emu.call('input_press_key', {'key': 'SHIFT'})
        emu.key('V')
        emu.call('input_release_key', {'key': 'SHIFT'})
        emu.run(25)
        t = text(emu)
        check(p + 'V: the player, the name as the title; the clock of the MZ: PAL, no correction, no T', t[0].startswith(' VGM  b.vgm')
              and t[18].endswith('PAL 3.55 MHz') and t[19].endswith('No correction needed') and 'T pitch' not in t[24],
              repr((t[0], t[18][50:], t[19][50:], t[24])))
        ok = wait_text(emu, 23, 'the loop', 300)
        st = psg(emu)
        check(p + 'the long one: its end state exact, then the loop', ok and st[2] == (3, 777) and st[1][1] == 300,
              repr((text(emu)[23], st)))
        ok = wait_text(emu, 23, 'the end', 500)
        check(p + 'the loop played: the end, the time on', ok and text(emu)[23][:11] in ('0:08 / 0:08', '0:09 / 0:08'),
              repr(text(emu)[23]))
        emu.key('ESC')
        idle(emu)
        # not a VGM
        press(emu, 'DOWN')
        emu.key('CR')
        idle(emu)
        check(p + 'not a VGM: its message', any('Not a VGM file' in line for line in text(emu)))
        press(emu, 'CR')
        # the demo: a picture
        press(emu, 'DOWN')
        emu.key('CR')
        emu.run(150)
        t = text(emu)
        check(p + 'the demo plays: the arpeggio, the hi-hat', t[0].startswith(' VGM  Demo of the player')
              and 'playing' in t[23] and any(c != ' ' for c in ''.join(t[1:16])), repr(t[:3]))
        clk0 = text(emu)[0][72:80]          # the player reads the card's clock itself (the core's loop does not run)
        t0 = time.time()
        while text(emu)[0][72:80] == clk0 and time.time() - t0 < 4:
            emu.run(10)
        clk1 = text(emu)[0][72:80]
        check(p + 'the clock goes on in the player', clk1 != clk0 and clk1[2] == ':' and clk1[5] == ':',
              repr((clk0, clk1)))
        if rev2:
            emu.screenshot(SHOT)
        emu.key('ESC')
        idle(emu)


SHOT = None


def main():
    global SHOT
    import os
    SHOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', 'work', 'shots', 'vgm_demo_raw.png'))
    os.makedirs(os.path.dirname(SHOT), exist_ok=True)
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
