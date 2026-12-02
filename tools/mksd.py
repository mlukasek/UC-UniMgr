"""Build the SD card tree of the manager (what the release zip and the emulator tests contain).

    python tools/mksd.py OUT_DIR [--core build/umgr800.mzf] [--modules build/mod]

OUT_DIR is rebuilt from scratch:
    unicard/umgr800.mzf     the core (loaded by the card's loader through mzfloader.cfg)
    unicard/mzfloader.cfg   path of the core, ended by 0Dh (the card's loader reads up to a byte <= 20h)
    unicard/umgr/*.umx      modules (all *.umx found in --modules, but the development ones)
    unicard/umgr/disabled/  the development modules (DEV_MODULES: diag, busload): the core does not load them (it reads
                            only umgr/*.umx); in the release zip too, moved to umgr/ they work (the tests do it; the
                            author 2026-12-01: "aby se nepoustely a nenatahovaly do menu", "do vydani je dej, ale
                            nechej je v disabled")
    unicard/umgr/fonts/     character sets for running programs (data/fonts/*.cgf)
    unicard/umgr/apps-example.cfg  the menu F2 Apps: its format and examples (data/apps-example.cfg); the user's
                            own is apps.cfg, never in the tree (an update must not overwrite it)
    unicard/umgr/help/EN/, CS/  the manual (data/help/<language>/*.MD, the module mdview; the language the user
                            chose is help.cfg, never in the tree)

The real card keeps its own files in /unicard (fd0.cfg, network.cfg ...); the release zip contains only the
manager's files, the user changes mzfloader.cfg to switch from the old manager (README).
"""
import argparse
import glob
import os
import shutil

CORE_SD = '/unicard/umgr800.mzf'
DEV_MODULES = ('DIAG.UMX', 'BUSLOAD.UMX')


def build(out, core, modules):
    if os.path.isdir(out):
        shutil.rmtree(out)
    uc = os.path.join(out, 'unicard')
    os.makedirs(os.path.join(uc, 'umgr'))
    shutil.copyfile(core, os.path.join(uc, 'umgr800.mzf'))
    with open(os.path.join(uc, 'mzfloader.cfg'), 'wb') as f:
        f.write(CORE_SD.encode('ascii') + b'\r')
    fonts = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'data', 'fonts')
    os.makedirs(os.path.join(uc, 'umgr', 'fonts'))
    for f in sorted(glob.glob(os.path.join(fonts, '*.cgf'))):
        shutil.copyfile(f, os.path.join(uc, 'umgr', 'fonts', os.path.basename(f)))
    shutil.copyfile(os.path.join(os.path.dirname(fonts), 'apps-example.cfg'),
                    os.path.join(uc, 'umgr', 'apps-example.cfg'))
    for lang in sorted(os.listdir(os.path.join(os.path.dirname(fonts), 'help'))):
        src = os.path.join(os.path.dirname(fonts), 'help', lang)
        if not os.path.isdir(src):
            continue
        dst = os.path.join(uc, 'umgr', 'help', lang)
        os.makedirs(dst)
        for f in sorted(glob.glob(os.path.join(src, '*.MD'))):
            shutil.copyfile(f, os.path.join(dst, os.path.basename(f)))
    n = d = 0
    if modules and os.path.isdir(modules):
        os.makedirs(os.path.join(uc, 'umgr', 'disabled'))
        for m in sorted(glob.glob(os.path.join(modules, '*.umx'))):
            dev = os.path.basename(m).upper() in DEV_MODULES
            shutil.copyfile(m, os.path.join(uc, 'umgr', 'disabled' if dev else '', os.path.basename(m)))
            n += not dev
            d += dev
    print('%s: core %s, %d modules (%d in umgr/disabled)' % (out, CORE_SD, n, d))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('out')
    ap.add_argument('--core', default=os.path.join('build', 'umgr800.mzf'))
    ap.add_argument('--modules', default=os.path.join('build', 'mod'))
    a = ap.parse_args()
    build(a.out, a.core, a.modules)


if __name__ == '__main__':
    main()
