"""MemExt (src/core/init.asm, mx_detect; the author 2026-11-14): none, PEHU (Peroutka-Hucik) and Luftner found at
start; the chip pictogram (P / L) left of the cloud, columns 63-64; Info's Memory line. The first bytes of the test
banks 20h and 22h are restored, pages A and B (A000h-BFFFh) are identity mapped, the browser's directory works.

    python tests/emu/run_memext.py      (after build.cmd)
"""
from common import Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2
MARK = b'\x5A\xA5\x3C'
BANKS = {'PEHU': (0x20 * 8192, 0x22 * 8192), 'LUFTNER': (0x20 * 4096, 0x22 * 4096)}   # banks 20h, 22h in the RAM
CASES = ((None, 0, '  ', '64 KB'),
         ('PEHU', 1, '\x10\x11', 'MemExt PEHU (Peroutka-Hucik)'),
         ('LUFTNER', 2, '\x12\x13', 'MemExt Luftner'))


def find(text, s):
    return any(s in line for line in text)


def at_rest(emu):
    """The core waits in frame_wait (the VRAM not mapped at 8000h): a write of the CPU there reaches the memory.
    (idle() may stop the emulator while the core draws: since 2026-11-16 the start reads the card a byte every 42 T
    and the stop fell into sd_pass.)"""
    for _ in range(50):
        if SYM['frame_wait'] <= emu.regs()['PC'] < SYM['frame_wait'] + 24:
            return True
        emu.run(1)
    return False


def main():
    for kind, code, glyph, mem in CASES:
        p = (kind or 'none') + ': '
        with Emu(unicard_sd=fresh_sd('sd-test-mx'), memext=kind) as emu:
            if kind:
                for off in BANKS[kind]:
                    emu.memext_write(off, MARK)
            check(p + 'core running', start(emu, tb_flags=TBF_NOFX))
            idle(emu)
            check(p + 'memext = %d' % code, emu.byte(SYM['memext']) == code, str(emu.byte(SYM['memext'])))
            text = screen(emu, SYM)[0]
            check(p + 'the pictogram in columns 63-64, the title ends before', text[0][63:65] == glyph
                  and text[0][62] == ' ' and text[0][65] == ' ', repr(text[0][55:80]))
            check(p + 'the browser lists the root', find(text, 'unicard'), repr(text[3:6]))
            if kind:
                check(p + 'the first bytes of banks 20h and 22h restored',
                      all(emu.memext_read(off, len(MARK)) == MARK for off in BANKS[kind]),
                      repr([emu.memext_read(off, len(MARK)) for off in BANKS[kind]]))
                check(p + 'the core waits for a frame (the VRAM not mapped)', at_rest(emu))
                emu.poke(0xA000, b'PA')
                emu.poke(0xB000, b'PB')
                check(p + 'pages A and B identity mapped', emu.memext_read(0xA000, 2) == b'PA'
                      and emu.memext_read(0xB000, 2) == b'PB',
                      repr((emu.memext_read(0xA000, 2), emu.memext_read(0xB000, 2))))
            alt(emu, 'I')
            text = screen(emu, SYM)[0]
            check(p + 'Info: ' + mem, find(text, 'Memory:   ' + mem), repr([l for l in text if 'Memory' in l]))
            press(emu, 'BREAK')
    finish()


if __name__ == '__main__':
    main()
