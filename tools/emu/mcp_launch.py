"""Launches the official mz800emu MCP server (<emulator>/mcp-server/mcp_server.py) for Claude Code so that the
headless emulator runs with our own configuration and never touches files in the emulator folder.

Taken over from MZ-Hlubina (tools/emu/mcp_launch.py, itself from Martin-MZ-FDC). The emulator is spawned with
extra arguments:
    --no-save-ini --cfg-dir work/emu --config work/emu/mz800emu.ini

work/emu/mz800emu.ini is created from the emulator's mz800emu.ini on every start, with the media that write
back at exit unplugged (RAM disks, QD, IDE) and the Unicard connected to work/sd-mcp: a fresh copy of the SD
tree build/sd (tools/mksd.py) made on every start, so the manager can write to the card without touching the
build. The floppy controller is connected with empty drives (the manager mounts DSK images into it).

Environment: MZ800EMU_DIR (default ..\\mz800emu-v2.0.7 next to this project, the release 2.0.7).

Started with any Python 3 (.mcp.json runs plain `python`): outside the venv .venv-mcp it creates the venv on the
first run (`mcp` 1.x from tools/emu/requirements-mcp.txt; the emulator's server needs FastMCP, gone in mcp 2.x)
and runs itself again inside it. The first start can take longer than Claude Code waits; then reconnect (/mcp).
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
EMU_DIR = os.environ.get('MZ800EMU_DIR', os.path.join(os.path.dirname(ROOT), 'mz800emu-v2.0.7'))
CFG_DIR = os.path.join(ROOT, 'work', 'emu')
INI = os.path.join(CFG_DIR, 'mz800emu.ini')

SD_SRC = os.path.join(ROOT, 'build', 'sd')
SD_DIR = os.path.join(ROOT, 'work', 'sd-mcp')

SECTIONS = {
    'FDC': ['connected = 1', 'bus_xlate = invert'] + ['wd279x_fdd%d_dskpath = ' % n for n in range(4)]
           + ['wd279x_fdd%d_storage_mode = discard' % n for n in range(4)],
    'FDC1': ['connected = 0'],
    'RAMDISK': ['mr1r18_pluged = 0', 'mr1r18_type = ROM', 'mr1r18_size = 16M', 'mr1r18_filepath = none.dat',
                'pezik_e8_pluged = 0', 'pezik_68_pluged = 0'],
    'QDISK': ['mz1f11_connected = 0'],
    'UNICARD': ['connected = 1', 'readonly = 0', 'fw_version = 1', 'sd_root = ' + SD_DIR, 'managed_fdc = 0x00',
                'runtime_check_on_connect = 0'],
    'IDE8': ['hdd0_connected = 0', 'hdd1_connected = 0'],
}


def make_sd():
    """work/sd-mcp = fresh copy of build/sd (empty card if the build has not run yet)."""
    if os.path.isdir(SD_DIR):
        shutil.rmtree(SD_DIR)
    if os.path.isdir(SD_SRC):
        shutil.copytree(SD_SRC, SD_DIR)
    else:
        os.makedirs(SD_DIR)


def make_ini():
    """Our copy of the emulator's ini with the media sections rewritten."""
    os.makedirs(CFG_DIR, exist_ok=True)
    src = open(os.path.join(EMU_DIR, 'mz800emu.ini'), encoding='utf-8', errors='replace').read().splitlines()
    out, skip = [], False
    for line in src:
        s = line.strip()
        if s.startswith('['):
            skip = s[1:-1] in SECTIONS
            if skip:
                out += [s] + SECTIONS[s[1:-1]] + ['']
                continue
        if not skip:
            out.append(line)
    for name, lines in SECTIONS.items():
        if '[%s]' % name not in out:
            out += ['[%s]' % name] + lines + ['']
    open(INI, 'w', encoding='utf-8').write('\n'.join(out) + '\n')


VENV = os.path.join(ROOT, '.venv-mcp')
VENV_PY = os.path.join(VENV, 'Scripts', 'python.exe') if os.name == 'nt' else os.path.join(VENV, 'bin', 'python')
REQUIREMENTS = os.path.join(HERE, 'requirements-mcp.txt')


def in_venv():
    return os.path.normcase(os.path.abspath(sys.prefix)) == os.path.normcase(os.path.abspath(VENV))


def bootstrap():
    """Create .venv-mcp if needed and run this script inside it (stdio is inherited)."""
    if not os.path.exists(VENV_PY):
        log = sys.stderr
        subprocess.check_call([sys.executable, '-m', 'venv', VENV], stdout=log, stderr=log)
        subprocess.check_call([VENV_PY, '-m', 'pip', 'install', '-q', '-r', REQUIREMENTS], stdout=log, stderr=log)
    sys.exit(subprocess.call([VENV_PY, os.path.abspath(__file__)] + sys.argv[1:]))


def main():
    if not in_venv():
        bootstrap()
    make_sd()
    make_ini()
    os.environ.setdefault('MZ800EMU_EXE', os.path.join(EMU_DIR, 'mz800emu.exe'))
    os.environ.setdefault('MZ800EMU_INI', INI)
    sys.path.insert(0, os.path.join(EMU_DIR, 'mcp-server'))
    import mcp_server

    popen = subprocess.Popen

    def patched_popen(args, *a, **kw):
        if isinstance(args, list) and '--mcp-pipe' in args:
            args = args + ['--no-save-ini', '--cfg-dir', CFG_DIR, '--config', INI]
        return popen(args, *a, **kw)

    mcp_server.subprocess.Popen = patched_popen
    mcp_server.main()


if __name__ == '__main__':
    main()
