"""Host test of GETCONFIG/SETCONFIG of the mk3b firmware (UC API rev 2) without the hardware.

    python tests/fw/run_fwcfg.py

Cuts the configuration block out of ..\\unicard-mk3b\\src\\emu_MZFREPO.c (from "Konfigurace karty: GETCONFIG 92h"
to "mount_cfg_name()") into work/fw/cfg_block.c, builds test_fwcfg.c with it (MSYS2 MINGW64 gcc; FatFs, lwIP and
the repository are stubs there) and runs it. Ends with "0 failed".
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
FW_SRC = os.path.normpath(os.path.join(ROOT, '..', 'unicard-mk3b', 'src', 'emu_MZFREPO.c'))
OUT = os.path.join(ROOT, 'work', 'fw')
BASH = os.environ.get('MSYS2_BASH', r'C:\msys64\usr\bin\bash.exe')


def main():
    src = open(FW_SRC, 'rb').read().decode('latin-1').replace('\r\n', '\n')
    a = src.index('/* --- Konfigurace karty: GETCONFIG 92h')
    b = src.index('/* mount_cfg_name()')
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, 'cfg_block.c'), 'w', encoding='latin-1').write(src[a:b])
    env = dict(os.environ, MSYSTEM='MINGW64', CHERE_INVOKING='1')
    exe = os.path.join(OUT, 'test_fwcfg.exe')
    script = 'gcc -Wall -Wno-unused-function -O1 -I "$(cygpath -u "%s")" -o "$(cygpath -u "%s")" "$(cygpath -u "%s")"' % (
        OUT, exe, os.path.join(HERE, 'test_fwcfg.c'))
    r = subprocess.run([BASH, '-lc', script], env=env, cwd=OUT)
    if r.returncode:
        sys.exit('run_fwcfg: build failed')
    return subprocess.run([exe], cwd=OUT).returncode


if __name__ == '__main__':
    sys.exit(main())
