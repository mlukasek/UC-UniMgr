"""Tables of the module term (src/mod/term): what a BBS or a Unix host sends -> the codes of the core's font (CP852).

    python tools/gentermtab.py build/gen/termtab.inc

  tt_cp437   128 B: CP437 80h-FFh (the bytes that are not UTF-8: ANSI-BBS)
  tt_lat     224 B: U+00A0-U+017F (Latin-1 and Latin Extended-A: Czech, Slovak, German ...)
  tt_box     160 B: U+2500-U+259F (box drawing, blocks, shades)
  tt_misc    pairs (DW code point, DB code), ended by DW 0: quotes, dashes, arrows ...
  tt_graph   the codes of the box drawing, the blocks and the shades, ended by 0: they stay as they are in the bold,
             italic and underlined fonts (src/inc/fontvar.inc; ANSI art: a bold shade would be a full block)
What CP852 does not have becomes the nearest glyph it has (a double line single, a mixed corner the double one, an
accent the letter without it), else '?'.
"""
import sys
import unicodedata

QUESTION = 0x3F


def cp852(ch):
    try:
        return ch.encode('cp852')[0]
    except UnicodeEncodeError:
        return None


# Box drawing that CP852 lacks: the nearest one it has (CP852 keeps the single and the double lines, the shades
# and the full, lower and upper blocks; the mixed single/double ones and the half blocks are letters there).
BOX = {
    '╒': '╔', '╓': '╔', '╕': '╗', '╖': '╗', '╘': '╚', '╙': '╚', '╛': '╝', '╜': '╝',
    '╞': '╠', '╟': '╠', '╡': '╣', '╢': '╣', '╤': '╦', '╥': '╦', '╧': '╩', '╨': '╩',
    '╪': '╬', '╫': '╬', '▌': '█', '▐': '█', '━': '─', '┃': '│', '┏': '┌', '┓': '┐',
    '┗': '└', '┛': '┘', '┣': '├', '┫': '┤', '┳': '┬', '┻': '┴', '╋': '┼', '╭': '┌', '╮': '┐',
    '╯': '┘', '╰': '└', '╴': '─', '╶': '─', '╵': '│', '╷': '│', '▀': '▀', '▄': '▄',
    '■': '■', '▬': '■', '▲': '^', '►': '>', '▼': 'v', '◄': '<', '○': 'o', '●': 'o', '◘': '█',
    '◙': '█', '░': '░', '▒': '▒', '▓': '▓', '█': '█',
}
MISC = {
    '‘': "'", '’': "'", '‚': "'", '‛': "'", '“': '"', '”': '"', '„': '"', '‟': '"', '‹': '<', '›': '>',
    '–': '-', '—': '-', '―': '-', '‐': '-', '‑': '-', '…': '.', '•': 'o', '·': '.', '′': "'", '″': '"',
    '←': '<', '→': '>', '↑': '^', '↓': 'v', '↔': '-', '↕': '|', '▲': '^', '►': '>', '▼': 'v', '◄': '<',
    '■': '■', '□': '■', '▪': '■', '▫': '■', '○': 'o', '●': 'o', '◘': '█', '◙': '█', '♠': '*', '♣': '*',
    '♥': '*', '♦': '*', '☺': ':', '☻': ':', '♪': 'd', '♫': 'd', '☼': '*', '♂': 'm', '♀': 'f', '‼': '!',
    '¶': 'P', '§': '§', '⌂': '^', '√': 'v', '∞': '8', '≈': '~', '≡': '=', '±': '+', '≥': '>', '≤': '<',
    '÷': '÷', '°': '°', '∙': '.', 'ⁿ': 'n', '²': '2', '€': 'E', '™': 'T', '⌐': '-', '¬': '¬', '½': '/',
    '¼': '/', '¡': '!', '¿': '?', 'ƒ': 'f', 'α': 'a', 'ß': 'ß', 'Γ': 'G', 'π': 'p', 'Σ': 'S', 'σ': 's',
    'µ': 'u', 'τ': 't', 'Φ': 'F', 'Θ': 'O', 'Ω': 'O', 'δ': 'd', 'φ': 'f', 'ε': 'e', '∩': 'n', '⌠': '(',
    '⌡': ')', '¢': 'c', '£': 'L', '¥': 'Y', '₧': 'P', 'ª': 'a', 'º': 'o',
    '¦': '|', '©': 'c', '®': 'r', '¯': '-', '³': '3', '¹': '1', '¾': '/', 'Æ': 'A', 'Ð': 'Đ', 'Ø': 'O',
    'Þ': 'P', 'æ': 'a', 'ð': 'd', 'ø': 'o', 'þ': 'p', 'Ħ': 'H', 'ħ': 'h', 'ı': 'i', 'Ĳ': 'J', 'ĳ': 'j',
    'ĸ': 'k', 'Ŀ': 'L', 'ŀ': 'l', 'ŉ': 'n', 'Ŋ': 'N', 'ŋ': 'n', 'Œ': 'O', 'œ': 'o', 'Ŧ': 'T', 'ŧ': 't',
    'ſ': 's', '╱': '/', '╲': '\\', '╳': 'X', '▁': '_', '▂': '_', '▃': '▄', '▅': '▄', '▆': '█', '▇': '█',
    '▉': '█', '▊': '█', '▋': '█', '▍': '|', '▎': '|', '▏': '|', '▔': '▀', '▕': '|', '▖': '.', '▗': '.',
    '▘': "'", '▝': "'", '▙': '█', '▛': '█', '▜': '█', '▟': '█', '▚': '▒', '▞': '▒',
}

# The lines of box drawing by the directions in their names (heavy, dashed, arcs and mixed ones too): single or
# double lines of CP852.
LINES = {
    frozenset('UDLR'): '┼╬', frozenset('UDR'): '├╠', frozenset('UDL'): '┤╣', frozenset('DLR'): '┬╦',
    frozenset('ULR'): '┴╩', frozenset('DR'): '┌╔', frozenset('DL'): '┐╗', frozenset('UR'): '└╚',
    frozenset('UL'): '┘╝', frozenset('LR'): '─═', frozenset('UD'): '│║', frozenset('L'): '─═',
    frozenset('R'): '─═', frozenset('U'): '│║', frozenset('D'): '│║',
}


def box_line(ch):
    name = unicodedata.name(ch, '')
    if not name.startswith('BOX DRAWINGS'):
        return None
    words = name.replace(' AND ', ' ').split()[2:]
    d = set()
    for w in words:
        d |= set({'UP': 'U', 'DOWN': 'D', 'LEFT': 'L', 'RIGHT': 'R', 'HORIZONTAL': 'LR', 'VERTICAL': 'UD'}.get(w, ''))
    if 'ARC' in words:
        d = {'DOWN AND RIGHT': set('DR'), 'DOWN AND LEFT': set('DL'), 'UP AND LEFT': set('UL'),
             'UP AND RIGHT': set('UR')}.get(name.split('ARC ')[-1], set())
    pair = LINES.get(frozenset(d))
    if not pair:
        return None
    double = 'DOUBLE' in words and 'SINGLE' not in words and 'DASH' not in words
    return pair[1] if double else pair[0]


def glyph(ch):
    """The font code for the Unicode character ch."""
    for c in (ch, BOX.get(ch), MISC.get(ch), box_line(ch)):
        if c is None:
            continue
        b = cp852(c)
        if b is not None and b >= 0x20:
            return b
    # a letter with an accent CP852 lacks: the letter alone
    base = unicodedata.normalize('NFD', ch)[0]
    if base != ch and base.isascii() and base.isprintable():
        return ord(base)
    return QUESTION


def table(name, codes, comment):
    out = ['%s:                         ; %s' % (name, comment)]
    for i in range(0, len(codes), 16):
        out.append('        defb ' + ', '.join('%03Xh' % c for c in codes[i:i + 16]))
    return out


def main():
    lines = ['; Generated by tools/gentermtab.py, do not edit. The characters of the terminal -> the font (CP852).', '']
    lines += table('tt_cp437', [glyph(bytes([b]).decode('cp437')) for b in range(0x80, 0x100)],
                   'CP437 80h-FFh')
    lines += table('tt_lat', [0x20 if cp == 0xA0 else glyph(chr(cp)) for cp in range(0xA0, 0x180)],
                   'U+00A0-U+017F')
    lines += table('tt_box', [glyph(chr(cp)) for cp in range(0x2500, 0x25A0)], 'U+2500-U+259F')
    lines.append('tt_misc:                        ; DW code point, DB code; DW 0')
    seen = set()
    for ch in list(MISC) + ['▲', '►', '▼', '◄', '■', '○', '●', '◘', '◙']:
        cp = ord(ch)
        if cp in seen or 0xA0 <= cp < 0x180 or 0x2500 <= cp < 0x25A0:
            continue
        seen.add(cp)
        lines.append('        defw %05Xh' % cp + '\n        defb %03Xh' % glyph(ch))
    lines.append('        defw 0')
    graph = [c for c in range(0x80, 0x100) if unicodedata.name(bytes([c]).decode('cp852'), '').startswith(
        ('BOX DRAWINGS', 'LIGHT SHADE', 'MEDIUM SHADE', 'DARK SHADE', 'FULL BLOCK', 'LOWER HALF BLOCK',
         'UPPER HALF BLOCK', 'BLACK SQUARE'))]
    lines += table('tt_graph', graph + [0], 'the box drawing, blocks, shades; 0')
    with open(sys.argv[1], 'w', encoding='ascii', newline='\n') as f:
        f.write('\n'.join(lines) + '\n')


if __name__ == '__main__':
    main()
