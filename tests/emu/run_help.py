"""The manual (the module mdview, F1 Help, Manual): /unicard/umgr/help/EN/INDEX.MD at first, a link to a page and back
by ESC, L the Czech pages (kept in /unicard/umgr/help.cfg: the next Manual opens them), L English again; every page
of both languages laid out (no page over 24 KB, its links to existing pages).

    python tests/emu/run_help.py      (after build.cmd)
"""
import os
import re

from common import ROOT, Emu, SYM, check, finish, fresh_sd, idle, press, screen, start

TBF_NOFX = 2
HELP = os.path.join(ROOT, 'build', 'sd', 'unicard', 'umgr', 'help')


def pages():
    """The pages of the release: both languages have the same names, a page is under 24 KB, its links exist."""
    langs = sorted(os.listdir(HELP))
    check('the languages EN and CS', langs == ['CS', 'EN'], repr(langs))
    names = {l: sorted(os.listdir(os.path.join(HELP, l))) for l in langs}
    check('the same pages in both', names['EN'] == names['CS'] and 'INDEX.MD' in names['EN'], repr(names))
    for l in langs:
        for n in names[l]:
            data = open(os.path.join(HELP, l, n), 'rb').read()
            check('%s/%s: under 24 KB, UTF-8' % (l, n), len(data) < 0x5F00 and data.decode('utf-8') is not None)
            for t in re.findall(rb'\]\(([^)#]+)', data):
                check('%s/%s: the link %s exists' % (l, n, t.decode()), t.decode() in names[l])


def main():
    pages()
    sd = fresh_sd('sd-test-help')
    cfg = os.path.join(sd, 'unicard', 'umgr', 'help.cfg')
    with Emu(unicard_sd=sd) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'F1')
        text = screen(emu, SYM)[0]
        check('F1: Manual in the Help menu', any(' M Manual' in l for l in text), repr([l for l in text if 'Man' in l]))
        press(emu, 'M')
        text = screen(emu, SYM)[0]
        check('Manual: the English contents', text[0].startswith(' /unicard/umgr/help/EN/INDEX.MD')
              and text[1].rstrip() == 'Unicard Manager 3.0', repr(text[:2]))
        press(emu, 'TAB')
        press(emu, 'CR')
        text = screen(emu, SYM)[0]
        check('the first link: the page of the browser', text[0].startswith(' /unicard/umgr/help/EN/BROWSER.MD')
              and text[1].rstrip() == 'Browsing the SD card', repr(text[:2]))
        press(emu, 'ESC')
        check('ESC: the contents again', screen(emu, SYM)[0][0].startswith(' /unicard/umgr/help/EN/INDEX.MD'))
        press(emu, 'L')
        text = screen(emu, SYM)[0]
        check('L: the Czech contents', text[0].startswith(' /unicard/umgr/help/CS/INDEX.MD')
              and text[6].rstrip() == 'Obsah', repr(text[:7]))
        check('L: help.cfg = CS', os.path.exists(cfg) and open(cfg, 'rb').read() == b'CS')
        press(emu, 'ESC')
        check('ESC: the browser', screen(emu, SYM)[0][24].startswith('Path: /'))
        press(emu, 'F1')
        press(emu, 'M')
        check('Manual again: Czech (help.cfg)', screen(emu, SYM)[0][0].startswith(' /unicard/umgr/help/CS/INDEX.MD'))
        press(emu, 'L')
        check('L: English again', screen(emu, SYM)[0][0].startswith(' /unicard/umgr/help/EN/INDEX.MD')
              and open(cfg, 'rb').read() == b'EN')
        press(emu, 'ESC')
        idle(emu)
    finish()


if __name__ == '__main__':
    main()
