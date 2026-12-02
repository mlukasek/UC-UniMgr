"""Modules handing a file to each other (CI_NEXT: V, TAB) must not leave the base screen's routine (ui_base) of the
module before in the slot: the author's card 2026-11-25: ftp:/pc/games/highway.mzf, SHIFT+V (prog), TAB a few times
(view text, hex, prog): prog opened the file from ftp:, the core's window of the download repainted the base by
jumping to view's repaint routine, now in the middle of prog's data; that wrote into the core's code (mod_load) and
every module after it was "Cannot load the module." until a reset. The core (mod_load) now sets a blank base when
ui_base points into the slot.

    - the SD card (both emulators): V on a program, TAB to text, hex, back to the program: ui_base not in the slot;
    - ftp: (the own build, a folder as its server): the author's steps, twice around, then a module still loads.

    python tests/emu/run_handover.py      (after build.cmd)
"""
import os
import shutil

from common import DEV_EMU, ROOT, SYM, Emu, check, finish, fresh_sd, idle, press, screen, skip_cloud, start
from mzemu import load_sym
from run_run import mzf, small

TBF_NOFX = 2
TAG = os.environ.get('UC_TEST_TAG', '')     # (the runs in parallel: their own folders)
MOD_SLOT = 0xC000


def text(emu):
    return screen(emu, SYM)[0]


def has(emu, s):
    return any(s in line for line in text(emu))


def tab(emu, hits):
    """TAB; at each module call (mod_call: loaded, not run yet) the value of ui_base into hits."""
    emu.call('input_press_key', {'key': 'TAB'})
    for f in range(120):
        r = emu.run(1)
        if f == 3:
            emu.call('input_release_key', {'key': 'TAB'})
        if r.get('stopped_by') == 'breakpoint':
            hits.append(emu.word(SYM['ui_base']))
    emu.call('input_release_key', {'key': 'TAB'})
    idle(emu)


def cycle(emu, p, where, n):
    """TAB n times from the program view (text, hex, the program again ...): when the core calls the module handed
    the file, ui_base is not in the slot (a routine of the module before)."""
    bp = emu.call('bp_add', {'addr': SYM['mod_call']})['id']
    bad, calls = [], 0
    for i in range(n):
        hits = []
        tab(emu, hits)
        calls += len(hits)
        bad += [(i, '%04X' % h) for h in hits if h >= MOD_SLOT]
        if has(emu, 'Cannot load the module.'):
            bad.append((i, 'Cannot load'))
            break
    emu.call('bp_remove', {'id': bp})
    check(p + where + ': TAB %d times: %d module calls, ui_base never of the module before' % (n, calls),
          not bad and calls >= 2 * n // 3, repr(bad))       # (text -> hex inside view: no call)


def keys_module(emu, p, where):
    emu.key('ESC')
    emu.run(30)
    idle(emu)
    press(emu, 'H', shift=True)         # Keys (the module help)
    ok = has(emu, 'Cursor keys') and not has(emu, 'Cannot load the module.')
    check(p + where + ': a module loads after it', ok, repr(text(emu)[2:6]))
    press(emu, 'ESC')


def sd(rev2):
    p = 'rev2: ' if rev2 else ''
    with Emu(unicard_sd=fresh_sd('sd-test-handover', extra={'GAMES/game.mzf': small()}), unicard_rev2=rev2) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        skip_cloud(emu, rev2)
        press(emu, 'CR')                # GAMES
        press(emu, 'DOWN')              # game.mzf
        press(emu, 'V', shift=True)
        emu.run(20)
        idle(emu)
        check(p + 'SD: V on a program: the module prog', has(emu, 'Program file'), repr(text(emu)[0]))
        cycle(emu, p, 'SD', 6)
        keys_module(emu, p, 'SD')


def ftp():
    root = os.path.join(ROOT, 'work', 'ftp-handover' + ('-' + TAG if TAG else ''))
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(os.path.join(root, 'pc', 'games'))
    with open(os.path.join(root, 'pc', 'games', 'game.mzf'), 'wb') as f:
        f.write(mzf(bytes(40000), 0x2000, 0x2000))     # (40 KB: the window of the download is shown)
    os.environ['MZ800EMU_UNICARD_FTP'] = root
    try:
        with Emu(unicard_sd=fresh_sd('sd-test-handover'), unicard_rev2=True) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            press(emu, 'DOWN')          # (cloud:) ftp:
            for _ in range(3):          # ftp:/ -> pc -> games
                press(emu, 'CR')
                emu.run(50)
                idle(emu)
                press(emu, 'DOWN')
            check('ftp: on game.mzf', text(emu)[23][1:30].rstrip() == 'game.mzf'
                  and text(emu)[24].startswith('Path: ftp:/pc/games'), repr(text(emu)[23:25]))
            press(emu, 'V', shift=True)
            emu.run(50)
            idle(emu)
            check('ftp: V: the module prog', has(emu, 'Program file'), repr(text(emu)[0]))
            cycle(emu, '', 'ftp', 7)
            check('ftp: the core intact (mod_load)', bytes(emu.mem(SYM['mod_load'], 3)) == bytes([0x32, SYM['mod_cur'] & 0xFF,
                  SYM['mod_cur'] >> 8]), bytes(emu.mem(SYM['mod_load'], 3)).hex())
            keys_module(emu, '', 'ftp')
    finally:
        os.environ.pop('MZ800EMU_UNICARD_FTP', None)


def main():
    sd(False)
    if DEV_EMU:
        sd(True)
        ftp()
    finish()


if __name__ == '__main__':
    main()
