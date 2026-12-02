"""Screenshots of the manager for the README (docs/img/*.png, the author 2026-11-16: "připrav nějaké z manažeru i
z modulů, ale zvětši je vertikálně 2x ... jako na obrazovce").

The own build of the emulator (UC API rev 2, the cloud, MemExt PEHU) with a copy of a sample SD card (its folders
DSK, MZF, MZQ, MZR, romwbw and README.txt; never its /unicard: settings, passwords). The emulator's card reports
the firmware 0.26: the version shown is set to 0.34 in the memory of the core (uc_revd, title_buf), as the card
of the release. Each picture: the 640x200 screen, every line twice (640x400, as on a monitor), a black margin.
Needs Pillow (not a build or a test tool).

    python tools/emu/readme_shots.py SAMPLE_SD [--keep]       (after build.cmd; MZ800EMU_DIR: the own build)
"""
import os
import shutil
import stat
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, 'tests', 'emu'))
os.environ.setdefault('MZ800EMU_DIR', os.path.join(ROOT, 'work', 'emu-dev'))
from PIL import Image  # noqa: E402
from common import SYM, Emu, alt, fresh_sd, idle, press, screen, start, type_text  # noqa: E402

DIRS = ('DSK', 'MZF', 'MZQ', 'MZR', 'romwbw')
FILES = ('README.txt',)
OUT = os.path.join(ROOT, 'docs', 'img')
RAW = os.path.join(ROOT, 'work', 'shots')
X0, Y0, W, H = 154, 46, 640, 200       # the screen in the emulator's picture (928 x 288 with the border)
MARGIN = 16

APPS = b"""; the applications of F2 Apps (docs/ovladani.md)
[Bad Apple MZ-800 demo]
RAM-RO: /MZR/bad_apple_MZ800.mzr
RUN: /MZF/bad_apple_MZ.mzf

[Bad Apple MZ-700 demo]
RAM-RO: /MZR/bad-apple-700.mzr
RUN: /MZF/badapple700.mzf

[Madonna demo]
RAM-RO: /MZR/madonna2.mzr
RUN: /MZF/madonna2.mzf

[CP/M 4.1 from the floppy]
A: /DSK/CPMv41 System.dsk
B: /DSK/CPMv41 Programy CPM1 COM.dsk
REBOOT

[MZ-800 BASIC]
RUN: /MZF/BASIC_1Z-016A.mzf
"""


def writable(top):
    """Read-only files (the attribute of RAM-RO images) as writable: else they cannot be removed on Windows."""
    for d, _, names in os.walk(top):
        for n in names:
            os.chmod(os.path.join(d, n), stat.S_IREAD | stat.S_IWRITE)


def sd_copy(sample):
    old = os.path.join(ROOT, 'work', 'sd-shots')
    if os.path.isdir(old):
        writable(old)
    sd = fresh_sd('sd-shots', extra={'unicard/umgr/apps.cfg': APPS.replace(b'\n', b'\r\n'),
                                     'unicard/fd0.cfg': b'/DSK/CPMv41 System.dsk',
                                     'unicard/fd1.cfg': b'/DSK/CPMv41 Programy CPM1 COM.dsk',
                                     'unicard/ramdisc.cfg': b'/MZR/bad_apple_MZ800.mzr',
                                     'unicard/qd.cfg': b'/MZQ/qdtestbas.mzq'})
    for d in DIRS:
        shutil.copytree(os.path.join(sample, d), os.path.join(sd, d))
    for f in FILES:
        shutil.copyfile(os.path.join(sample, f), os.path.join(sd, f))
    writable(sd)
    return sd


def fw034(emu):
    """The firmware shown as 0.34 (the emulator's card says 0.26): REVD minor, the title."""
    emu.poke(SYM['uc_revd'] + 1, bytes([34]))
    tb = emu.mem(SYM['title_buf'], 48)
    i = tb.find(b'0.26')
    if i >= 0:
        emu.poke(SYM['title_buf'] + i + 2, b'34')


def shot(emu, name):
    raw = os.path.join(RAW, name + '.png')
    emu.screenshot(raw)
    im = Image.open(raw).convert('RGB').crop((X0, Y0, X0 + W, Y0 + H)).resize((W, H * 2), Image.NEAREST)
    out = Image.new('RGB', (W + 2 * MARGIN, H * 2 + 2 * MARGIN), (0, 0, 0))
    out.paste(im, (MARGIN, MARGIN))
    out.save(os.path.join(OUT, name + '.png'), optimize=True)
    print('docs/img/%s.png' % name)


def root(emu):
    for _ in range(3):
        press(emu, 'BREAK')


def into(emu, name):
    """From the current directory into the entry name (typed; the search ignores the case)."""
    type_text(emu, name.lower())
    press(emu, 'CR')
    idle(emu)


def until(emu, cond, frames=400, step=5):
    for _ in range(frames // step):
        if cond():
            return True
        emu.run(step)
    return cond()


def copy_pct(emu):
    """The percent of the progress bar of a copy when it is drawn whole, else -1."""
    for line in screen(emu, SYM)[0]:
        if ' % ' in line and '?' not in line and '░' in line:
            word = line.split(' % ')[0].split()
            if word and word[-1].isdigit():
                return int(word[-1])
    return -1


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    sd = sd_copy(sys.argv[1])
    cloud = os.path.join(ROOT, 'work', 'cloud-shots')     # the cloud: (the own build serves this folder)
    os.makedirs(os.path.join(cloud, 'featured'), exist_ok=True)
    os.environ['MZ800EMU_UNICARD_CLOUD'] = cloud
    os.environ.pop('MZ800EMU_UNICARD_CLOUD_STATE', None)   # CLOUD=OK: the cloud pictogram
    with Emu(unicard_sd=sd, unicard_rev2=True, memext='PEHU') as emu:
        start(emu, tb_flags=2)
        idle(emu)
        emu.run(250)                    # the network up (its pictogram left of the clock)
        t0 = time.time()                # and the cloud (the card's STATUS, read every few seconds)
        while emu.byte(SYM['cloud_state']) != 1 and time.time() - t0 < 10:
            emu.run(25)
        fw034(emu)
        press(emu, 'F2')                # a menu over the browser and back: the title drawn again (0.34)
        press(emu, 'BREAK')
        into(emu, 'MZF')
        type_text(emu, 'fl')            # Flappy.mzf: its MZF header on the detail row
        emu.run(80)                     # the search over ("Find: fl" gone)
        shot(emu, 'browser')
        press(emu, 'F2')
        shot(emu, 'apps')
        press(emu, 'BREAK')
        press(emu, 'CR', shift=True)    # the context menu
        shot(emu, 'context')
        press(emu, 'BREAK')
        alt(emu, 'U')
        shot(emu, 'mounts')
        press(emu, 'BREAK')
        # the file manager: /MZF and /DSK; a copy of a big image with its progress bar
        alt(emu, 'F')
        press(emu, 'TAB')
        type_text(emu, 'dsk')
        press(emu, 'CR')
        press(emu, 'TAB')
        shot(emu, 'fileman')
        press(emu, 'BREAK')             # left: the root, then /MZR, bad-apple-700.mzr (16 MB)
        into(emu, 'MZR')
        type_text(emu, 'bad')           # bad-apple-700.mzr ('-' in the file manager: unmark by a mask)
        press(emu, 'F5')
        press(emu, 'CR')
        until(emu, lambda: 30 <= copy_pct(emu) <= 70, 2000, 2)
        shot(emu, 'copy')
        press(emu, 'BREAK')
        idle(emu)
        press(emu, 'CR')
        press(emu, 'F5', shift=True)    # F10: back to the browser
        idle(emu)
        # the contents of images: a CP/M floppy, the RAM file of MZ-800 BASIC
        root(emu)
        into(emu, 'DSK')
        type_text(emu, 'cpmv41 progr')
        alt(emu, 'V')                   # V: the best viewer (the DSK contents)
        until(emu, lambda: screen(emu, SYM)[0][24].startswith(' Lines'))
        shot(emu, 'dskview')
        press(emu, 'BREAK')
        root(emu)
        into(emu, 'MZR')
        type_text(emu, 'ramb')
        alt(emu, 'V')
        until(emu, lambda: screen(emu, SYM)[0][24].startswith(' Lines'))
        shot(emu, 'mzrview')
        press(emu, 'BREAK')
        # the viewer
        root(emu)
        type_text(emu, 'readme')
        press(emu, 'CR')
        emu.run(20)
        shot(emu, 'view')
        press(emu, 'BREAK')
    if '--keep' not in sys.argv:
        shutil.rmtree(sd, ignore_errors=True)


if __name__ == '__main__':
    main()
