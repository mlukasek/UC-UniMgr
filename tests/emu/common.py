"""Shared helpers of the emulator tests: paths, check(), a fresh SD card, the start of the core."""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, 'tools', 'emu'))
from mzemu import EMU_DIR, Emu, load_sym  # noqa: E402,F401
from vramtext import screen  # noqa: E402,F401

MZF = os.path.join(ROOT, 'build', 'umgr800.mzf')
SYM = load_sym(os.path.join(ROOT, 'build', 'umgr800.sym'))
# The version of the manager ("3.0 beta 1"), as the core and Info include it (src/inc/version.inc)
with open(os.path.join(ROOT, 'src', 'inc', 'version.inc'), encoding='utf-8') as _f:
    VERSION = re.search(r"defb\s+'([^']*)'", _f.read()).group(1)

# The own build of the emulator (tools/emu/devemu.py, branch uc-api-rev2 of ..\mz800emu-fork) closes the gaps of
# the release (2.0.7) in the Unicard emulation (docs/vyvoj.md): CP852 names, MOUNT writes the cfg, RTC set ...
DEV_EMU = os.path.exists(os.path.join(EMU_DIR, 'VERSION.txt'))

_failed = [0]


def check(name, cond, info=''):
    print('%-4s %s %s' % ('ok' if cond else 'FAIL', name, info))
    if not cond:
        _failed[0] += 1
    return cond


def finish():
    print('%d failed' % _failed[0])
    sys.exit(1 if _failed[0] else 0)


def fresh_sd(name='sd-test', extra=None):
    """work/<name> = copy of build/sd; extra: {relative path: bytes} files added to it. With UC_TEST_TAG
    (tools/runtests.py) work/<name>-<tag>: tests running side by side do not share their SD cards."""
    tag = os.environ.get('UC_TEST_TAG', '')
    sd = os.path.join(ROOT, 'work', name + '-' + tag if tag else name)
    if os.path.isdir(sd):
        shutil.rmtree(sd)
    shutil.copytree(os.path.join(ROOT, 'build', 'sd'), sd)
    dis = os.path.join(sd, 'unicard', 'umgr', 'disabled')     # the development modules (diag, busload): on in tests
    for f in os.listdir(dis) if os.path.isdir(dis) else []:
        shutil.move(os.path.join(dis, f), os.path.join(sd, 'unicard', 'umgr', f))
    for rel, data in (extra or {}).items():
        p = os.path.join(sd, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f:
            f.write(data)
    return sd


def start(emu, native=True, tb_flags=0, frames=300):
    """Load and start the core, wait until its main loop runs. Returns True when it does."""
    emu.load_mzf(MZF)
    emu.poke(SYM['tb_flags'], bytes([tb_flags]))
    exec_addr = 0x2000
    if native:
        from mzemu import NATIVE_STUB, NATIVE_STUB_ADDR
        emu.poke(NATIVE_STUB_ADDR, NATIVE_STUB[:-2] + exec_addr.to_bytes(2, 'little'))
        emu.set_pc(NATIVE_STUB_ADDR)
    else:
        emu.set_pc(exec_addr)
    for _ in range(frames // 10):
        emu.run(10)
        if emu.byte(SYM['core_state']) == 1:
            return True
    return False


def idle(emu, limit=300):
    """Run until the main loop runs again (frame_cnt counts once per loop; a long drawing stops it)."""
    for _ in range(limit // 5):
        f0 = emu.word(SYM['frame_cnt'])
        emu.run(5)
        if (emu.word(SYM['frame_cnt']) - f0) & 0xFFFF >= 4:
            return True
    return False


def press(emu, name, shift=False):
    """Press a key (emulator name), optionally with SHIFT, and wait until the core is idle again."""
    if shift:
        emu.call('input_press_key', {'key': 'SHIFT'})
    emu.key(name)
    if shift:
        emu.call('input_release_key', {'key': 'SHIFT'})
    return idle(emu)


def skip_cloud(emu, rev2=True):
    """Past "cloud:" in the root. The UC API rev 2 of the own emulator build is the mk3b fw 0.37, which always has the
    volume cloud: (the UC flag 80h, also without the network): the browser shows it first in the root, so a test that
    walks the SD card's root moves the cursor one down first. Nothing without rev 2."""
    if rev2:
        press(emu, 'DOWN')


def alt(emu, letter):
    """ALPHA+letter (a command, docs/ovladani-navrh.md) and wait until the core is idle again."""
    emu.call('input_press_key', {'key': 'ALPHA'})
    emu.run(2)
    emu.key(letter)
    emu.call('input_release_key', {'key': 'ALPHA'})
    return idle(emu)


def type_text(emu, text):
    """Type ASCII text key by key (press 3 frames, release 3 frames: input_send_keys of the emulator repeats keys)
    and wait until the core is idle again. The manager has small letters without SHIFT (src/core/kbd.asm), the
    emulator's ASCII keys follow the Sharp (small = SHIFT): letters go by their key name here."""
    for ch in text:
        if ch.isalpha() and ch.isascii():
            if ch.isupper():
                emu.call('input_press_key', {'key': 'SHIFT'})
            emu.key(ch.upper(), frames=3, gap=3)
            if ch.isupper():
                emu.call('input_release_key', {'key': 'SHIFT'})
                emu.run(2)
        else:
            emu.key(ch, frames=3, gap=3)
    return idle(emu)
