"""Host test of the POSIX TZ conversion of the mk3b firmware (NTP sets the clock in local time) without the hardware.

    python tests/fw/run_fwtz.py

Cuts the block from "/* --- TZ:" to "/* --- NTP:" out of ..\\unicard-mk3b\\src\\emu_DNS.c into work/fw/tz_block.c,
builds test_fwtz.c with it (MSYS2 MINGW64 gcc) and compares its answers with this script:
  - fixed offsets against datetime;
  - summer time rules (Mm.w.d, Jn, n, times, southern hemisphere, the default rules) for 2000-2099 at every change
    and at random times, against an own computation with datetime and calendar;
  - the real changes of 2026 (EU, UK, USA, Australia) written down by hand;
  - strings the parser must refuse.
Ends with "0 failed".
"""
import calendar
import datetime as dt
import os
import random
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
FW_SRC = os.path.normpath(os.path.join(ROOT, '..', 'unicard-mk3b', 'src', 'emu_DNS.c'))
OUT = os.path.join(ROOT, 'work', 'fw')
BASH = os.environ.get('MSYS2_BASH', r'C:\msys64\usr\bin\bash.exe')
EPOCH = dt.datetime(1970, 1, 1)

# TZ, standard offset (local = UTC + std), summer offset, start rule, end rule (kind, a, b, c, time of the change)
RULES = [
    ('CET-1CEST,M3.5.0,M10.5.0/3', 3600, 7200, ('M', 3, 5, 0, 7200), ('M', 10, 5, 0, 10800)),
    ('GMT0BST,M3.5.0/1,M10.5.0', 0, 3600, ('M', 3, 5, 0, 3600), ('M', 10, 5, 0, 7200)),
    ('EST5EDT,M3.2.0,M11.1.0', -18000, -14400, ('M', 3, 2, 0, 7200), ('M', 11, 1, 0, 7200)),
    ('EST5EDT', -18000, -14400, ('M', 3, 2, 0, 7200), ('M', 11, 1, 0, 7200)),
    ('AEST-10AEDT,M10.1.0,M4.1.0/3', 36000, 39600, ('M', 10, 1, 0, 7200), ('M', 4, 1, 0, 10800)),
    ('<+03>-3<+04>,J60/0,J300', 10800, 14400, ('J', 60, 0, 0, 0), ('J', 300, 0, 0, 7200)),
    ('ZZZ-2WWW-3:30,59,280/4:15', 7200, 12600, ('N', 59, 0, 0, 7200), ('N', 280, 0, 0, 15300)),
    ('NZST-12NZDT,M9.5.0,M4.1.0/3', 43200, 46800, ('M', 9, 5, 0, 7200), ('M', 4, 1, 0, 10800)),
]
FIXED = [('UTC0', 0), ('CET-1', 3600), ('JST-9', 32400), ('<+0530>-5:30', 19800), ('EST5', -18000),
         ('<-0230>2:30', -9000), ('ABC+12', -43200)]
# real changes of 2026 (UTC instant of the change, offset after it)
ANCHORS = [
    ('CET-1CEST,M3.5.0,M10.5.0/3', dt.datetime(2026, 3, 29, 1, 0), 7200),
    ('CET-1CEST,M3.5.0,M10.5.0/3', dt.datetime(2026, 10, 25, 1, 0), 3600),
    ('GMT0BST,M3.5.0/1,M10.5.0', dt.datetime(2026, 3, 29, 1, 0), 3600),
    ('GMT0BST,M3.5.0/1,M10.5.0', dt.datetime(2026, 10, 25, 1, 0), 0),
    ('EST5EDT,M3.2.0,M11.1.0', dt.datetime(2026, 3, 8, 7, 0), -14400),
    ('EST5EDT,M3.2.0,M11.1.0', dt.datetime(2026, 11, 1, 6, 0), -18000),
    ('AEST-10AEDT,M10.1.0,M4.1.0/3', dt.datetime(2026, 4, 4, 16, 0), 36000),
    ('AEST-10AEDT,M10.1.0,M4.1.0/3', dt.datetime(2026, 10, 3, 16, 0), 39600),
]
BAD = ['', 'C', 'CET', 'CE1', '-1', 'CET-1CEST,M13.1.0,M10.5.0', 'CET-1CEST,M3.5.0', 'CET-1CEST,M3.5.7,M10.5.0',
       'CET-1CEST,M3.6.0,M10.5.0', 'CET-1CEST,M3.5.0,M10.5.0/3x', '<CET-1', 'CET1:60', 'CET-1CEST,J0,J300',
       'CET-1CEST,366,10', 'CET-1 ', 'CET-1CEST,M3.5.0,M10.5.0,']


def secs(d):
    return int((d - EPOCH).total_seconds())


def local(t, off):
    return (EPOCH + dt.timedelta(seconds=t + off)).strftime('%Y-%m-%d %H:%M:%S') + ' %d' % off


def rule_date(r, y):
    kind, a, b, c, _ = r
    if kind == 'M':
        days = [d for d in range(1, calendar.monthrange(y, a)[1] + 1) if (dt.date(y, a, d).weekday() + 1) % 7 == c]
        return dt.date(y, a, days[-1] if b == 5 else days[b - 1])
    if kind == 'J':
        return dt.date(y, 1, 1) + dt.timedelta(days=a - 1 + (1 if calendar.isleap(y) and a >= 60 else 0))
    return dt.date(y, 1, 1) + dt.timedelta(days=a)


def changes(case, y):
    """UTC seconds of the start and the end of summer time in the (local standard) year y."""
    _, std, dst, r0, r1 = case
    s = secs(dt.datetime.combine(rule_date(r0, y), dt.time())) + r0[4] - std
    e = secs(dt.datetime.combine(rule_date(r1, y), dt.time())) + r1[4] - dst
    return s, e


def offset(case, t):
    _, std, dst, _, _ = case
    y = (EPOCH + dt.timedelta(seconds=t + std)).year
    s, e = changes(case, y)
    on = (s <= t < e) if s < e else (t >= s or t < e)
    return dst if on else std


def main():
    src = open(FW_SRC, 'rb').read().decode('latin-1').replace('\r\n', '\n')
    a = src.index('/* --- TZ:')
    b = src.index('/* --- NTP:')
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, 'tz_block.c'), 'w', encoding='latin-1').write(src[a:b])
    env = dict(os.environ, MSYSTEM='MINGW64', CHERE_INVOKING='1')
    exe = os.path.join(OUT, 'test_fwtz.exe')
    script = 'gcc -Wall -Wextra -Wno-unused-function -O1 -I "$(cygpath -u "%s")" -o "$(cygpath -u "%s")" "$(cygpath -u "%s")"' % (
        OUT, exe, os.path.join(HERE, 'test_fwtz.c'))
    if subprocess.run([BASH, '-lc', script], env=env, cwd=OUT).returncode:
        sys.exit('run_fwtz: build failed')

    rnd = random.Random(2026)
    lo, hi = secs(dt.datetime(2000, 1, 1)), secs(dt.datetime(2099, 12, 31, 23, 59, 59))
    cases = []          # (name, tz, t, expected)
    for tz, off in FIXED:
        for _ in range(300):
            t = rnd.randint(lo, hi)
            cases.append(('fixed ' + tz, tz, t, local(t, off)))
    for case in RULES:
        tz = case[0]
        for y in range(2000, 2100):
            for c in changes(case, y):
                for t in (c - 1, c):
                    if lo <= t <= hi:
                        cases.append(('change %s %d' % (tz, y), tz, t, local(t, offset(case, t))))
        for _ in range(500):
            t = rnd.randint(lo, hi)
            cases.append(('random ' + tz, tz, t, local(t, offset(case, t))))
    for tz, when, off in ANCHORS:
        t = secs(when)
        cases.append(('2026 %s %s' % (tz, when), tz, t, local(t, off)))
        cases.append(('2026 %s %s - 1 s' % (tz, when), tz, t - 1, None))   # the offset before: only not equal
    for tz in BAD:
        cases.append(('refuse %r' % tz, tz, lo, 'ERR'))

    inp = ''.join('%s\t%d\n' % (c[1], c[2]) for c in cases)
    out = subprocess.run([exe], input=inp, capture_output=True, text=True).stdout.splitlines()
    failed = 0
    shown = 0
    for i, (name, tz, t, want) in enumerate(cases):
        got = out[i] if i < len(out) else '(none)'
        if want is None:                    # an anchor minus 1 s: the other offset than at the anchor
            ok = got.split()[-1] != out[i - 1].split()[-1]
        else:
            ok = got == want
        if not ok:
            failed += 1
            if shown < 20:
                print('FAIL %s: %s, expected %s' % (name, got, want))
                shown += 1
    groups = {}
    for name, _, _, _ in cases:
        groups[name.split(' ')[0]] = groups.get(name.split(' ')[0], 0) + 1
    for g, n in groups.items():
        print('ok   %s: %d cases' % (g, n) if not failed else '     %s: %d cases' % (g, n))
    print('%d failed' % failed)
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
