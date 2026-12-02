"""Build the Unicard mk3b firmware (..\\unicard-mk3b) for the MZ-800 with Keil and make unicard.app.

    python tools/fwbuild.py           build (target APP_MZ800, incremental)
    python tools/fwbuild.py --rebuild build everything again

Keil runs fromelf after the build, but not app.bat (CreateProcess cannot start a .bat), so app.exe is run here.
The result is ..\\unicard-mk3b\\unicard.app (ignored by git) and a copy work/fw/unicard-<commit>.app. Exit code 1
on a compiler error or warning.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FW = os.path.normpath(os.path.join(ROOT, '..', 'unicard-mk3b'))
UV4 = os.environ.get('KEIL_UV4', r'C:\Keil_v5\UV4\UV4.exe')
TARGET = 'APP_MZ800'


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--rebuild', action='store_true', help='build everything again')
    a = ap.parse_args()
    sys.stdout.reconfigure(line_buffering=True)

    log = os.path.join(ROOT, 'work', 'fw', 'build.log')
    os.makedirs(os.path.dirname(log), exist_ok=True)
    if os.path.exists(log):
        os.remove(log)
    subprocess.run([UV4, '-r' if a.rebuild else '-b', 'mzunimk3.uvproj', '-t', TARGET, '-j0', '-o', log], cwd=FW)
    text = open(log, encoding='latin-1').read()
    problems = [l for l in text.splitlines() if re.search(r'\b(error|warning)\b', l, re.I)
                and 'CreateProcess failed' not in l and 'app.bat' not in l and 'Error(s)' not in l]
    for l in problems:
        print(l)
    m = re.search(r'Program Size: (.*)', text)
    print('fwbuild: %s' % (m.group(1).strip() if m else 'no program size in the log'))
    if problems or not m:
        print('fwbuild: FAILED, log %s' % log)
        return 1
    subprocess.run([os.path.join(FW, 'app.exe'), 'APP.bin', 'unicard.app'], cwd=FW, check=True)
    rev = subprocess.run(['git', '-C', FW, 'rev-parse', '--short', 'HEAD'], stdout=subprocess.PIPE,
                         text=True).stdout.strip()
    dirty = subprocess.run(['git', '-C', FW, 'status', '--porcelain', '--untracked-files=no'], stdout=subprocess.PIPE,
                           text=True).stdout.strip()
    name = 'unicard-%s%s.app' % (rev, '-dirty' if dirty else '')
    shutil.copy2(os.path.join(FW, 'unicard.app'), os.path.join(ROOT, 'work', 'fw', name))
    print('fwbuild: %s, %d bytes (work/fw/%s)' % (os.path.join(FW, 'unicard.app'),
                                                  os.path.getsize(os.path.join(FW, 'unicard.app')), name))
    return 0


if __name__ == '__main__':
    sys.exit(main())
