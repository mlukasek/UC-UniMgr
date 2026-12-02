"""Check a module file (.umx) built by pasmo: header at C000h, size field equal to the file size, at most 16 KB, the
title at most 20 characters (the menu, the help), the key a capital letter (ALPHA+letter), a control code (CTRL+D
is 04h) or none.

    python tools/mkumx.py build/mod/NAME.umx
    python tools/mkumx.py --keys build/mod     every module there: no key twice, none of the core's

Header (docs/moduly.md): 'UMX', ABI, flags, menu, hotkey, 0, size (word), run (word), file (word), caps (word),
title (24 bytes), extensions (4 x 3 bytes), up to 40h.
"""
import glob
import os
import sys

BASE, SLOT = 0xC000, 0x4000
TITLE_MAX = 20                  # MOD_TITLEMAX in src/core/modules.asm
CORE_KEYS = {ord(c): 'the core' for c in 'RS'}  # br_cmd in src/core/browser.asm (they go first)
CORE_CTRL = {0x08: 'DEL', 0x0D: 'CR'}             # control codes the browser keeps (br_key)


def key_name(k):
    return 'ALPHA+' + chr(k) if 0x41 <= k <= 0x5A else 'CTRL+' + chr(k + 0x40)


def check(path):
    data = open(path, 'rb').read()
    if data[:3] != b'UMX':
        raise SystemExit('%s: no UMX header' % path)
    size = data[8] | data[9] << 8
    if size != len(data):
        raise SystemExit('%s: header size %d, file %d' % (path, size, len(data)))
    if len(data) > SLOT:
        raise SystemExit('%s: %d bytes, the slot has %d' % (path, len(data), SLOT))
    for name, off in (('run', 0x0A), ('file', 0x0C)):
        e = data[off] | data[off + 1] << 8
        if e and not BASE + 0x40 <= e < BASE + len(data):
            raise SystemExit('%s: %s entry %04X outside the module' % (path, name, e))
    title = data[0x10:0x28].split(b'\0')[0].decode('ascii')
    if len(title) > TITLE_MAX:
        raise SystemExit('%s: the title "%s" has %d characters, at most %d' % (path, title, len(title), TITLE_MAX))
    key = data[6]
    if key and not (0x41 <= key <= 0x5A or 0x01 <= key <= 0x1A) or key in CORE_CTRL:
        raise SystemExit('%s: key %02Xh: a capital letter, a control code (not DEL, CR) or 0' % (path, key))
    return data, title, key


def main(args):
    if args and args[0] == '--keys':
        owner = dict(CORE_KEYS)
        for path in sorted(glob.glob(os.path.join(args[1], '*.umx'))):
            _, title, key = check(path)
            if not key:
                continue
            if key in owner:
                raise SystemExit('%s: %s is also the key of %s' % (path, key_name(key), owner[key]))
            owner[key] = os.path.basename(path)
        print('module keys: %d, none twice' % (len(owner) - len(CORE_KEYS)))
        return
    path = args[0]
    data, title, key = check(path)
    print('%s: %d bytes, "%s", menu %d, key %s' % (path, len(data), title, data[5], key_name(key) if key else '-'))


if __name__ == '__main__':
    main(sys.argv[1:])
