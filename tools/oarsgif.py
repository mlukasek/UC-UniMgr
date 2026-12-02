"""The rowing of the Sharp boat as an animated GIF to edit, and the edited GIF back into data/logos.txt.

    python tools/oarsgif.py export [DIR]     DIR/oars.gif (to edit), oars-sheet.png (the frames side by side, also
                                             importable) and oars-preview.gif (only to look at: 8x, monitor aspect)
    python tools/oarsgif.py import FILE      FILE: the edited GIF, or a PNG sheet of the frames side by side

A pixel of the GIF is a pixel of the boat: 40 x 28 (the core draws each twice as wide; on the monitor about square).
Red (any colour but near black) = set, black = clear. Frame 0 is the boat at rest: edits to it change the logo
itself. Frames 1.. are the pictures of one stroke, played OAR_STROKES (3) times; their durations in the GIF are
their frames (20 ms each, at least 1). The rows that differ from frame 0 in any frame are the rows drawn (at most
the whole boat). An input scaled up by a whole number (320 x 224 ...) is taken too. Needs Pillow (not the build).
After the import: build.cmd.
"""
import os
import sys

from PIL import Image, ImageSequence

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LOGOS = os.path.join(ROOT, 'data', 'logos.txt')
W, H = 40, 28
RED, BLACK = (220, 50, 0), (0, 0, 0)
REST_MS = 1000                  # frame 0 in the GIF: a pause (the boat at rest)

sys.path.insert(0, HERE)
import genlogo  # noqa: E402


def load():
    logos = genlogo.read(LOGOS)
    boat = logos['sharp'][1]
    _, oars, (h, row0, frames) = logos['oars']
    h, row0 = int(h), int(row0)
    n = len(oars) // h
    rate = [int(x) for x in frames.split(',')]
    rate = rate * n if len(rate) == 1 else rate
    pics = []
    for i in range(n):
        rows = list(boat)
        rows[row0:row0 + h] = oars[i * h:(i + 1) * h]
        pics.append(rows)
    return boat, pics, rate


def to_image(rows, scale=1, sy=None):
    sy = sy or scale
    im = Image.new('P', (W, H))
    im.putpalette(list(BLACK) + list(RED) + [0, 0, 0] * 254)
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            im.putpixel((x, y), 1 if c == '#' else 0)
    if scale != 1 or sy != 1:
        im = im.resize((W * scale, H * sy), Image.NEAREST)
    return im


def export(out):
    boat, pics, rate = load()
    os.makedirs(out, exist_ok=True)
    frames = [to_image(boat)] + [to_image(p) for p in pics]
    dur = [REST_MS] + [20 * r for r in rate]
    frames[0].save(os.path.join(out, 'oars.gif'), save_all=True, append_images=frames[1:], duration=dur, loop=0,
                   optimize=False, disposal=1)
    sheet = Image.new('P', (W * len(frames), H))
    sheet.putpalette(list(BLACK) + list(RED) + [0, 0, 0] * 254)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * W, 0))
    sheet.save(os.path.join(out, 'oars-sheet.png'))
    big = [to_image(r, 8, 10) for r in [boat] + pics + pics + pics]
    big[0].save(os.path.join(out, 'oars-preview.gif'), save_all=True, append_images=big[1:],
                duration=[REST_MS] + [20 * r for r in rate] * 3, loop=0, optimize=False, disposal=1)
    print('oarsgif: %s: oars.gif (%d frames: the boat at rest and %d pictures), oars-sheet.png, oars-preview.gif'
          % (out, len(frames), len(pics)))


def rows_of(im):
    """An RGB frame -> 28 rows of '#' and '.', scaled down by a whole number if it is larger."""
    sx, sy = im.width // W, im.height // H
    if im.width != W * sx or im.height != H * sy or not sx or not sy:
        sys.exit('oarsgif: a frame is %d x %d, not 40 x 28 (or a whole multiple)' % im.size)
    out = []
    for y in range(H):
        row = ''
        for x in range(W):
            r, g, b = im.getpixel((x * sx + sx // 2, y * sy + sy // 2))[:3]
            row += '#' if max(r, g, b) > 64 else '.'
        out.append(row)
    return out


def read_frames(path):
    im = Image.open(path)
    if getattr(im, 'is_animated', False) and im.n_frames > 1:
        frames, dur = [], []
        for f in ImageSequence.Iterator(im):
            frames.append(rows_of(f.convert('RGB')))
            dur.append(f.info.get('duration', 60))
        return frames, dur
    im = im.convert('RGB')                  # a sheet: frames side by side
    sy = im.height // H
    sx = sy if sy else 1
    n = im.width // (W * sx)
    if n < 2:
        sys.exit('oarsgif: %s: one picture only (a GIF with frames, or a sheet of frames side by side)' % path)
    frames = [rows_of(im.crop((i * W * sx, 0, (i + 1) * W * sx, H * sy))) for i in range(n)]
    _, _, rate = load()
    dur = [REST_MS] + [20 * (rate[(i) % len(rate)]) for i in range(n - 1)]
    return frames, dur


def do_import(path):
    frames, dur = read_frames(path)
    rest, pics = frames[0], frames[1:]
    if not pics:
        sys.exit('oarsgif: no pictures after the boat at rest (frame 0)')
    changed = [y for y in range(H) if any(p[y] != rest[y] for p in pics)]
    if not changed:
        sys.exit('oarsgif: the frames are all the boat at rest')
    row0, row1 = min(changed), max(changed)
    h = row1 - row0 + 1
    rate = [max(1, min(255, int(round(d / 20.0)))) for d in dur[1:]]
    text = open(LOGOS, encoding='utf-8').read()
    lines = text.split('\n')
    i = lines.index('sharp 5') + 1
    old_boat = lines[i:i + H]
    lines[i:i + H] = rest
    j = next(k for k, ln in enumerate(lines) if ln.startswith('oars '))
    head = ['oars 5 %d %d %s' % (h, row0, ','.join(str(r) for r in rate))]
    body = []
    for k, p in enumerate(pics):
        body.append('# picture %d, %d frames' % (k + 1, rate[k]))
        body += p[row0:row1 + 1]
    lines = lines[:j] + head + body
    open(LOGOS, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines).rstrip('\n') + '\n')
    print('oarsgif: %s -> data/logos.txt: %d pictures, rows %d-%d of the boat, frames %s%s'
          % (path, len(pics), row0, row1, ','.join(str(r) for r in rate),
             '' if old_boat == rest else '; the boat at rest changed too'))


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == 'export':
        export(sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, 'work', 'oars'))
    elif len(sys.argv) == 3 and sys.argv[1] == 'import':
        do_import(sys.argv[2])
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
