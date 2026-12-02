"""Cherry-pick commits onto the current branch of the fork; changelog conflicts are resolved by pr_changelog.py,
any other conflict stops (the repo is left in the cherry-pick for a manual fix).

    python pr_pick.py COMMIT [COMMIT ...]"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..', '..', 'mz800emu-fork'))   # next to UC-UniMgr
CL = ['docs/cz/Changelog.txt', 'docs/en/Changelog.txt']


def git(*args, check=True):
    r = subprocess.run(['git', '-C', REPO] + list(args), capture_output=True, text=True)
    if check and r.returncode:
        sys.exit('git %s: %s%s' % (' '.join(args), r.stdout, r.stderr))
    return r


for c in sys.argv[1:]:
    r = git('cherry-pick', c, check=False)
    if r.returncode == 0:
        print('%s picked cleanly' % c)
        continue
    st = git('diff', '--name-only', '--diff-filter=U').stdout.split()
    other = [f for f in st if f not in CL]
    for f in st:
        if f in CL:
            subprocess.run([sys.executable, os.path.join(HERE, 'pr_changelog.py'), REPO, f, c], check=True)
            git('add', f)
    if other:
        sys.exit('%s: conflicts in %s, resolve by hand' % (c, ' '.join(other)))
    r = subprocess.run(['git', '-C', REPO, '-c', 'core.editor=true', 'cherry-pick', '--continue'],
                       capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout + r.stderr)
    print('%s picked (changelog resolved)' % c)
print(git('log', '--oneline', '-%d' % len(sys.argv[1:])).stdout)
