"""Screen text of the manager decoded from the VRAM by matching the cells with its own font, for test assertions.

The manager draws 80 x 25 cells of 8x8 into the 640x200 mode (src/core/screen.asm): CPU address A (0..15999
from 8000h) is plane I (A even) or plane II (A odd) at the physical byte A >> 1, the same for planes III / IV;
a cell (row r, column c) is the 8 bytes at A = r*640 + c + line*80; the HW scroll converts the physical byte as
the GDG does (_scroll). The font is read from the emulator's RAM
(FONT = 0800h, 256 glyphs line-major: line k of the code c at FONT + k * 256 + c, src/core/font.asm), so the
decoding checks the drawing, not the font building.

Attributes (screen.asm A_*): plane I = glyph or its inverse, plane III = 00h, the glyph or FFh.
    'n' A_NORM, 'h' A_HI, 'r' A_REV and A_BAR (inverse, plane III 0), 'e' A_EDIT (black on yellow)
In the mono mode an inverse cell reads as 'r'.
The styles of the font (src/inc/fontvar.inc, API_FONT: mdview, term) are decoded too: with styles=True a third list
gives each cell's style as a digit, bit 0 bold, bit 1 italic, bit 2 underlined ('0' plain, '5' bold underlined).

    from vramtext import screen
    text, attrs = screen(emu, sym)        # 25 strings of 80 characters each
    text, attrs, styles = screen(emu, sym, styles=True)
"""
import unicodedata
ROWS, COLS = 25, 80


def _scroll(emu, sym):
    """The VRAM address conversion of the MZ-800 HW scroll (sm800 4-2-5, mz800emu hwscroll_shift_addr): it applies
    to the display and the CPU alike. The own emulator build gives the GDG registers (get_periph_gdg 'hwscroll');
    upstream has it too (after 2.0.6, so the release 2.0.7), the release 2.0.6 not: then the core's own record
    (scr_srow, scr_sofmax, scr_sof) stands in."""
    try:
        h = emu.call('get_periph_gdg').get('hwscroll')
    except Exception:
        h = None
    if h is None and 'scr_sof' in sym:
        sofmax = emu.word(sym['scr_sofmax'])
        sof = emu.word(sym['scr_sof'])
        row = emu.byte(sym['scr_srow'])
        sw = sofmax // 40 * 5
        h = {'enabled': bool(sofmax and sof), 'ssa': row * 5, 'sea': row * 5 + sw, 'sw': sw, 'sof': sof}
    if not h or not h.get('enabled'):
        return lambda a: a
    ssa, sea, sw, sof = h['ssa'] << 6, h['sea'] << 6, h['sw'] << 6, h['sof'] << 3

    def shift(a):
        if ssa <= a < sea:
            return a + sof - sw if a >= sea - sof else a + sof
        return a
    return shift


def _planes(emu, sym):
    raw = [emu.region('vram_phys_plane', 0, 8000, p) for p in range(4)]
    shift = _scroll(emu, sym)
    lin_a = bytearray(16000)       # plane I / II as the CPU sees them (= as shown)
    lin_b = bytearray(16000)       # plane III / IV
    for a in range(16000):
        p = shift(a >> 1)
        lin_a[a] = raw[1 if a & 1 else 0][p]
        lin_b[a] = raw[3 if a & 1 else 2][p]
    return lin_a, lin_b


def glyphs(emu, sym, font_addr=None):
    """The 256 glyphs of the manager's font as 8 bytes each (line 0 first)."""
    font_addr = font_addr if font_addr is not None else sym.get('FONT', 0x0800)
    font = emu.mem(font_addr, 2048)
    return [bytes(font[k * 256 + c] for k in range(8)) for c in range(256)]


# the box drawing, blocks and shades: as they are in every style (gentermtab.py tt_graph)
GRAPH = {c for c in range(0x80, 0x100) if unicodedata.name(bytes([c]).decode('cp852'), '').startswith(
    ('BOX DRAWINGS', 'LIGHT SHADE', 'MEDIUM SHADE', 'DARK SHADE', 'FULL BLOCK', 'LOWER HALF BLOCK',
     'UPPER HALF BLOCK', 'BLACK SQUARE'))}


def styled(g, style, ch=0x41):
    """The glyph g (8 bytes) in the style (bit 0 bold, 1 italic, 2 underlined) as fontvar.inc makes it."""
    g = list(g)
    if ch not in GRAPH:
        if style & 2:
            g = [(b << 1) & 0xFF if k < 3 else (b >> 1 if k > 4 else b) for k, b in enumerate(g)]
        if style & 1:
            g = [b | b >> 1 for b in g]
    if style & 4:
        g[7] = 0xFF
    return bytes(g)


def screen(emu, sym, font_addr=None, styles=False):
    """Decode the live screen. Characters not found in the font come out as '?' (code 3Fh)."""
    font = glyphs(emu, sym, font_addr)
    table = {}
    for st in range(7, -1, -1):            # the styles, then the plain glyphs: plain wins; inverse first, then
        for ch in range(255, -1, -1):      # normal; the lowest code wins
            table[bytes(b ^ 0xFF for b in styled(font[ch], st, ch))] = (ch, True, st)
        for ch in range(255, -1, -1):
            table[styled(font[ch], st, ch)] = (ch, False, st)
    for st in range(7, -1, -1):            # a blank cell: a space (not the empty codes 00h-1Fh)
        g = styled(bytes(8), st, 0x20)
        table[bytes(b ^ 0xFF for b in g)] = (0x20, True, st)
        table[g] = (0x20, False, st)
    pa, pb = _planes(emu, sym)
    text, attrs, sts = [], [], []
    for r in range(ROWS):
        line, al, sl = [], [], []
        for c in range(COLS):
            base = r * 640 + c
            cell = bytes(pa[base + i * 80] for i in range(8))
            col = bytes(pb[base + i * 80] for i in range(8))
            ch, inv, st = table.get(cell, (0x3F, False, 0))
            if col == cell and any(col):
                a = 'e' if inv else 'h'     # A_EDIT (black on yellow) / A_HI
            elif col == bytes([0xFF] * 8):
                a = 'b'
            else:
                a = 'r' if inv else 'n'
            line.append(chr(ch) if ch < 0x80 else bytes([ch]).decode('cp852'))
            al.append(a)
            sl.append(str(st))
        text.append(''.join(line))
        attrs.append(''.join(al))
        sts.append(''.join(sl))
    return (text, attrs, sts) if styles else (text, attrs)
