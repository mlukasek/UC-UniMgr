"""Start of the core in the emulator: it runs from the MZ-700 mode and from the MZ-800 IPL state, finds the
Unicard and reads REVD; the emulated card (fw personality uc3 = mk3b 0.26) has no INFO, so the core must fall
back to the legacy mode. Without a card it must start too. With the own emulator build the card with the UC API
rev 2 (the emulator's uc3 v0.37 = the mk3b fw 0.37) must give CAP_INFO + CAP_REV2 + CAP_NET (NET A0h-A9h, the card
always has a relay set; the fork since 2026-11-24) + CAP_CLOUD (the volume cloud:, the fw 0.37 always has it) + CAP_RKEY
(the remote keys, docs/api.md 4.9) + CAP_FTP (the volume ftp:, fw 0.38, docs/api.md 4.10).

    python tests/emu/run_boot.py        (after build.cmd)
"""
from common import DEV_EMU, Emu, SYM, check, finish, fresh_sd, start


def main():
    for native in (False, True):
        mode = 'MZ-800 IPL' if native else 'MZ-700 mode'
        with Emu(unicard_sd=fresh_sd()) as emu:
            check('%s: core running' % mode, start(emu, native))
            check('%s: card present' % mode, emu.byte(SYM['uc_present']) == 1)
            revd = emu.mem(SYM['uc_revd'], 4)
            check('%s: REVD subtype 3, PC type MZ-800' % mode, revd[2] == 3 and revd[3] == 0, revd.hex())
            caps = emu.word(SYM['uc_caps'])
            check('%s: legacy card (no INFO)' % mode, caps == 0, '%04X' % caps)
    if DEV_EMU:
        with Emu(unicard_sd=fresh_sd(), unicard_rev2=True) as emu:
            check('rev2: core running', start(emu))
            caps = emu.word(SYM['uc_caps'])
            check('rev2: CAP_INFO + CAP_REV2 + CAP_NET + CAP_CLOUD + CAP_RKEY + CAP_FTP', caps == 0x00E7, '%04X' % caps)
    with Emu() as emu:                  # no card at all
        check('no card: core running', start(emu))
        check('no card: not present', emu.byte(SYM['uc_present']) == 0)
    finish()


if __name__ == '__main__':
    main()
