"""The start-only code of the core (src/core/init.asm and what it includes) lies above resident_end: the modules'
work area overwrites it after the start. Checks that no resident source of the core refers to a label defined there.

    python tools/initcheck.py [SRC_DIR] [GEN_DIR]

Exit code 1 and the offending lines when a resident file uses such a label.
"""
import os
import re
import sys

LABEL = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*):')
INCLUDE = re.compile(r'^\s+include\s+"([^"]+)"', re.I)
WORD = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')
ALLOWED = {'init'}                  # the entry point: start (main.asm) jumps there once


def code(line):
    """The line without its comment and without strings."""
    out = []
    q = None
    for ch in line:
        if q:
            if ch == q:
                q = None
            continue
        if ch in '\'"':
            q = ch
            continue
        if ch == ';':
            break
        out.append(ch)
    return ''.join(out)


def find(name, dirs):
    for d in dirs:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return p
    return None


def init_files(src, dirs):
    """init.asm and the files it includes (recursively)."""
    todo = [os.path.join(src, 'init.asm')]
    seen = []
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.append(p)
        for line in open(p, encoding='utf-8', errors='replace'):
            m = INCLUDE.match(line)
            if m:
                q = find(m.group(1), dirs)
                if q:
                    todo.append(q)
    return seen


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, 'src', 'core')
    gen = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, 'build', 'gen')
    dirs = [src, os.path.join(root, 'src', 'inc'), gen]
    inits = init_files(src, dirs)
    labels = {}
    for p in inits:
        for line in open(p, encoding='utf-8', errors='replace'):
            m = LABEL.match(line)
            if m:
                labels[m.group(1)] = os.path.basename(p)     # pasmo: labels are case-sensitive
    bad = 0
    resident = [os.path.join(src, f) for f in sorted(os.listdir(src)) if f.endswith('.asm')]
    for p in resident:
        if any(os.path.samefile(p, q) for q in inits):
            continue
        for n, line in enumerate(open(p, encoding='utf-8', errors='replace'), 1):
            c = code(line)
            m = LABEL.match(c)
            if m:
                c = c[m.end():]
            for w in WORD.findall(c):
                if w in labels and w not in ALLOWED:
                    print('%s:%d: %s (start-only, %s): %s' % (os.path.basename(p), n, w, labels[w],
                                                              line.rstrip()))
                    bad += 1
    if bad:
        raise SystemExit('initcheck: %d references from the resident core to the start-only code' % bad)
    print('initcheck: %d start-only labels in %d files, no resident reference' % (len(labels), len(inits)))


if __name__ == '__main__':
    main()
