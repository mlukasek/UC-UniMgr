"""Running programs (M3): the confirmation, CHDIR, the body loaded to 1200h and moved by the ROM (rGOPGM) to its
load address, a body reaching under the VRAM and the ROM, the MZ-700 mode, the CG-RAM from the CG-ROM or from the
Japanese font file, a program of another type (question), an empty program (message); the MZ type of a
program file on row 23; the loading screen clean with WF left in XOR by the manager. An MZT of more records (a tape):
CR gives the list of the module prog, CR on a record runs it from its offset (API_RUN_AT: SEEK with the UC API rev 2,
read and dropped on fw 0.26); a tape speed record of UniCMT (CMTSPEED) is not run; an MZT of one record runs as
before.

The test programs are made here: they write a result byte to 4000h and loop.

    python tests/emu/run_run.py      (after build.cmd)
"""
import os

from common import DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2
RESULT = 0x4000


def mzf(body, load, exec_addr, ftype=1, name='TEST'):
    hdr = bytearray(128)
    hdr[0] = ftype
    n = name if isinstance(name, bytes) else name.encode('ascii')
    hdr[1:1 + len(n)] = n
    hdr[1 + len(n)] = 0x0D
    hdr[0x12:0x14] = len(body).to_bytes(2, 'little')
    hdr[0x14:0x16] = load.to_bytes(2, 'little')
    hdr[0x16:0x18] = exec_addr.to_bytes(2, 'little')
    return bytes(hdr) + bytes(body)


def small():
    """At 3000h: 4000h = 5Ah, 'A' (display code 01h) to the top left of the MZ-700 screen, loop."""
    code = bytes([0x3E, 0x5A, 0x32, 0x00, 0x40,     # ld a,5Ah / ld (4000h),a
                  0x21, 0x00, 0xD0, 0x36, 0x01,     # ld hl,0D000h / ld (hl),01h
                  0x18, 0xFE])                      # jr $
    return mzf(code, 0x3000, 0x3000)


def big():
    """D000h bytes at 1200h (up to E1FFh): maps the RAM at D000h-FFFFh, 4000h = its last byte (A5h)."""
    body = bytearray(0xD000)
    code = bytes([0xD3, 0xE1,                       # out (E1h),a: RAM at D000h-FFFFh (MZ-700 mode)
                  0x3A, 0xFF, 0xE1,                 # ld a,(0E1FFh)
                  0x32, 0x00, 0x40,                 # ld (4000h),a
                  0x18, 0xFE])
    body[:len(code)] = code
    body[-1] = 0xA5
    return mzf(body, 0x1200, 0x1200, name=b'BIG \xab\x92\x9d 1.0')     # "BIG ver 1.0" in Sharp ASCII


def loader():
    """A tape loader as the first record of a tape: at 3000h, 4000h = 11h (the wrong record ran), loop."""
    code = bytes([0x3E, 0x11, 0x32, 0x00, 0x40, 0x18, 0xFE])
    return mzf(code + bytes(300), 0x3000, 0x3000, name='LOADER')


def files():
    return {'PRG/small.mzf': small(), 'PRG/big.mzf': big(), 'PRG/basic.mzf': mzf(b'10 PRINT', 0x1200, 0, 2),
            'PRG/empty.mzf': mzf(b'', 0x1200, 0x1200), 'PRG/small.mzt': small(),
            'PRG/tape.mzt': loader() + small() + bytes(40),             # (40 bytes of padding at the end)
            'PRG/speed.mzt': mzf(b'', 0, 0, ftype=0, name='CMTSPEED') + small()}


def to_prg(emu, name):
    """Browser: into PRG, cursor on name. Entries: .., basic, big, empty, small.mzf, small.mzt, speed, tape."""
    order = ['..', 'basic.mzf', 'big.mzf', 'empty.mzf', 'small.mzf', 'small.mzt', 'speed.mzt', 'tape.mzt']
    press(emu, 'DOWN')                  # GAMES? no: root has PRG, unicard
    press(emu, 'UP')
    press(emu, 'CR')                    # into PRG (first directory)
    for _ in range(order.index(name)):
        press(emu, 'DOWN')


def ran(emu, value, frames=600):
    for _ in range(frames // 20):
        emu.run(20)
        if emu.region('ram', RESULT, 1)[0] == value:
            return True
    return False


def main():
    # small program, Y
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'basic.mzf')
        emu.run(20)                     # row 23: the MZ type from the header with the date (cursor stopped)
        row = screen(emu, SYM)[0][23]
        check('row 23: MZ type BTX', row.startswith(' basic.mzf') and row[43:48] == 'BTX  ', repr(row))
        for _ in range(3):
            press(emu, 'DOWN')
        emu.run(20)
        text = screen(emu, SYM)[0]
        check('row 23: MZ type OBJ, the date after it', text[23].startswith(' small.mzf') and text[23][43:48] == 'OBJ  '
              and text[23][50] == '.', repr(text[23]))
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('confirmation', any('Run small.mzf?' in l for l in text), repr(text[11]))
        check('J offered (font on the card)', any('[J]apanese' in l for l in text))
        emu.key('Y')
        check('small: ran', ran(emu, 0x5A))
        check('small: MZ-700 mode', emu.io_in(0xCE) is not None)
        check('small: body moved to 3000h', emu.region('ram', 0x3000, 2) == bytes([0x3E, 0x5A]))
        check('small: VRAM written in the MZ-700 mode', emu.region('vram_700_char', 0, 1)[0] == 0x01)
        cg = emu.region('cgram_700', 0, 4096)
        check('CG-RAM = CG-ROM', cg == emu.region('cgrom', 0, 4096))
    # WF left in XOR by the manager (the bar inverted last): the loading screen must still be clean (a real MZ-800
    # writes the MZ-700 VRAM through WF; the own emulator build models it). The VRAM 700 holds garbage before.
    if DEV_EMU:
        with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            emu.region_write('vram_700_char', 0, bytes(range(256)) * 4)
            emu.region_write('vram_700_attr', 0, bytes([0x5A]) * 1024)
            to_prg(emu, 'big.mzf')
            press(emu, 'CR')
            bp = emu.call('bp_add', {'addr': SYM['run_go']})['id']
            emu.call('input_press_key', {'key': 'Y'})
            r = emu.run(10)
            emu.call('input_release_key', {'key': 'Y'})
            emu.call('bp_remove', {'id': bp})
            check('WF: run_go reached', r.get('stopped_by') == 'breakpoint', str(r.get('stopped_by')))
            emu.io_out(0xCC, 0x21)          # WF: XOR, plane I
            emu.run(8)                      # the loading screen drawn, the body still loading
            chars = emu.region('vram_700_char', 0, 1000)
            attrs = emu.region('vram_700_attr', 0, 1000)
            # "LOADING BIG ver 1.0" in the top left corner as the monitor (display codes; the name in Sharp ASCII with
            # small letters), the rest of the screen cleared
            want = bytearray(1000)
            want[:19] = bytes([0x0C, 0x0F, 0x01, 0x04, 0x09, 0x0E, 0x07, 0x00,
                               0x02, 0x09, 0x07, 0x00, 0x96, 0x85, 0x92, 0x00, 0x21, 0x2E, 0x20])
            check('WF in XOR: "LOADING name" in the top left corner of a cleared screen', chars == bytes(want),
                  chars[:40].hex())
            check('WF in XOR: the attributes white on blue', attrs == bytes([0x71]) * 1000, attrs[:16].hex())
    # the monitor's tempo (119Eh) as the manager may leave it (its directory index, here 0 = the slowest): stage 2
    # sets the normal tempo before the beep (else seconds of a beep on the blue screen: 394 frames instead of 24)
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'small.mzf')
        press(emu, 'CR')
        bp = emu.call('bp_add', {'addr': 0x1007})['id']
        emu.call('input_press_key', {'key': 'Y'})
        r = emu.run(50)
        emu.call('input_release_key', {'key': 'Y'})
        emu.call('bp_remove', {'id': bp})
        check('tempo: stage 2 reached', r.get('stopped_by') == 'breakpoint', str(r.get('stopped_by')))
        emu.poke(0x119E, bytes([0]))
        bp = emu.call('bp_add', {'addr': 0xECFC})['id']
        frames = 0
        while frames < 200:
            frames += 1
            if emu.run(1).get('stopped_by') == 'breakpoint':
                break
        emu.call('bp_remove', {'id': bp})
        check('tempo: the beep short (stage 2 to rGOPGM within 50 frames)', frames <= 50, str(frames))
        check('tempo: normal (4)', emu.byte(0x119E) == 4, '%02X' % emu.byte(0x119E))
    # big program under the VRAM and the ROM
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'big.mzf')
        press(emu, 'CR')
        emu.key('CR')                   # CR = yes
        check('big: last byte from under the ROM', ran(emu, 0xA5, 1500))
    # MZT the same as MZF; J: Japanese characters
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'small.mzt')
        press(emu, 'CR')
        emu.key('J')
        check('MZT with J: ran', ran(emu, 0x5A))
        jp = open(os.path.join(ROOT, 'data', 'fonts', 'japan.cgf'), 'rb').read()
        check('J: CG-RAM = Japanese font', emu.region('cgram_700', 0, 4096) == jp)
    # an MZT of two records: CR the list (the module prog), the second one runs from its offset
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'tape.mzt')
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check('tape: the list', text[0].startswith('Program file /PRG/tape.mzt'), repr(text[0]))
        check('tape: the heads', text[1].rstrip() == '  # Type Name              Size    Load  Exec  Offset',
              repr(text[1]))
        check('tape: the loader', text[2].rstrip() == '  1 OBJ  LOADER            307     3000  3000  000000',
              repr(text[2]))
        check('tape: the program after it', text[3].rstrip() == '  2 OBJ  TEST              12      3000  3000  0001B3',
              repr(text[3]))
        check('tape: the count', text[5].rstrip() == '2 records, 2 to run', repr(text[5]))
        check('tape: the keys', 'CR run' in text[24] and 'V info' in text[24] and 'TAB text' in text[24],
              repr(text[24]))
        # V: the record's information in a window over the list (the author 2026-12-02: "dá se nějak prohlédnout
        # soubor z MZT seznamu?"), ESC back to the list, CR in it runs the record
        press(emu, 'V')
        text = screen(emu, SYM)[0]
        win = ' '.join(text)
        check('tape V: the first record\'s information', all(x in win for x in (
            'Record:  1 of 2, offset 000000h', 'Name:    LOADER', 'Type:    01h OBJ', 'Size:    307 bytes (0133h)',
            'Load:    3000h   End: 3132h   Exec: 3000h', '00: 01 4C 4F 41 44 45 52 0D', 'CR run    ESC back')),
              repr(text[3:22]))
        press(emu, 'BREAK')
        text, attrs = screen(emu, SYM)
        check('tape V: ESC back to the list, the bar on the first',
              not any('Record:' in l for l in text) and text[2].startswith('  1 OBJ  LOADER') and attrs[2][2] == 'r',
              repr(text[2]) + repr(attrs[2][:4]))
        press(emu, 'DOWN')
        press(emu, 'V')
        win = ' '.join(screen(emu, SYM)[0])
        check('tape V: the second record', 'Record:  2 of 2, offset 0001B3h' in win and 'Name:    TEST' in win
              and 'Size:    12 bytes (000Ch)' in win, win[:300])
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check('tape: CR in the window asks with the record', any('Run TEST?' in l for l in text), repr(text[10:14]))
        emu.key('Y')
        check('tape: the second record ran', ran(emu, 0x5A))
    # a tape speed record of UniCMT first: not run, the program after it does
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'speed.mzt')
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check('speed: CMTSPEED shown as such', text[2].rstrip().endswith('tape speed') and 'CMTSPEED' in text[2],
              repr(text[2]))
        check('speed: one to run', text[5].rstrip() == '2 records, 1 to run', repr(text[5]))
        press(emu, 'CR')
        check('speed: CR on it: a message', any('tape speed record' in l for l in screen(emu, SYM)[0]))
        press(emu, 'CR')
        press(emu, 'DOWN')
        press(emu, 'CR')
        emu.key('Y')
        check('speed: the program ran', ran(emu, 0x5A))
    # another type: question, N = back; empty program: message; N on the confirmation
    with Emu(unicard_sd=fresh_sd(extra=files())) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        to_prg(emu, 'basic.mzf')
        press(emu, 'CR')
        press(emu, 'Y')
        text, _ = screen(emu, SYM)
        check('type 02: question', any('Not a machine code program (type 02h).' in l for l in text))
        press(emu, 'N')
        text, _ = screen(emu, SYM)
        check('type 02: back in the browser', text[24].startswith('Path: /PRG '), repr(text[24]))
        press(emu, 'DOWN')
        press(emu, 'DOWN')              # empty.mzf
        press(emu, 'CR')
        press(emu, 'Y')
        text, _ = screen(emu, SYM)
        check('empty: message', any('The program is empty' in l for l in text))
        press(emu, 'CR')
        press(emu, 'CR')
        press(emu, 'N')
        text, _ = screen(emu, SYM)
        check('N: still in the browser', text[24].startswith('Path: /PRG ') and emu.byte(SYM['core_state']) == 1)
    finish()


if __name__ == '__main__':
    main()
