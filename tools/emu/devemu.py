"""Build mz800emu from the branch uc-api-rev2 of the fork clone ..\\mz800emu-fork and put it into work/emu-dev.

    python tools/emu/devemu.py              build (release, MSYS2 MINGW64) and copy
    python tools/emu/devemu.py --no-build   only copy the last build

The tests then run with it when MZ800EMU_DIR points there (PowerShell: $env:MZ800EMU_DIR = 'work\\emu-dev').

work/emu-dev gets mz800emu.exe, the DLLs it needs from MSYS2 (found with ldd), ui_resources and certs. No base
ini: as with the release 2.0.7 (which has none) the tests run on the emulator's defaults plus the overrides of
tools/emu/mzemu.py, so both folders run the same way (till 2026-11-24 the ini of the release 2.0.6 was copied).
"""
import argparse
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.normpath(os.path.join(ROOT, '..', 'mz800emu-fork'))
OUT = os.path.join(ROOT, 'work', 'emu-dev')
BASH = os.environ.get('MSYS2_BASH', r'C:\msys64\usr\bin\bash.exe')


def msys(script):
    env = dict(os.environ, MSYSTEM='MINGW64', CHERE_INVOKING='1')
    r = subprocess.run([BASH, '-lc', script], env=env, cwd=SRC, stdout=subprocess.PIPE, text=True)
    if r.returncode:
        sys.exit('devemu: MSYS2 command failed: %s' % script)
    return r.stdout


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--no-build', action='store_true', help='only copy the last build')
    a = ap.parse_args()
    sys.stdout.reconfigure(line_buffering=True)

    if not a.no_build:
        cache = os.path.join(SRC, 'build', 'CMakeCache.txt')
        if os.path.exists(cache) and 'CMAKE_BUILD_TYPE:STRING=Release' not in open(cache, errors='replace').read():
            os.remove(cache)            # configured for Debug: a release build needs a new configure
        print('devemu: building %s (make DEBUG=0 mz800emu)' % SRC)
        msys('make DEBUG=0 mz800emu')

    exe = os.path.join(SRC, 'mz800emu.exe')
    if not os.path.exists(exe):
        sys.exit('devemu: %s not built' % exe)
    # what ldd sees, and libpng, which SDL3_image loads only at run time (as `make dist` does)
    dlls = msys("{ ldd mz800emu.exe | awk '/mingw64/ {print $3}'; ls /mingw64/bin/libpng*.dll; } | sort -u | "
                "xargs -r -n1 cygpath -w").split()
    os.makedirs(OUT, exist_ok=True)
    shutil.copy2(exe, OUT)
    for d in dlls:
        shutil.copy2(d, OUT)
    shutil.copytree(os.path.join(SRC, 'ui_resources'), os.path.join(OUT, 'ui_resources'), dirs_exist_ok=True)
    os.makedirs(os.path.join(OUT, 'certs'), exist_ok=True)
    shutil.copy2(os.path.join(SRC, 'docs', 'certs', 'cacert.pem'), os.path.join(OUT, 'certs'))
    for old in ('mz800emu.ini', 'mz800emu-imgui.ini'):     # the base ini of 2.0.6 copied till 2026-11-24
        if os.path.exists(os.path.join(OUT, old)):
            os.remove(os.path.join(OUT, old))
    rev = subprocess.run(['git', '-C', SRC, 'log', '-1', '--format=%h %s'], stdout=subprocess.PIPE,
                         text=True).stdout.strip()
    branch = subprocess.run(['git', '-C', SRC, 'branch', '--show-current'], stdout=subprocess.PIPE,
                            text=True).stdout.strip()
    with open(os.path.join(OUT, 'VERSION.txt'), 'w', encoding='utf-8') as f:
        f.write('%s %s\n' % (branch, rev))
    print('devemu: %s (%s %s), %d DLLs' % (OUT, branch, rev, len(dlls)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
