"""Resolve the merge conflicts of the emulator's changelogs: our entries (HEAD) above the upstream ones, both kept;
only the conflict marker lines go. Bytes as they are (encoding, line ends)."""
import sys

for path in sys.argv[1:]:
    data = open(path, 'rb').read()
    lines = data.splitlines(keepends=True)
    out, n = [], 0
    for ln in lines:
        s = ln.rstrip(b'\r\n')
        if s.startswith(b'<<<<<<< ') or s == b'=======' or s.startswith(b'>>>>>>> '):
            n += 1
            continue
        out.append(ln)
    assert n % 3 == 0 and n, (path, n)
    open(path, 'wb').write(b''.join(out))
    print('%s: %d conflict(s) resolved, %d lines' % (path, n // 3, len(out)))
