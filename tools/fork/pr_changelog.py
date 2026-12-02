"""Resolve a changelog conflict of a cherry-pick onto another base: the entries the picked commit added (theirs)
above the base's ones (HEAD); entries of the theirs side that are only context of our branch are dropped.

    python pr_changelog.py REPO FILE COMMIT

An entry of the theirs side is kept when its first line is one of the lines COMMIT added to FILE. Bytes as they
are."""
import subprocess
import sys

repo, path, commit = sys.argv[1], sys.argv[2], sys.argv[3]
diff = subprocess.run(['git', '-C', repo, 'show', '--format=', commit, '--', path], capture_output=True).stdout
added = set(l[1:].rstrip(b'\r\n') for l in diff.splitlines() if l.startswith(b'+') and not l.startswith(b'+++'))
full = path if path.startswith('/') or ':' in path else repo + '/' + path
data = open(full, 'rb').read()
lines = data.splitlines(keepends=True)
out, i, nconf, nkept = [], 0, 0, 0
while i < len(lines):
    s = lines[i].rstrip(b'\r\n')
    if not s.startswith(b'<<<<<<< '):
        out.append(lines[i])
        i += 1
        continue
    nconf += 1
    j = i + 1
    ours = []
    while lines[j].rstrip(b'\r\n') != b'=======':
        ours.append(lines[j])
        j += 1
    j += 1
    theirs = []
    while not lines[j].rstrip(b'\r\n').startswith(b'>>>>>>> '):
        theirs.append(lines[j])
        j += 1
    i = j + 1
    entries, cur = [], []
    for ln in theirs:
        if ln.startswith(b'\t- ') and cur:
            entries.append(cur)
            cur = []
        cur.append(ln)
    if cur:
        entries.append(cur)
    kept = [e for e in entries if e[0].rstrip(b'\r\n') in added]
    nkept += len(kept)
    for e in kept:
        out.extend(e)
        if e[-1].strip():
            out.append(b'\r\n' if e[-1].endswith(b'\r\n') else b'\n')
    out.extend(ours)
assert nconf, path
nadded = sum(1 for a in added if a.startswith(b'\t- '))
print('%s: %d conflict(s), kept %d entries of %d added by %s' % (path, nconf, nkept, nadded, commit))
assert nkept == nadded, 'an entry of the commit was not found in the conflict'
open(full, 'wb').write(b''.join(out))
