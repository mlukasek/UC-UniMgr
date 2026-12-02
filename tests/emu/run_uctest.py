"""The self-test of the Unicard firmware 0.37 (build/uctest.mzf, src/test/uctest.asm) in the emulator with the UC API
rev 2: the manager runs it from PRG/uctest.mzf, the test writes /UCTEST/RESULT.TXT.
The emulator's uc3 v0.37 reports REVD 0.37 and the REV text "MZ800 v0.37" as the card: no test may fail.
/UCTEST/BIG.BIN (1 MB) is there for the big COPY, /UCTEST/HUGE.BIN (2 MB) for the SEEK times; the DNS part is left
out (the emulator's DNSADDR is 0.0.0.0). The cloud: tests get a folder (MZ800EMU_UNICARD_CLOUD) with
featured/Fatty.mzf (STATUS CLOUD = OK then: the folder is there). The WAIT of every command is measured (8253): the lines "  W ... MS name"
must be there, none over 20 ms in the emulator.

    python tests/emu/run_uctest.py      (after build.cmd; only the own build of the emulator has rev 2)
"""
import os
import re

from common import DEV_EMU, ROOT, Emu, check, finish, fresh_sd, idle, press, start

TBF_NOFX = 2
MZF = os.path.join(ROOT, 'build', 'uctest.mzf')
# tests that may fail in the emulator only (till 2026-11-24 REVD and REV: the emulator had its own version)
EMU_ONLY = set()
NTESTS = 49
NWAIT = 39
BIG = bytes((i * 7 + (i >> 8)) & 0xFF for i in range(1 << 20))


def main():
    if not DEV_EMU:
        print('skip: the UC API rev 2 needs the own build of the emulator (MZ800EMU_DIR=work\\emu-dev)')
        finish()
    cloud = os.path.join(ROOT, 'work', 'cloud-uctest-' + os.environ.get('UC_TEST_TAG', ''))
    os.makedirs(os.path.join(cloud, 'featured'), exist_ok=True)
    hdr = bytearray(128)
    hdr[0] = 1
    hdr[1:7] = b'FATTY' + bytes([13])
    hdr[0x12:0x14] = (8577).to_bytes(2, 'little')
    with open(os.path.join(cloud, 'featured', 'Fatty.mzf'), 'wb') as f:
        f.write(bytes(hdr) + bytes(8577))
    os.environ['MZ800EMU_UNICARD_CLOUD'] = cloud
    sd = fresh_sd(extra={'PRG/uctest.mzf': open(MZF, 'rb').read(),
                         'unicard/unicard.cfg': b'[MZ800]\r\nBORDER=0\r\n', 'UCTEST/BIG.BIN': BIG, 'UCTEST/HUGE.BIN': BIG * 2})
    result = os.path.join(sd, 'UCTEST', 'RESULT.TXT')
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'DOWN')
        press(emu, 'UP')
        press(emu, 'DOWN')              # cloud:, PRG
        press(emu, 'CR')                # into PRG
        press(emu, 'DOWN')              # uctest.mzf
        press(emu, 'CR')
        emu.key('Y')
        text = ''
        for _ in range(100):
            emu.run(20)
            if os.path.exists(result):
                text = open(result, 'rb').read().decode('latin-1')
                if 'FAILED ' in text.split('TESTS ')[-1]:
                    break
        check('RESULT.TXT written', 'TESTS ' in text)
        print(text.replace('\r\n', '\n'))
        lines = text.split('\r\n')
        fails = [ln[5:] for ln in lines if ln.startswith('FAIL ')]
        oks = [ln[5:] for ln in lines if ln.startswith('OK   ')]
        check('only the emulator differences fail', set(fails) == EMU_ONLY, repr(fails))
        m = re.search(r'TESTS (\d+), FAILED (\d+)', text)
        check('summary counts', m is not None and int(m.group(1)) == len(oks) + len(fails)
              and int(m.group(2)) == len(fails), m.group(0) if m else '')
        check('all %d tests ran' % NTESTS, len(oks) + len(fails) == NTESTS, str(len(oks) + len(fails)))
        left = sorted(os.listdir(os.path.join(sd, 'UCTEST')))
        check('test files removed', left == ['BIG.BIN', 'HUGE.BIN', 'RESULT.TXT', 'UNICARD.BAK'], repr(left))
        waits = [ln for ln in lines if ln.startswith('  W ') and not ln.startswith('  W =')]
        check('WAIT measured for %d commands' % NWAIT, len(waits) == NWAIT, str(len(waits)))
        check('no WAIT over 20 ms in the emulator', 'WAIT OVER 20 MS:' not in text)
        check('SEEK times in HUGE.BIN', any(ln.endswith('SEEK BACK TO END - 1 MB') for ln in waits))
        hist = [ln for ln in lines if ln.startswith('  STATUS READS IN COPY: <10 MS ')]
        check('status reads during the copy counted', len(hist) == 1 and int(hist[0].split()[-1]) >= 2, repr(hist))
        nxt = lines[lines.index(hist[0]) + 1] if hist else ''
        check('none over 10 ms in the emulator', nxt == '  10-20 MS 0, 20-40 MS 0, >40 MS 0', repr(nxt))
        check('big copy: size and time printed', '     BIG.BIN 1048576 B IN ' in text)
        check('no DNS without a DNS server', 'NO LINK OR DNS SERVER, NO DNS' in text)
        cfg = open(os.path.join(sd, 'unicard', 'unicard.cfg'), 'rb').read()
        check('unicard.cfg without the test key', b'UCTEST' not in cfg, repr(cfg))
        check('unicard.cfg backup', open(os.path.join(sd, 'UCTEST', 'UNICARD.BAK'), 'rb').read()
              == b'[MZ800]\r\nBORDER=0\r\n')
    finish()


if __name__ == '__main__':
    main()
