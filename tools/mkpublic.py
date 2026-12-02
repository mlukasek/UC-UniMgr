"""Export the public repository of Unicard Manager from this (private, development) one. The author 2026-12-02: a new
public repository with the chosen files only, this one stays private; the code as it is, the documents without the
internal notes, MZ-UniPi and mk4 (docs/rozhodnuti.md).

    python tools/mkpublic.py [--out DIR] [--ref REF]

The files committed at REF (default HEAD) that are public are written to DIR (default ../UC-UniMgr, the clone of the
public repository github.com/mlukasek/UC-UniMgr; this one is UC-UniMgr-dev), the files there that are no longer
public are deleted (DIR/.git stays). DIR must be that clone, a new or empty folder, or a folder under work/. Then in
DIR by hand: git add -A, git commit, git push (on the author's word).

Public: src, tools, tests, data, docs/img, build.cmd, README.md, LICENSE, .gitattributes, .gitignore and the documents
of PUBLIC_DOCS. Not: CLAUDE.md, .mcp.json and the internal documents (the state, the decisions, the plan, the questions
for the hardware, the correspondence about the emulator, the releases). In the public documents (README.md, docs,
data/help) a link to a file that is not public becomes its text (not in code: there links are examples) and the lines
of REPLACE are replaced. The export fails when a public document still names MZ-UniPi or mk4, when a link points to a
missing file, or when a line of REPLACE is no longer in its document (it changed: update REPLACE).
Python 3, the standard library only.
"""
import argparse
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PUBLIC_DIRS = ('src/', 'tools/', 'tests/', 'data/', 'docs/img/')
PUBLIC_FILES = ('README.md', 'LICENSE', 'build.cmd', '.gitattributes', '.gitignore')
PUBLIC_DOCS = ('docs/api.md', 'docs/moduly.md', 'docs/ovladani.md', 'docs/fileman.md', 'docs/font.md')
CRLF = ('.cmd', '.bat')                     # .gitattributes: eol=crlf in the working tree
FORBIDDEN = re.compile(r'unipi|mk4', re.I)  # not in the public documents (the code keeps them)
INTERNAL = re.compile(r'\b(vyvoj|rozhodnuti|hw-otazky|plan|m6-navrh|ovladani-navrh|napady|pr-mz800emu|vydani)\.md\b')

# The lines of the public documents that name what is not public: (old, new), each old exactly once in its document.
REPLACE = {
    'docs/api.md': [
        ('**Cíl:** jedno API pro mk3b a MZ-UniPi, kompatibilní s MZPico, kde to jde',
         '**Cíl:** jedno API pro Unicard mk3b a další karty, kompatibilní s MZPico, kde to jde'),
        ('| 1 | deska (jen při [0] = 2): 01h Unicard mk3b, 02h MZ-UniPi, 03h Unicard mk4 (STM32H750, firmware mk3b; '
         'ostatní bajty jako 01h). Typ počítače dává REVD [3]. |',
         '| 1 | deska (jen při [0] = 2): 01h Unicard mk3b, jiné hodnoty jiné karty. Typ počítače dává REVD [3]. |'),
        ('Příznaky dovolí kartě (třeba UniPi v začátcích) ohlásit',
         'Příznaky dovolí kartě (třeba nové, v začátcích) ohlásit'),
        ('Firmware původních autorů, MZ-UniPi (přes Wi-Fi Pica) a DPI-1 mají',
         'Firmware původních autorů a DPI-1 mají'),
        ('návrh 2026-11-13 pro UniPi a DPI-1, manažer', 'návrh 2026-11-13 pro karty s Wi-Fi, manažer'),
    ],
}

PUBLIC_URL = re.compile(r'github\.com[:/]mlukasek/UC-UniMgr(\.git)?$')   # (this one is UC-UniMgr-dev)
LINK = re.compile(r'\[([^\]]*)\]\(([^)\s]+)\)')
CODE = re.compile(r'(``.*?``|`[^`]*`)')     # inline code: its links are examples, not links


def git(*args):
    return subprocess.run(['git', '-C', ROOT] + list(args), check=True, capture_output=True).stdout


def is_public(path):
    return path.startswith(PUBLIC_DIRS) or path in PUBLIC_FILES or path in PUBLIC_DOCS


def is_doc(path):
    return path.endswith('.md') and (path == 'README.md' or path.startswith(('docs/', 'data/help/')))


def target(doc, href):
    """The repository path of a relative link of the document doc, or None (a web link, an anchor)."""
    if re.match(r'[a-z]+:', href) or href.startswith('#'):
        return None
    href = href.split('#')[0]
    return os.path.normpath(os.path.join(os.path.dirname(doc), href)).replace('\\', '/')


def outside_code(line, fn):
    """fn on the parts of a line outside inline code."""
    return ''.join(p if i % 2 else fn(p) for i, p in enumerate(CODE.split(line)))


def public_doc(doc, text, public, errors, notes):
    """The public text of a document: the replacements, the links to files that are not public as their text."""
    for old, new in REPLACE.get(doc, ()):
        if text.count(old) != 1:
            errors.append('%s: a line of REPLACE found %d times (the document changed): %s' % (doc, text.count(old),
                                                                                                old[:60]))
        text = text.replace(old, new)

    def link(m):
        t = target(doc, m.group(2))
        if t is None or t in public:
            return m.group(0)
        notes.append('%s: the link to %s left as text' % (doc, t))
        return m.group(1)
    lines, fenced = [], False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'):
            fenced = not fenced
        lines.append(line if fenced else outside_code(line, lambda p: LINK.sub(link, p)))
    text = '\n'.join(lines)
    fenced = False
    for n, line in enumerate(text.splitlines(), 1):
        if FORBIDDEN.search(line):
            errors.append('%s:%d: names what is not public: %s' % (doc, n, line.strip()[:100]))
        if line.lstrip().startswith('```'):
            fenced = not fenced
        if fenced:
            continue
        for part in CODE.split(line)[::2]:
            for m in LINK.finditer(part):
                t = target(doc, m.group(2))
                if t is not None and t not in public:
                    errors.append('%s:%d: a link to a missing file: %s' % (doc, n, m.group(2)))
        if INTERNAL.search(line):
            notes.append('%s:%d: names an internal document (not a link): %s' % (doc, n, INTERNAL.search(line).group(0)))
    return text


def check_out(out):
    """The export deletes what is not public in DIR: only into a clone of the public repository, an empty or new
    folder, or a folder under work/ (a preview). Never into this repository (before the folder of this one was
    renamed to UC-UniMgr-dev, ../UC-UniMgr was this one)."""
    if not os.path.exists(out) or not os.listdir(out):
        return
    if os.path.samefile(out, ROOT):
        sys.exit('mkpublic: %s is this repository, not the public one' % out)
    work = os.path.join(ROOT, 'work')
    if os.path.commonpath([os.path.realpath(out), os.path.realpath(work)]) == os.path.realpath(work):
        return
    url = subprocess.run(['git', '-C', out, 'remote', 'get-url', 'origin'], capture_output=True).stdout.decode().strip()
    if not os.path.isdir(os.path.join(out, '.git')) or not PUBLIC_URL.search(url):
        sys.exit('mkpublic: %s is not a clone of the public repository (origin %r)' % (out, url))


def main():
    ap = argparse.ArgumentParser(description='export the public repository')
    ap.add_argument('--out', default=os.path.join(os.path.dirname(ROOT), 'UC-UniMgr'))
    ap.add_argument('--ref', default='HEAD')
    a = ap.parse_args()
    check_out(a.out)
    files = git('ls-tree', '-r', '--name-only', a.ref).decode('utf-8').splitlines()
    public = set(f for f in files if is_public(f))
    errors, notes, out = [], [], {}
    for f in sorted(public):
        data = git('show', '%s:%s' % (a.ref, f))
        if is_doc(f):
            data = public_doc(f, data.decode('utf-8'), public, errors, notes).encode('utf-8')
        if f.endswith(CRLF):
            data = data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        out[f] = data
    for n in notes:
        print('note: ' + n)
    if errors:
        for e in errors:
            print('ERROR: ' + e)
        sys.exit('mkpublic: %d errors, nothing written' % len(errors))
    os.makedirs(a.out, exist_ok=True)
    written = removed = 0
    for f, data in out.items():
        p = os.path.join(a.out, f)
        os.makedirs(os.path.dirname(p) or a.out, exist_ok=True)
        if not os.path.exists(p) or open(p, 'rb').read() != data:
            open(p, 'wb').write(data)
            written += 1
    for d, dirs, names in os.walk(a.out, topdown=True):
        dirs[:] = [x for x in dirs if not (d == a.out and x == '.git')]
        for n in names:
            rel = os.path.relpath(os.path.join(d, n), a.out).replace('\\', '/')
            if rel not in out:
                os.remove(os.path.join(d, n))
                removed += 1
    for d, dirs, names in os.walk(a.out, topdown=False):
        if d != a.out and '.git' not in os.path.relpath(d, a.out).split(os.sep) and not os.listdir(d):
            os.rmdir(d)
    print('mkpublic: %s (%s): %d public files of %d, %d written, %d removed' % (a.out, a.ref, len(out), len(files),
                                                                             written, removed))


if __name__ == '__main__':
    main()
