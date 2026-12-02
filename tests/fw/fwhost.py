"""Shared parts of the host tests of the mk3b network code (run_fwnet.py, run_fwcloud.py): the build with the lwIP
stub (lwip_host.c, stub/), the driver process, checks, and a bridge of the stub's pcb to a real socket."""
import os
import select
import shutil
import socket
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
FW_SRC = os.path.normpath(os.path.join(ROOT, '..', 'unicard-mk3b', 'src'))
BASH = os.environ.get('MSYS2_BASH', r'C:\msys64\usr\bin\bash.exe')

stats = {'checks': 0, 'failed': 0}


def check(cond, what):
    stats['checks'] += 1
    if not cond:
        stats['failed'] += 1
        print('FAIL', what)
    return cond


def build(name, sources, driver):
    """Copies the firmware sources to work/fw/<name> and builds them with the driver and lwip_host.c."""
    out = os.path.join(ROOT, 'work', 'fw', name)
    os.makedirs(out, exist_ok=True)
    for f in sources:
        shutil.copyfile(os.path.join(FW_SRC, f), os.path.join(out, f))
    exe = os.path.join(out, 'test_%s.exe' % name)
    env = dict(os.environ, MSYSTEM='MINGW64', CHERE_INVOKING='1')
    u = lambda p: '"$(cygpath -u "%s")"' % p  # noqa: E731
    cs = [os.path.join(HERE, driver), os.path.join(HERE, 'lwip_host.c')] + \
        [os.path.join(out, f) for f in sources if f.endswith('.c')]
    script = 'gcc -Wall -Wextra -Wno-unused-function -O1 -I %s -I %s -I %s -o %s %s' % (
        u(os.path.join(HERE, 'stub')), u(HERE), u(out), u(exe), ' '.join(u(c) for c in cs))
    if subprocess.run([BASH, '-lc', script], env=env, cwd=out).returncode:
        sys.exit('%s: build failed' % name)
    return exe


class Drv:
    """The firmware code behind the stub of lwIP."""

    def __init__(self, exe, name):
        self.name = name
        self.p = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)

    def cmd(self, s):
        self.p.stdin.write(s + '\n')
        self.p.stdin.flush()
        ev = []
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise SystemExit('%s: driver ended after %r' % (self.name, s[:60]))
            line = line.rstrip('\n')
            if line == 'ok':
                break
            ev.append(line)
            if line.startswith('BUG'):
                check(False, '%s: %s (after %r)' % (self.name, line, s[:60]))
        return ev

    def close(self):
        self.p.stdin.close()
        self.p.wait()


def tx(ev):
    return b''.join(bytes.fromhex(e[3:]) for e in ev if e.startswith('tx '))


def ret(ev, tag='ret'):
    for e in ev:
        if e.startswith(tag + ' '):
            parts = e.split(' ')
            return int(parts[1]), bytes.fromhex(parts[2]) if len(parts) > 2 else b''
    return None, b''


def rx_cmd(*chunks):
    return 'rx ' + ','.join(c.hex() for c in chunks)


class Bridge:
    """The firmware's pcb on a real socket."""

    def __init__(self, d):
        self.d = d
        self.s = None

    def cmd(self, c):
        ev = self.d.cmd(c)
        more = []
        for e in ev:
            if e.startswith('connect '):
                _, ip, port = e.split()
                self.s = socket.create_connection((ip, int(port)), timeout=10)
                more += self.cmd('connected')
            elif e.startswith('tx ') and self.s:
                self.s.sendall(bytes.fromhex(e[3:]))
            elif e in ('close', 'abort') and self.s:
                self.s.close()
                self.s = None
        return ev + more

    def pump(self, until, timeout=8):
        t0 = time.time()
        while time.time() - t0 < timeout:
            if until():
                return True
            if self.s and select.select([self.s], [], [], 0.1)[0]:
                data = self.s.recv(4000)
                self.cmd(rx_cmd(data) if data else 'fin')
            else:
                time.sleep(0.05)
        return until()
