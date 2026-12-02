"""Host test of the file cache of the mk3b firmware (..\\unicard-mk3b\\src\\emu_MZFREPO.c: OPEN, the data port's
writes and reads through the 4 KB page cache, SEEK, CLOSE) on the firmware's own FatFs and a FAT volume in memory,
without the hardware: what the card writes must stay readable, and a write the card cannot do (the card full, an SD
write error) must come back as an error of CLOSE, never as a directory entry with a size and no data (term.cfg,
2026-11-15: 14 B in the FTP listing, unreadable, chkdsk made it 0 B).

    python tests/fw/run_fwrepo.py      (MSYS2 gcc)

Copies ff.c, ff.h, ffconf.h (f_mkfs on for the test), ffunicode.c, diskio.h, integer.h and cuts the cache out of
emu_MZFREPO.c (the struct up to repo_write1, do_cmdCLOSE, open_file) into work/fw/repo, builds test_fwrepo.c with
them and runs it. Ends with "0 failed".
"""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
# UC_FW_SRC: another tree of the sources (an old version: git show <commit>:src/emu_MZFREPO.c and the FatFs files)
FW_SRC = os.environ.get('UC_FW_SRC') or os.path.normpath(os.path.join(ROOT, '..', 'unicard-mk3b', 'src'))
OUT = os.path.join(ROOT, 'work', 'fw', 'repo')
BASH = os.environ.get('MSYS2_BASH', r'C:\msys64\usr\bin\bash.exe')


def cut(src, start, end):
    a = src.index(start)
    return src[a:src.index(end, a)]


def main():
    os.makedirs(OUT, exist_ok=True)
    for f in ('ff.c', 'ff.h', 'ffunicode.c', 'diskio.h', 'integer.h'):
        shutil.copyfile(os.path.join(FW_SRC, f), os.path.join(OUT, f))
    conf = open(os.path.join(FW_SRC, 'ffconf.h'), 'rb').read().decode('latin-1')
    conf, n = re.subn(r'#define FF_USE_MKFS\s+0', '#define FF_USE_MKFS\t\t1', conf)
    assert n == 1, 'ffconf.h: FF_USE_MKFS'
    open(os.path.join(OUT, 'ffconf.h'), 'w', encoding='latin-1').write(conf)
    src = open(os.path.join(FW_SRC, 'emu_MZFREPO.c'), 'rb').read().decode('latin-1').replace('\r\n', '\n')
    defs = [ln for ln in src.split('\n') if re.match(
        r'#define (RETURN_EMU_OK|RETURN_EMU_ERR|REPO_BUF_SIZE|REPODISK_MASK_LOW|REPODISK_MASK_HI|phs\w+|cmdINTGETC)\b',
        ln)]
    block = '\n'.join(defs) + '\n\n'
    block += cut(src, '#define PARAM_BUFFER_SIZE', '/* Konverzni tabulka Sharp ASCII')
    block += cut(src, '/* do_cmdCLOSE()', '/* do_cmdSEEK()')
    block += cut(src, '/* open_file() -', '/* pack_lfn()')
    open(os.path.join(OUT, 'repo_block.c'), 'w', encoding='latin-1').write(block)
    size_field = 'MZFrepo.size' in block       # the logical size of the fix (else fh.obj.objsize)
    env = dict(os.environ, MSYSTEM='MINGW64', CHERE_INVOKING='1')
    exe = os.path.join(OUT, 'test_fwrepo.exe')
    u = lambda p: '"$(cygpath -u "%s")"' % p  # noqa: E731
    script = 'gcc -Wall -Wno-unused-function -Wno-unused-variable -O1 %s -I %s -o %s %s %s %s' % (
        '-DREPO_SIZE_FIELD' if size_field else '', u(OUT), u(exe), u(os.path.join(HERE, 'test_fwrepo.c')),
        u(os.path.join(OUT, 'ff.c')), u(os.path.join(OUT, 'ffunicode.c')))
    if subprocess.run([BASH, '-lc', script], env=env, cwd=OUT).returncode:
        sys.exit('build failed')
    r = subprocess.run([exe], capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    sys.exit(r.returncode)


if __name__ == '__main__':
    main()
