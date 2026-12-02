"""Firmware repo ..\\unicard-mk3b: check that GitHub and the author's server have not changed, then push to both.

Until the author decides how the two repos are kept in sync (docs/rozhodnuti.md), the changes go to both by hand.

    python tools/fwsync.py                                  check only, show what would be pushed
    python tools/fwsync.py --push                           check, then push main to both
    python tools/fwsync.py --push -b uc-api-rev2 -t V0.27   the same with more branches and tags

GitHub `main` = server `master`, the other branches have the same names. Tags archiv/* (old commits kept after a
branch was deleted) are not compared: some are only on GitHub.
It stops when the two repos differ because of a commit that is not here (somebody pushed to one of them) or when
a push would not be a fast-forward. It never forces. A ref that is newer on one side only because an earlier push
from here reached just one of them is fine (the next push completes it).
"""
import argparse
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..', 'unicard-mk3b'))
ARCHIVE = 'refs/tags/archiv/'


def git(repo, *args):
    r = subprocess.run(['git', '-C', repo] + list(args), stdout=subprocess.PIPE, text=True)
    if r.returncode:
        sys.exit('fwsync: git %s failed' % ' '.join(args))
    return r.stdout


def is_ancestor(repo, old, new):
    return subprocess.run(['git', '-C', repo, 'merge-base', '--is-ancestor', old, new],
                          stderr=subprocess.DEVNULL).returncode == 0


def server_name(name):
    return 'refs/heads/master' if name == 'refs/heads/main' else name


def remote_refs(repo, remote, server):
    """Branches and tags of a remote, the server's master renamed to main."""
    refs = {}
    for line in git(repo, 'ls-remote', remote).splitlines():
        sha, name = line.split('\t')
        if not name.startswith(('refs/heads/', 'refs/tags/')) or name.endswith('^{}'):
            continue
        if server and name == 'refs/heads/master':
            name = 'refs/heads/main'
        if name.startswith(ARCHIVE):
            continue
        refs[name] = sha
    return refs


def local_refs(repo):
    refs = {}
    for line in git(repo, 'for-each-ref', '--format=%(objectname) %(refname)', 'refs/heads', 'refs/tags').splitlines():
        sha, name = line.split(' ', 1)
        refs[name] = sha
    return refs


def short(name):
    return name.split('/', 2)[2]


def main():
    sys.stdout.reconfigure(line_buffering=True)     # in order with the output of git
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--push', action='store_true', help='push after the check')
    ap.add_argument('-b', '--branch', action='append', default=[], help='another branch to push')
    ap.add_argument('-t', '--tag', action='append', default=[], help='a tag to push')
    ap.add_argument('--repo', default=REPO, help='the local clone (default ..\\unicard-mk3b)')
    ap.add_argument('--github', default='origin', help='remote or URL of GitHub (default origin)')
    ap.add_argument('--server', default='server', help='remote or URL of the server (default server)')
    a = ap.parse_args()

    gh = remote_refs(a.repo, a.github, False)
    sv = remote_refs(a.repo, a.server, True)
    mine = local_refs(a.repo)
    bad, half = [], []
    for n in sorted(set(gh) | set(sv)):
        g, s = gh.get(n), sv.get(n)
        if g == s:
            continue
        m = mine.get(n)
        if m and m in (g, s):
            behind = s if g == m else g
            if behind is None or (n.startswith('refs/heads/') and is_ancestor(a.repo, behind, m)):
                half.append(short(n))
                continue
        bad.append('  %-24s GitHub %-7s server %-7s here %s' % (short(n), (g or '-')[:7], (s or '-')[:7],
                                                               (m or '-')[:7]))
    if bad:
        print('fwsync: GitHub and the server differ, somebody pushed. Nothing pushed:')
        print('\n'.join(bad))
        return 1
    print('fwsync: GitHub and the server match (%d refs)' % len(gh))
    if half:
        print('fwsync: only on one side yet, from an earlier push from here: %s' % ', '.join(half))

    todo = ['refs/heads/' + b for b in ['main'] + a.branch] + ['refs/tags/' + t for t in a.tag]
    work, lines = [], []
    for n in todo:
        m = mine.get(n)
        if not m:
            sys.exit('fwsync: %s is not in %s' % (short(n), a.repo))
        old = set()
        for side, refs in (('GitHub', gh), ('server', sv)):
            r = refs.get(n)
            if r == m:
                continue
            if r and (n.startswith('refs/tags/') or not is_ancestor(a.repo, r, m)):
                bad.append('  %s on %s (%s) is not behind %s here' % (short(n), side, r[:7], m[:7]))
            old.add(r)
        if not old:
            lines.append('  %-24s up to date (%s)' % (short(n), m[:7]))
            continue
        r = old.pop()                   # both sides behind are the same (checked above)
        if r and not bad:
            lines.append('  %-24s %s -> %s, %s commits' % (short(n), r[:7], m[:7],
                                                         git(a.repo, 'rev-list', '--count', r + '..' + m).strip()))
        elif not r:
            lines.append('  %-24s new (%s)' % (short(n), m[:7]))
        work.append(n)
    if bad:
        print('fwsync: not a fast-forward, merge first. Nothing pushed:')
        print('\n'.join(bad))
        return 1
    print('\n'.join(lines))
    if not work or not a.push:
        return 0
    git(a.repo, 'push', a.github, *['%s:%s' % (n, n) for n in work])
    git(a.repo, 'push', a.server, *['%s:%s' % (n, server_name(n)) for n in work])
    print('fwsync: pushed to GitHub and to the server')
    return 0


if __name__ == '__main__':
    sys.exit(main())
