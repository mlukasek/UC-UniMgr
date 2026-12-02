"""BomberNet over NET (A0h-A9h) in two emulators (own build, uc3 v0.37) through the relay of the fork's E2E test
(..\\mz800emu-fork\\tests\\mcp\\test_unicard_net.py, JSON lines over TCP, [UNICARD] net_relay).

    MZ800EMU_DIR=work/emu-dev python tools/emu/bnetrun.py BOMBERNET.MZF

BOMBERNET.MZF: 0.3.0 or later (the release asset bombernet-0.3.0-mz800.mzf of MZPico/BomberNet; 0.2.0 finds NET
only on an MZPico). Machine A hosts (NETWORK HOST, 2 players), B joins with the room code, both ready (B first, the
host last), then both play a few moves. Screenshots work/bnet/<step>_<a|b>.png; the relay's lines by kind printed.
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.normpath(os.path.join(ROOT, '..', 'mz800emu-fork', 'tests', 'mcp')))
import mzemu  # noqa: E402
from mzemu import Emu  # noqa: E402

if len(sys.argv) != 2:
    sys.exit(__doc__)
MZF = os.path.abspath(sys.argv[1])
OUT = os.path.join(ROOT, 'work', 'bnet')
os.makedirs(OUT, exist_ok=True)

relay = importlib.import_module('test_unicard_net').Relay()
os.environ['MZ800EMU_UNICARD_NET_RELAY'] = '127.0.0.1:%d' % relay.tcp


def fresh(name):
    d = os.path.join(OUT, 'sd_' + name)
    os.makedirs(os.path.join(d, 'unicard'), exist_ok=True)
    return d


def both(a, b, frames, chunk=5):
    """both machines run, a little at a time: the lockstep needs the other's inputs"""
    for _ in range(0, frames, chunk):
        a.run(chunk)
        b.run(chunk)


def shot(a, b, step):
    a.screenshot(os.path.join(OUT, step + '_a.png'))
    b.screenshot(os.path.join(OUT, step + '_b.png'))


def keys(emu, other, names, hold=6):
    for k in names:
        emu.call('input_press_key', {'key': k})
        both(emu, other, hold, chunk=2)
        emu.call('input_release_key', {'key': k})
        both(emu, other, 10, chunk=2)


def ops(op):
    return sum(1 for m in relay.lines if m['op'] == op)


mzemu.TAG = 'bnet-a'
a = Emu(unicard_sd=fresh('a'), unicard_rev2=True)
mzemu.TAG = 'bnet-b'
b = Emu(unicard_sd=fresh('b'), unicard_rev2=True)
try:
    a.run_mzf(MZF)
    b.run_mzf(MZF)
    both(a, b, 150)
    shot(a, b, '1_title')
    keys(a, b, ['DOWN', 'RIGHT'])               # NETWORK HOST (the game makes it 2 players)
    keys(b, a, ['DOWN', 'RIGHT', 'RIGHT'])      # NETWORK JOIN
    keys(a, b, ['SPACE'])
    both(a, b, 150)
    shot(a, b, '2_host')
    code = list(relay.rooms)[-1]
    print('room', code)
    keys(b, a, ['SPACE'])
    both(a, b, 50)
    keys(b, a, list(code) + ['RETURN'])
    both(a, b, 200)
    shot(a, b, '3_lobby')
    # the joiner's SPACE: the first press shortly after entering the lobby is sometimes not taken (BomberNet)
    for attempt in range(12):
        keys(b, a, ['SPACE'], hold=20)
        both(a, b, 40)
        if ops('ready'):
            print('B ready at attempt', attempt)
            break
    keys(a, b, ['SPACE'], hold=20)
    both(a, b, 400)
    shot(a, b, '4_match')
    for _ in range(6):
        for ka, kb in (('RIGHT', 'LEFT'), ('DOWN', 'UP')):
            a.call('input_press_key', {'key': ka})
            b.call('input_press_key', {'key': kb})
            both(a, b, 25)
            a.call('input_release_key', {'key': ka})
            b.call('input_release_key', {'key': kb})
    shot(a, b, '5_moved')
finally:
    a.close()
    b.close()
print('relay lines:', {op: ops(op) for op in ('create', 'join', 'msg', 'ready', 'input', 'hash')})
