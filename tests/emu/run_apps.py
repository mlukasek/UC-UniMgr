"""The menu F2 Apps (the author 2026-11-15): the [titles] of /unicard/umgr/apps.cfg as its items (the first letter
their key); the module mounts runs the chosen one's steps: images into the floppies and the RAM disk (RAM-RO:
read-only: CHMOD, a no-op in the emulator: not checked here), "-" ejects, REBOOT resets at once (the emulator
ignores BOOT: the ROM IPL boots the floppy), RUN starts a program without asking in its own directory (CHDIR from its path: a relative
OPEN works). An unknown step and a failed mount: a message, the rest not done. Without apps.cfg (run_modules): empty.

    python tests/emu/run_apps.py      (after build.cmd)
"""
import os

from common import DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2
RESULT = 0x4000
DSK = os.path.join(os.path.dirname(ROOT), 'Martin-MZ-FDC', 'Diskety', 'CPMv14 System.dsk')
APPS = b"""; the applications of the test
[Two floppies and RAM]
A: /IMG/cpm14.dsk
  B:   /IMG/second.dsk
RAM-RO: /IMG/ram.mzr

[eject B]
B: -

[Bad step]
A: /IMG/cpm14.dsk
X: /IMG/cpm14.dsk
B: /IMG/cpm14.dsk

[No such image]
A: /IMG/none.dsk

[Writable RAM disk]
RAM: /IMG/ram.mzr

[Run the test program]
RUN: /APP/SUB/rel.mzf
"""


def mzf(body, load, exec_addr, name='TEST'):
    hdr = bytearray(128)
    hdr[0] = 1
    hdr[1:1 + len(name)] = name.encode('ascii')
    hdr[1 + len(name)] = 0x0D
    hdr[0x12:0x14] = len(body).to_bytes(2, 'little')
    hdr[0x14:0x16] = load.to_bytes(2, 'little')
    hdr[0x16:0x18] = exec_addr.to_bytes(2, 'little')
    return bytes(hdr) + bytes(body)


def rel_prog():
    """At 3000h: OPEN "data.txt" (relative: the card's current directory must be the program's), 4000h = the status
    byte 0 (08h: open, no error), 4001h = 5Ah (done), loop."""
    name = b'data.txt'
    code = bytearray([0x3E, 0x50, 0xD3, 0x50,           # ld a,UC_OPEN / out (UC_CMD),a
                      0x3E, 0x01, 0xD3, 0x51,           # ld a,FA_READ / out (UC_DATA),a
                      0x21, 0x00, 0x00,                 # ld hl,name (patched)
                      0x06, len(name) + 1,              # ld b,len+1 (with the 0Dh)
                      0x0E, 0x51,                       # ld c,UC_DATA
                      0xED, 0xB3,                       # otir
                      0x3E, 0x03, 0xD3, 0x50,           # ld a,UC_STSR / out (UC_CMD),a
                      0xDB, 0x50,                       # in a,(UC_CMD): status byte 0
                      0x32, 0x00, 0x40,                 # ld (4000h),a
                      0x3E, 0x5A, 0x32, 0x01, 0x40,     # ld a,5Ah / ld (4001h),a
                      0x18, 0xFE])                      # jr $
    addr = 0x3000 + len(code)
    code[9:11] = addr.to_bytes(2, 'little')
    return mzf(bytes(code) + name + b'\r', 0x3000, 0x3000)


def slot(emu, name):
    for s in emu.call('media_state')['slots']:
        if s['slot'] == name:
            return s
    return None


def find(text, s):
    return any(s in line for line in text)


def apps_menu(emu):
    press(emu, 'F2')
    return screen(emu, SYM)[0]


def main():
    run(False)
    if DEV_EMU:
        run(True)
    reboot()
    finish()


def reboot():
    """[Floppy boot]: A: and REBOOT without a colon: no panel, no question, the computer restarts: BOOT, the card
    resets the computer (the own emulator build too since 2026-11-24: the MZ-800 IPL in the ROM at E000h); a card that
    does not (the release 2.0.7) the manager's fallback, the MZ-700 ROM at 0000h."""
    dsk = open(DSK, 'rb').read()
    cfg = b'[Floppy boot]\r\nA: /IMG/cpm14.dsk\r\nreboot  \r\n'
    with Emu(unicard_sd=fresh_sd('sd-test-apps', extra={'IMG/cpm14.dsk': dsk, 'unicard/umgr/apps.cfg': cfg})) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        apps_menu(emu)
        emu.key('1')
        pcs = []
        for _ in range(60):
            emu.run(2)
            pcs.append(emu.regs()['PC'])
            if pcs[-1] < 0x1000 or pcs[-1] >= 0xE000:
                break
        check('REBOOT: the computer restarted (the ROM IPL runs)', pcs[-1] < 0x1000 or pcs[-1] >= 0xE000,
              ' '.join('%04X' % p for p in pcs[-5:]))
        check('REBOOT: floppy A mounted before it', 'cpm14' in slot(emu, 'fdc0_fd0')['path'], repr(slot(emu, 'fdc0_fd0')))


def run(rev2):
    """rev2: the UC API rev 2 (own emulator build): MOUNTS shows the RAM disk (the release 2.0.7 writes no ramdisc.cfg)."""
    p = 'rev2: ' if rev2 else ''
    dsk = open(DSK, 'rb').read()
    extra = {'IMG/cpm14.dsk': dsk, 'IMG/second.dsk': dsk, 'IMG/ram.mzr': bytes(65536),
             'APP/SUB/rel.mzf': rel_prog(), 'APP/SUB/data.txt': b'relative', 'unicard/umgr/apps.cfg': APPS}
    with Emu(unicard_sd=fresh_sd('sd-test-apps', extra=extra), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        text = apps_menu(emu)
        check('F2: the applications with their keys 1-9 by the order', find(text, ' 1 Two floppies and RAM')
              and find(text, ' 2 eject B') and find(text, ' 3 Bad step') and find(text, ' 4 No such image')
              and find(text, ' 5 Writable RAM disk') and find(text, ' 6 Run the test program'), repr([l for l in text if ' T ' in l or ' R ' in l]))
        press(emu, '1')
        text = screen(emu, SYM)[0]
        check(p + 'Two floppies and RAM: the panel afterwards' + (', the RAM disk image in it' if rev2 else ''),
              find(text, 'Mounted images') and (find(text, '/IMG/ram.mzr') or not rev2),
              repr([l for l in text if 'RAM' in l]))      # (R/O: CHMOD is a no-op in the emulator, see the docstring)
        check('the floppies in the emulator: A cpm14, B second (spaces around the value skipped)',
              'cpm14' in slot(emu, 'fdc0_fd0')['path'] and 'second' in slot(emu, 'fdc0_fd1')['path'],
              repr((slot(emu, 'fdc0_fd0'), slot(emu, 'fdc0_fd1'))))
        press(emu, 'BREAK')
        text = screen(emu, SYM)[0]
        check(p + 'row 1 after it', text[1][19:].split() == ['R:ram' if rev2 or DEV_EMU else 'R:-', 'Q:-', 'A:cpm14',
                                                              'B:second'], repr(text[1]))
        apps_menu(emu)
        press(emu, '2')
        press(emu, 'BREAK')
        check('eject B: B empty, A stays', screen(emu, SYM)[0][1][19:].split()[2:] == ['A:cpm14', 'B:-']
              and not slot(emu, 'fdc0_fd1')['inserted'], repr(screen(emu, SYM)[0][1]))
        apps_menu(emu)
        press(emu, '3')
        text = screen(emu, SYM)[0]
        check('Bad step: the message with the line', find(text, 'Unknown step in apps.cfg:')
              and find(text, 'X: /IMG/cpm14.dsk'), repr([l for l in text if 'apps' in l or 'X:' in l]))
        press(emu, 'CR')
        check('Bad step: the steps before it done, after it not (B empty)',
              screen(emu, SYM)[0][1][19:].split()[2:] == ['A:cpm14', 'B:-'], repr(screen(emu, SYM)[0][1]))
        apps_menu(emu)
        press(emu, '4')
        text = screen(emu, SYM)[0]
        check('No such image: Image not found with its line', find(text, 'Image not found:')
              and find(text, 'A: /IMG/none.dsk'), repr([l for l in text if 'found' in l or 'none' in l]))
        press(emu, 'CR')
        apps_menu(emu)
        press(emu, '5')
        text = screen(emu, SYM)[0]
        check(p + 'Writable RAM disk: the panel' + (', the image there, no R/O (CHMOD off)' if rev2 else ''),
              find(text, 'Mounted images') and not find(text, 'RAM disk R/O')
              and (find(text, '/IMG/ram.mzr') or not rev2), repr([l for l in text if 'RAM' in l]))
        press(emu, 'BREAK')
        apps_menu(emu)
        press(emu, '6')
        ok = False
        for _ in range(40):
            emu.run(20)
            if emu.region('ram', RESULT + 1, 1)[0] == 0x5A:
                ok = True
                break
        st = emu.region('ram', RESULT, 1)[0]
        check('Run: started without asking, the relative OPEN in its directory works (status 08h)',
              ok and st & 0x88 == 0x08, '%s %02X' % (ok, st))


if __name__ == '__main__':
    main()
