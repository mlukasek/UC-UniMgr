"""The viewer (module view) in Sharp ASCII (the author 2026-11-25: "Písmo SHARP ASCII a Japonské je dobrý nápad"):
SHIFT+A shows the file in the machine's own font (its CG-ROM through API_CGROM, the codes by the table !ADCN of the
MZ-800 monitor), again in the Japanese font of the card (/unicard/umgr/fonts/japan.cgf), again in CP852. In the
Sharp modes the lines end with CR as the MZ writes them; a file with CR and no LF (a text of the MZ) has them in
CP852 too (since 2026-12-01, the author: else its lines ran together until SHIFT+A), a file with CR LF the LF; the hex
dump uses the font too. The header, the key line
and the clock stay in the core's font. Without japan.cgf the second SHIFT+A goes back to CP852.

The text read back (vramtext) knows the glyphs of the core's font: the lower case letters of the machine's font are
the same glyphs (Sharp 92h B8h B8h B7h = "ello"), the Japanese font has katakana there.

    python tests/emu/run_sharpview.py      (after build.cmd)
"""
import os

from common import DEV_EMU, Emu, SYM, alt, check, finish, fresh_sd, idle, press, screen, skip_cloud, start

TBF_NOFX = 2
SHARP = b'H\x92\xb8\xb8\xb7\rWORLD\r'          # "Hello" CR "WORLD" CR in Sharp ASCII


def open_file(emu, rev2):
    skip_cloud(emu, rev2)
    press(emu, 'CR')                # DOCS
    press(emu, 'DOWN')              # sharp.txt
    press(emu, 'CR')                # the viewer


def run(rev2, jfont):
    p = ('rev2: ' if rev2 else '') + ('' if jfont else 'no japan.cgf: ')
    sd = fresh_sd('sd-test-sharpview', extra={'DOCS/sharp.txt': SHARP, 'DOCS/u.txt': b'first line\r\nsecond\r\nthird\r\n'})
    if not jfont:
        os.remove(os.path.join(sd, 'unicard', 'umgr', 'fonts', 'japan.cgf'))
    with Emu(unicard_sd=sd, unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        open_file(emu, rev2)
        text = screen(emu, SYM)[0]
        check(p + 'CP852: CR and no LF in the file: the lines end with CR', text[1].startswith('H')
              and text[2].rstrip() == 'WORLD' and 'SHARP' not in text[0], repr(text[:3]))
        alt(emu, 'A')
        text = screen(emu, SYM)[0]
        check(p + 'SHIFT+A: SHARP in the header', ' SHARP ' in text[0] and 'SHARP JP' not in text[0], repr(text[0]))
        check(p + 'Sharp: the lines end with CR, the machine\'s lower case', text[1].rstrip() == 'Hello'
              and text[2].rstrip() == 'WORLD', repr(text[1:3]))
        check(p + 'Sharp: the key line in the core\'s font', 'SHIFT+A Sharp/JP' in text[24], repr(text[24]))
        press(emu, 'TAB')
        text = screen(emu, SYM)[0]
        check(p + 'Sharp hex: the digits and the characters', text[1].startswith(
            '000000: 48 92 B8 B8 B7 0D 57 4F 52 4C 44 0D') and 'Hello.WORLD.' in text[1], repr(text[1]))
        press(emu, 'TAB')               # (no special viewer for TXT: text again)
        text = screen(emu, SYM)[0]
        check(p + 'TAB back: text, Sharp still', ' SHARP' in text[0] and text[1].rstrip() == 'Hello', repr(text[:2]))
        alt(emu, 'A')
        text = screen(emu, SYM)[0]
        if jfont:
            check(p + 'SHIFT+A again: SHARP JP', 'SHARP JP' in text[0], repr(text[0]))
            check(p + 'Japanese: H and WORLD as before, katakana for the lower case',
                  text[1][:1] == 'H' and text[1][1:5] != 'ello' and text[2].rstrip() == 'WORLD', repr(text[1:3]))
            alt(emu, 'A')
            text = screen(emu, SYM)[0]
        check(p + 'SHIFT+A: CP852 again, the lines still by CR', 'SHARP' not in text[0]
              and text[2].rstrip() == 'WORLD', repr(text[:3]))
        press(emu, 'BREAK')
        check(p + 'back in the browser', screen(emu, SYM)[0][24].startswith('Path: /DOCS'))
        if not rev2 and jfont:          # a PC text with CR LF: the lines by LF, the CR not shown (as before)
            press(emu, 'DOWN')          # u.txt
            press(emu, 'CR')
            text = screen(emu, SYM)[0]
            check(p + 'CR LF: one line each', text[1].rstrip() == 'first line' and text[2].rstrip() == 'second'
                  and text[3].rstrip() == 'third', repr(text[1:4]))
            press(emu, 'BREAK')


def main():
    run(False, True)
    run(False, False)
    if DEV_EMU:
        run(True, True)
    finish()


if __name__ == '__main__':
    main()
