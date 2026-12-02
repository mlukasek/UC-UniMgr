"""Start the own build of the emulator (work/emu-dev) with a window, the manager on a Unicard SD card (work/sd-play).

    python tools/emu/play.py              uc3 = Unicard mk3b fw 0.26
    python tools/emu/play.py --rev2       uc3 with the UC API rev 2 (docs/api.md); cloud: from the real server
                                          (api.mzpico.com, or CLOUDHOST in /unicard/network.cfg) as on the card
    python tools/emu/play.py --rev2 --no-cloud-net   cloud: without the network
    python tools/emu/play.py --fresh      make work/sd-play again (otherwise it is kept between runs)
    python tools/emu/play.py --rev2 --sd work/emu-dev/SD-mz800
                                          a ready SD card folder instead (e.g. a copy of the author's card)

work/sd-play is made from build/sd (run build.cmd first), the card's loader (mzfloader.mzq from the emulator's own
SD-mz800) and a folder TEST with files for trying the emulator changes of M6:
  - names with Czech letters (CP852 on the card),
  - a name longer than 31 characters (the card shows it as 8.3),
  - a disk image for MOUNT (the panel U shows /unicard/fd*.cfg),
  - a text in CP852 for the viewer (V) and the editor (E);
and a folder MUSIC with the demo tune of the VGM player (tests/emu/run_vgm.py).
The emulator does not save its settings (--no-save-ini); our ini is work/emu/mz800emu-play.ini. The MZ-800 starts
in the MZ-800 mode; the boot menu of the IPL loads the manager from the card's QD (key Q).
"""
import argparse
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
EMU_DEV = os.path.join(ROOT, 'work', 'emu-dev')
PREVIEW = os.path.normpath(os.path.join(ROOT, '..', 'mz800emu-2.0.5-preview'))   # only its sample files
SD = os.path.join(ROOT, 'work', 'sd-play')

TEXT = ('Zkouška češtiny v Unicard Manageru 3.0\r\n'
        '\r\n'
        'Příliš žluťoučký kůň úpěl ďábelské ódy.\r\n'
        'PŘÍLIŠ ŽLUŤOUČKÝ KŮŇ ÚPĚL ĎÁBELSKÉ ÓDY.\r\n'
        '\r\n'
        'Soubor je v kódování CP852, jak ho čte karta.\r\n')


def make_sd():
    if not os.path.exists(os.path.join(ROOT, 'build', 'sd', 'unicard', 'umgr800.mzf')):
        sys.exit('play: build/sd is missing, run build.cmd first')
    if os.path.exists(SD):
        shutil.rmtree(SD)
    shutil.copytree(os.path.join(ROOT, 'build', 'sd'), SD)
    shutil.copy2(os.path.join(PREVIEW, 'SD-mz800', 'unicard', 'mzfloader.mzq'), os.path.join(SD, 'unicard'))
    test = os.path.join(SD, 'TEST')
    os.makedirs(os.path.join(test, 'Složka s češtinou'))
    with open(os.path.join(test, 'Čeština - žluťoučký kůň.txt'), 'wb') as f:
        f.write(TEXT.encode('cp852'))
    with open(os.path.join(test, 'a_very_long_file_name_with_more_than_31_chars.txt'), 'wb') as f:
        f.write(b'This file has a name longer than 31 characters.\r\nThe card shows it as 8.3.\r\n')
    for src, dst in (('tigermission.dsk', 'tiger mission.dsk'), ('badapple.mzf', 'Bad Apple.mzf')):
        if os.path.exists(os.path.join(PREVIEW, src)):
            shutil.copy2(os.path.join(PREVIEW, src), os.path.join(test, dst))
    music = os.path.join(SD, 'MUSIC')       # the VGM player (module vgm): the demo tune of its test
    os.makedirs(music)
    sys.path.insert(0, os.path.join(ROOT, 'tests', 'emu'))
    import run_vgm                          # noqa: E402
    with open(os.path.join(music, 'demo.vgm'), 'wb') as f:
        f.write(run_vgm.demo())


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--rev2', action='store_true', help='uc3 with the UC API rev 2')
    ap.add_argument('--fresh', action='store_true', help='make work/sd-play again')
    ap.add_argument('--sd', help='a ready SD card folder instead of work/sd-play (used as it is)')
    ap.add_argument('--no-cloud-net', action='store_true', help='rev 2: cloud: without the network')
    a = ap.parse_args()

    exe = os.path.join(EMU_DEV, 'mz800emu.exe')
    if not os.path.exists(exe):
        sys.exit('play: %s is missing, run python tools/emu/devemu.py first' % exe)
    sd = SD
    if a.sd:
        sd = os.path.abspath(a.sd)
        if not os.path.isdir(os.path.join(sd, 'unicard')):
            sys.exit('play: %s has no folder unicard' % sd)
        # the QD boots the image in /unicard/qd.cfg as on the card (the emulator fork 6f9fb47)
    elif a.fresh or not os.path.exists(SD):
        make_sd()

    sys.path.insert(0, HERE)
    from mzemu import emu_overrides, make_ini   # noqa: E402
    emu_work = os.path.join(ROOT, 'work', 'emu')
    ov = emu_overrides('mz800emu', emu_work, unicard_sd=sd, unicard_fw=1, unicard_rev2=a.rev2,
                       cloud_net=not a.no_cloud_net)
    ini = os.path.join(emu_work, 'mz800emu-play.ini')
    make_ini(ini, os.path.join(EMU_DEV, 'mz800emu.ini'), ov)
    cmd = [exe, '--config', ini, '--no-save-ini', '--mode-switch', '800']
    flags = getattr(subprocess, 'DETACHED_PROCESS', 0) | getattr(subprocess, 'CREATE_NEW_PROCESS_GROUP', 0)
    subprocess.Popen(cmd, cwd=EMU_DEV, creationflags=flags, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL)
    print('play: emulator started (%s), SD card %s' % ('uc3 + UC API rev 2' if a.rev2 else 'uc3 = fw 0.26', sd))
    return 0


if __name__ == '__main__':
    sys.exit(main())
