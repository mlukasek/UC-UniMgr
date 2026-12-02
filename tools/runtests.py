"""Run the emulator tests side by side: every tests/emu/run_*.py on the own emulator build (work/emu-dev, when it
is there) and on the release 2.0.7, several at a time. Each run gets its own SD card and emulator files
(UC_TEST_TAG, tests/emu/common.py, tools/emu/mzemu.py).

    python tools/runtests.py                  all tests, both emulators
    python tools/runtests.py run_run run_edit only these (the names without .py)
    python tools/runtests.py --dev            only the own build (--release: only the release 2.0.7)
    python tools/runtests.py -j 4             at most 4 at a time (default 8)

Prints one line a test and emulator ("0 failed" or the FAIL lines) and the total; the exit code is 1 when a test
failed. Run build.cmd first.
"""
import argparse
import concurrent.futures
import glob
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEV = os.path.join(ROOT, 'work', 'emu-dev')


def run(test, variant):
    env = dict(os.environ)
    env['PYTHONIOENCODING'] = 'utf-8'
    env['UC_TEST_TAG'] = '%s-%s' % (variant, test)
    if variant == 'dev':
        env['MZ800EMU_DIR'] = DEV
    else:
        env.pop('MZ800EMU_DIR', None)
    t0 = time.time()
    p = subprocess.run([sys.executable, os.path.join(ROOT, 'tests', 'emu', test + '.py')], cwd=ROOT, env=env,
                       capture_output=True, text=True, encoding='utf-8', errors='replace')
    lines = (p.stdout + p.stderr).strip().splitlines()
    stdout = p.stdout.strip().splitlines()
    last = stdout[-1] if stdout else (lines[-1] if lines else '(no output)')
    fails = [l for l in lines if l.startswith('FAIL') or 'Traceback' in l or 'Error' in l.split(':')[0]]
    ok = p.returncode == 0 and last == '0 failed'
    return test, variant, ok, last, fails, time.time() - t0


def main():
    sys.stdout.reconfigure(errors='replace')  # failure lines carry screen text (box drawing) on a cp1252 console
    ap = argparse.ArgumentParser()
    ap.add_argument('tests', nargs='*')
    ap.add_argument('--dev', action='store_true')
    ap.add_argument('--release', '--preview', action='store_true', dest='release')
    ap.add_argument('-j', type=int, default=8)
    a = ap.parse_args()
    tests = a.tests or sorted(os.path.splitext(os.path.basename(f))[0]
                              for f in glob.glob(os.path.join(ROOT, 'tests', 'emu', 'run_*.py')))
    variants = []
    if not a.release and os.path.exists(os.path.join(DEV, 'VERSION.txt')):
        variants.append('dev')
    if not a.dev:
        variants.append('release')
    jobs = [(t, v) for v in variants for t in tests]
    t0 = time.time()
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.j) as ex:
        for r in ex.map(lambda j: run(*j), jobs):
            results.append(r)
    bad = 0
    for test, variant, ok, last, fails, secs in results:
        print('%-8s %-14s %5.0f s  %s' % (variant, test, secs, last))
        if not ok:
            bad += 1
            for l in fails[:10]:
                print('         ' + l)
    print('%d of %d runs failed, %.0f s' % (bad, len(results), time.time() - t0))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
