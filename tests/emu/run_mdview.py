"""Module mdview (Markdown; V, F3 or CR on an .md file): headings (H1, H2 underlined), paragraphs wrapped at the words,
lists with bullets and the hanging indent, nested and numbered ones, a quote with its bar, a code block, a rule, a
table with its columns, UTF-8 Czech in the font's CP852; bold and links yellow, code black on yellow; the fonts:
headings and **bold** bold, *italic* and _italic_ italic (snake_case and a lone * stay), ***both***, links
underlined (src/inc/fontvar.inc; vramtext decodes them); LEFT, RIGHT a
page; TAB chooses the next link (a bar; off the screen: the screen moves to it), SHIFT+TAB the previous one, CR opens
it (another page, ESC back; an #anchor: its heading); a file over 24 KB goes to the viewer as text.

    python tests/emu/run_mdview.py      (after build.cmd)
"""
from common import DEV_EMU, Emu, SYM, check, finish, fresh_sd, idle, press, screen, skip_cloud, start

TBF_NOFX = 2

A = '''# Unicard Manager

The **manager** of the card: a paragraph long enough to be wrapped at the words, with `code` and a [link to B](B.MD) and more words after it, so that it goes on to the next line.

## Keys

- the first item
- the second item, long enough to be wrapped at the words onto the next line with the hanging indent
  - a nested one
1. numbered
2. two

> a quote that is long enough to wrap onto a second line of the screen, the bar on both lines

```
code  as it is
```

---

| Key | What it does |
|-----|--------------|
| `F3` | view |
| ESC | back |

Čeština: žluťoučký kůň úpěl ďábelské ódy. [Keys](#keys)
'''.replace('\n', '\r\n').encode('utf-8')
B = b'# Page B\r\n\r\nBack by ESC. *italic* and _italic_, ***both***, snake_case_name stays, a * star.\r\n'
B_LINE = 'Back by ESC. italic and italic, both, snake_case_name stays, a * star.'
BIG = (b'# Big\r\n\r\n' + b'A line of the big file.\r\n' * 1200)


def files():
    return {'DOC/A.MD': A, 'DOC/B.MD': B, 'DOC/C.MD': BIG}


def run(rev2):
    p = 'rev2: ' if rev2 else ''
    with Emu(unicard_sd=fresh_sd('sd-test-md', extra=files()), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'CR')                    # DOC
        press(emu, 'DOWN')                  # A.MD
        press(emu, 'CR')
        text, attrs, st = screen(emu, SYM, styles=True)
        check(p + 'the fonts: the heading bold, **manager** bold, the link underlined', st[1][:7] + st[1][8:15] == '1' * 14
              and st[4][:4] == '0000' and st[4][4:11] == '1' * 7 and st[4][11] == '0'
              and st[5][16:25] == '4' * 9 and st[5][25] == '0', repr((st[1][:16], st[4][:12], st[5][:26])))
        check(p + 'the path at the top', text[0].startswith(' /DOC/A.MD'), repr(text[0]))
        check(p + 'H1 underlined', text[1].rstrip() == 'Unicard Manager' and text[2].rstrip() == '═' * 15,
              repr(text[1:3]))
        check(p + 'the paragraph wrapped at the words', [l.rstrip() for l in text[4:7]] == [
            'The manager of the card: a paragraph long enough to be wrapped at the words,',
            'with code and a link to B and more words after it, so that it goes on to the',
            'next line.'], repr(text[4:7]))
        check(p + 'bold yellow, code black on yellow, the link yellow', attrs[4][4:11] == 'h' * 7
              and attrs[5][5:9] == 'e' * 4 and attrs[5][16:25] == 'h' * 9, repr((attrs[4][:12], attrs[5][:26])))
        check(p + 'H2 underlined', text[8].rstrip() == 'Keys' and text[9].rstrip() == '─' * 4, repr(text[8:10]))
        check(p + 'the list: bullets, the hanging indent, nested, numbered', [l.rstrip() for l in text[11:17]] == [
            '■ the first item',
            '■ the second item, long enough to be wrapped at the words onto the next line',
            '  with the hanging indent', '  ■ a nested one', '1. numbered', '2. two'], repr(text[11:17]))
        check(p + 'the quote: its bar on both lines', text[18].startswith('│ a quote')
              and text[19].rstrip() == '│ on both lines', repr(text[18:20]))
        check(p + 'the code block as it is', text[21].rstrip() == '  code  as it is', repr(text[21]))
        check(p + 'the rule', text[23] == '─' * 80, repr(text[23]))
        check(p + 'the keys', text[24].startswith(' ESC back  arrows, LEFT, RIGHT page  TAB, SHIFT+TAB link'),
              repr(text[24]))
        # LEFT, RIGHT: a page
        press(emu, 'RIGHT')
        text = screen(emu, SYM)[0]
        check(p + 'RIGHT: a page down (the last one)', text[1].rstrip() != 'Unicard Manager'
              and text[23].startswith('Čeština'), repr([text[1], text[23]]))
        press(emu, 'LEFT')
        check(p + 'LEFT: a page up', screen(emu, SYM)[0][1].rstrip() == 'Unicard Manager')
        # TAB over the whole page: the first link, the last one (off the screen: it moves), SHIFT+TAB back
        press(emu, 'TAB')
        attrs = screen(emu, SYM)[1]
        check(p + 'TAB: the bar on the first link', attrs[5][16:25] == 'r' * 9, repr(attrs[5][:30]))
        press(emu, 'TAB')
        text, attrs = screen(emu, SYM)
        check(p + 'TAB: the next link below the screen, the screen moved to it',
              text[23].startswith('Čeština') and attrs[23][42:46] == 'rrrr', repr([text[23], attrs[23][:50]]))
        press(emu, 'TAB')
        check(p + 'TAB after the last link: it stays', screen(emu, SYM)[1][23][42:46] == 'rrrr')
        press(emu, 'TAB', shift=True)
        text, attrs = screen(emu, SYM)
        check(p + 'SHIFT+TAB: the link above the screen, on the first row', attrs[1][16:25] == 'r' * 9
              and 'link to B' in text[1], repr([text[1], attrs[1][:30]]))
        press(emu, 'LEFT', shift=True)
        check(p + 'SHIFT+LEFT: the start', screen(emu, SYM)[0][1].rstrip() == 'Unicard Manager')
        for _ in range(9):
            press(emu, 'DOWN')
        text = screen(emu, SYM)[0]
        check(p + 'DOWN: scrolled 9 lines, the last page (the code block on row 12)',
              text[12].rstrip() == '  code  as it is', repr(text[12]))
        check(p + 'the table: its columns, closed at the top and the bottom', [l.rstrip() for l in text[16:22]] == [
            '┌─────┬──────────────┐', '│ Key │ What it does │', '├─────┼──────────────┤', '│ F3  │ view         │',
            '│ ESC │ back         │', '└─────┴──────────────┘'], repr(text[16:22]))
        check(p + 'UTF-8 Czech in CP852', text[23].rstrip() == 'Čeština: žluťoučký kůň úpěl ďábelské ódy. Keys',
              repr(text[23]))
        # the anchor: SHIFT+TAB from the bottom chooses the last link (Keys), CR: its heading on the top
        press(emu, 'TAB', shift=True)
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check(p + '#anchor: the heading on the top', text[1].rstrip() == 'Keys' and text[2].rstrip() == '────',
              repr(text[1:3]))
        press(emu, 'LEFT', shift=True)      # the start
        check(p + 'SHIFT+LEFT: the start', screen(emu, SYM)[0][1].rstrip() == 'Unicard Manager')
        press(emu, 'TAB')                   # the first link
        attrs = screen(emu, SYM)[1]
        check(p + 'TAB: the bar on the first link', attrs[5][16:25] == 'r' * 9, repr(attrs[5][:30]))
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check(p + 'CR: the linked page', text[0].startswith(' /DOC/B.MD') and text[1].rstrip() == 'Page B', repr(text[:2]))
        text, attrs, st = screen(emu, SYM, styles=True)
        want = ''.join('2' if 13 <= i < 19 or 24 <= i < 30 else '3' if 32 <= i < 36 else '0'
                       for i in range(len(B_LINE)))
        check(p + 'italic * and _, bold italic ***, snake_case and a lone * as they are',
              text[4].rstrip() == B_LINE and st[4][:len(B_LINE)] == want, repr((text[4], st[4][:len(B_LINE)], want)))
        press(emu, 'ESC')
        text = screen(emu, SYM)[0]
        check(p + 'ESC: back on the page before', text[0].startswith(' /DOC/A.MD'), repr(text[0]))
        press(emu, 'ESC')
        text = screen(emu, SYM)[0]
        check(p + 'ESC: the browser', text[24].startswith('Path: /DOC'), repr(text[24]))
        # over 24 KB: the viewer as text
        press(emu, 'DOWN')
        press(emu, 'DOWN')                  # C.MD
        press(emu, 'F3')
        text = screen(emu, SYM)[0]
        check(p + 'big: a message', any('Over 18 KB: shown as text.' in l for l in text), repr(text[10:14]))
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check(p + 'big: the viewer as text', '/DOC/C.MD' in text[0] and 'TEXT' in text[0], repr(text[0]))
        press(emu, 'ESC')
        check(p + 'back in the browser', screen(emu, SYM)[0][24].startswith('Path: /DOC'))


def main():
    run(False)
    if DEV_EMU:
        run(True)
    finish()


if __name__ == '__main__':
    main()
