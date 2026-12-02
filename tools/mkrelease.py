"""Make the release files of Unicard Manager in work/release (docs/vyvoj.md, the beta 2026-11-16):

    python tools/mkrelease.py [--fw FILE [--fw-version 0.34]]

- UC-UniMgr-<version>.zip: the tree build/sd (unicard/umgr800.mzf, unicard/mzfloader.cfg, unicard/umgr/...), to be
  unpacked into the root of the SD card; the own settings (apps.cfg, sort.cfg, fm.cfg, term.cfg) are not in it;
- unicard.app: with --fw, the firmware of the Unicard mk3b (e.g. work/fw/unicard-57338d9.app, 0.34) as a file of its
  own (the card's loader flashes /unicard.app when its CRC differs: the user copies it on purpose), and
  unicard-mk3b-fw-<fw-version>.zip with it for GitHub (it refuses assets named *.app).

The version comes from src/inc/version.inc ("3.0 beta 1" -> "3.0-beta1"). Run build.cmd and the tests first.
Python 3, the standard library only.
"""
import argparse
import hashlib
import os
import re
import shutil
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SD = os.path.join(ROOT, 'build', 'sd')
OUT = os.path.join(ROOT, 'work', 'release')
NEEDED = ('unicard/umgr800.mzf', 'unicard/mzfloader.cfg', 'unicard/umgr/info.umx')
OWN = ('apps.cfg', 'sort.cfg', 'fm.cfg', 'term.cfg', 'help.cfg',  # the user's settings: never in the package
       'fav.cfg', 'recent.cfg', 'last.cfg')


def version():
    s = open(os.path.join(ROOT, 'src', 'inc', 'version.inc'), encoding='utf-8').read()
    v = re.search(r"defb\s+'([^']*)'", s).group(1)          # "3.0 beta 1"
    return re.sub(r'\s+', '', v.replace(' beta ', '-beta'))  # "3.0-beta1"


def sha256(path):
    return hashlib.sha256(open(path, 'rb').read()).hexdigest()


def main():
    ap = argparse.ArgumentParser(description='the release files in work/release')
    ap.add_argument('--fw', help='unicard.app of the firmware to add as a file of its own (and zipped for GitHub)')
    ap.add_argument('--fw-version', help='the version of that firmware for the name of its zip (e.g. 0.34)')
    a = ap.parse_args()
    files = []
    for top, _, names in os.walk(SD):
        for n in sorted(names):
            p = os.path.join(top, n)
            files.append(os.path.relpath(p, SD).replace('\\', '/'))
    files.sort()
    for n in NEEDED:
        if n not in files:
            sys.exit('mkrelease: %s missing in build/sd (run build.cmd)' % n)
    for f in files:
        if os.path.basename(f).lower() in OWN:
            sys.exit('mkrelease: %s is a setting of the user, not for the package' % f)
    os.makedirs(OUT, exist_ok=True)
    name = 'UC-UniMgr-%s.zip' % version()
    zpath = os.path.join(OUT, name)
    with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(os.path.join(SD, f), f)
    print('%s: %d files, %d bytes, sha256 %s' % (name, len(files), os.path.getsize(zpath), sha256(zpath)))
    for f in files:
        print('  ' + f)
    if a.fw:
        dst = os.path.join(OUT, 'unicard.app')
        shutil.copyfile(a.fw, dst)
        print('unicard.app (%s): %d bytes, sha256 %s' % (os.path.basename(a.fw), os.path.getsize(dst), sha256(dst)))
        # GitHub refuses a release asset named *.app ("name has a file extension that is not allowed", 2026-11-16):
        # the firmware goes there in a zip
        fz = os.path.join(OUT, 'unicard-mk3b-fw%s.zip' % ('-' + a.fw_version if a.fw_version else ''))
        with zipfile.ZipFile(fz, 'w', zipfile.ZIP_DEFLATED) as z:
            z.write(dst, 'unicard.app')
        print('%s: %d bytes, sha256 %s' % (os.path.basename(fz), os.path.getsize(fz), sha256(fz)))


if __name__ == '__main__':
    main()
