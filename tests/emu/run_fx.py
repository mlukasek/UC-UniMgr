"""The animations now and then (src/core/fx.asm, the author 2026-11-14): the logos slide in only at the start;
15 s without a key in the browser, by turns, the MZ-800 logo waves (its columns go up one after another and come
back) or the boat rows its oars; both end with the logos at rest; a key ends one at once; none with TBF_NOFX.

    python tests/emu/run_fx.py      (after build.cmd)
"""
import os
import sys

from common import Emu, SYM, check, finish, fresh_sd, idle, press, start
from vramtext import _planes

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'tools'))
import genlogo  # noqa: E402

TBF_NOFX = 2
FX_AGAIN = SYM.get('FX_AGAIN', 3000)


def logo_area(emu):
    """Planes III/IV of the MZ-800 logo (lines 0-18, columns 0-15) and of the boat (lines 172-199, columns 70-79)."""
    _, b = _planes(emu, SYM)
    mz = bytes(b[line * 80 + c] for line in range(19) for c in range(16))
    boat = bytes(b[line * 80 + c] for line in range(172, 200) for c in range(70, 80))
    return mz, boat


def boat_expected():
    """The boat of data/logos.txt, every pixel twice (sharp_init doubles the half-width logo at start)."""
    _, rows, _ = genlogo.read(os.path.join(genlogo.ROOT, 'data', 'logos.txt'))['sharp']
    return bytes(b for r in rows for b in genlogo.to_bytes(''.join(c * 2 for c in r)))


def trigger(emu):
    emu.poke(SYM['fx_idle'], (FX_AGAIN - 2).to_bytes(2, 'little'))
    emu.run(4)
    return emu.byte(SYM['fx_anim'])


def main():
    with Emu(unicard_sd=fresh_sd('sd-test-fx')) as emu:
        check('core running (colour)', start(emu, tb_flags=TBF_NOFX))
        idle(emu)
        check('colour', emu.byte(SYM['scr_color']) != 0)
        rest = logo_area(emu)
        check('the logos are drawn', any(rest[0]) and any(rest[1]))
        check('the boat as in data/logos.txt (doubled at start)', rest[1] == boat_expected())
        check('TBF_NOFX: no animation after a minute', trigger(emu) == 0 and emu.byte(SYM['fx_state']) == 0)
        emu.poke(SYM['tb_flags'], bytes([0]))

        check('a minute without a key: the wave of the MZ-800 logo', trigger(emu) == 1)
        emu.run(30)
        mid = logo_area(emu)
        check('the wave moves the MZ-800 logo, the boat stays', mid[0] != rest[0] and mid[1] == rest[1])
        emu.run(80)
        check('the wave ends: the logo at rest, no slide-in again', emu.byte(SYM['fx_anim']) == 0
              and logo_area(emu) == rest and emu.byte(SYM['fx_state']) == 0)

        check('the next time: the oars', trigger(emu) == 2)
        seen = set()
        for _ in range(30):
            emu.run(3)
            seen.add(logo_area(emu)[1])
        check('the oars move (10 pictures), the MZ-800 logo stays', len(seen) >= 10
              and logo_area(emu)[0] == rest[0], str(len(seen)))
        for _ in range(20):
            if emu.byte(SYM['fx_anim']) == 0:
                break
            emu.run(5)
        check('the oars end: the boat at rest', emu.byte(SYM['fx_anim']) == 0 and logo_area(emu) == rest)

        check('by turns: the wave again', trigger(emu) == 1)
        emu.run(20)
        press(emu, 'DOWN')
        check('a key ends it at once, the logo at rest', emu.byte(SYM['fx_anim']) == 0 and logo_area(emu) == rest)
    finish()


if __name__ == '__main__':
    main()
