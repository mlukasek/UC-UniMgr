"""The volume cloud: (UC API rev 2, like MZPico and the mk3b firmware 0.31) with the own emulator build: the
emulator serves the folder in MZ800EMU_UNICARD_CLOUD instead of api.mzpico.com (a listing after three status reads,
a download in 4 KB per status read).

"cloud:" first in the root; into it and its folders, ".." back (the cursor on the folder left, at the end on
"cloud:"); a program run from the cloud (downloaded with the window and the progress, then loaded as any MZF);
ESC cancels a download; a file the server does not have: the reason in a message; the viewer on a cloud file;
a missing folder (no network): the reason, back to the root; without MZ800EMU_UNICARD_CLOUD "cloud:" all the
same (the mk3b fw 0.37 always has the volume), no key CLOUD=OFF, no pictogram.
The cloud pictogram left of the network (GETCONFIG STATUS CLOUD, fw 0.32; MZ800EMU_UNICARD_CLOUD_STATE sets it):
OK the cloud, WAIT blinking, FAIL, OFF and no key nothing (it waits real seconds: the clock).
The release 2.0.7 has no cloud: the test only checks that the root has no "cloud:" there.

    python tests/emu/run_cloud.py      (after build.cmd)
"""
import os
import shutil
import time

from common import DEV_EMU, ROOT, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start

TBF_NOFX = 2
RESULT = 0x4000


def mzf(body, load, exec_addr, name='TEST'):
    hdr = bytearray(128)
    hdr[0] = 1
    n = name.encode('ascii')
    hdr[1:1 + len(n)] = n
    hdr[1 + len(n)] = 0x0D
    hdr[0x12:0x14] = len(body).to_bytes(2, 'little')
    hdr[0x14:0x16] = load.to_bytes(2, 'little')
    hdr[0x16:0x18] = exec_addr.to_bytes(2, 'little')
    return bytes(hdr) + bytes(body)


def game():
    """At 3000h: 4000h = 5Ah, loop."""
    return mzf(bytes([0x3E, 0x5A, 0x32, 0x00, 0x40, 0x18, 0xFE]), 0x3000, 0x3000, 'GAME')


def big():
    """C000h bytes at 1200h: 4000h = A7h, loop (a download long enough for the window)."""
    body = bytearray(0xC000)
    body[:7] = bytes([0x3E, 0xA7, 0x32, 0x00, 0x40, 0x18, 0xFE])
    return mzf(body, 0x1200, 0x1200, 'BIG')


def cloud_dir():
    tag = os.environ.get('UC_TEST_TAG', '')
    d = os.path.join(ROOT, 'work', 'cloud-' + tag if tag else 'cloud')
    if os.path.isdir(d):
        shutil.rmtree(d)
    for rel, data in {'featured/Game.mzf': game(), 'featured/Big.mzf': big(), 'featured/note.txt': b'note\r\n',
                      'tools/x.txt': b'x',
                      'readme.txt': b'Hello from the cloud\r\nsecond line\r\n'}.items():
        p = os.path.join(d, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f:
            f.write(data)
    return d


def ran(emu, value, frames=900):
    for _ in range(frames // 20):
        emu.run(20)
        if emu.region('ram', RESULT, 1)[0] == value:
            return True
    return False


def text_has(text, s):
    return any(s in line for line in text)


def red66(emu):
    """Plane III in column 66 of row 0 (the left half of the cross over the cloud)."""
    p3 = emu.region('vram_phys_plane', 0, 8000, 2)
    return any(p3[(line * 80 + 66) >> 1] for line in range(8))


def status_read(emu):
    """Wait until the browser read GETCONFIG STATUS (net_link set: LINK + 1)."""
    t0 = time.time()
    while emu.byte(SYM['net_link']) == 0 and time.time() - t0 < 4:
        emu.run(25)
    return emu.byte(SYM['net_link']) != 0


def no_cloud(emu):
    return emu.byte(SYM['net_cloud']) == 0 and emu.byte(SYM['cloud_state']) == 0 and \
        screen(emu, SYM)[0][0][66:68] == '  '


def cursor_name(emu):
    """The name on row 23 (the entry under the cursor)."""
    return screen(emu, SYM)[0][23][1:30].rstrip()


def main():
    if not DEV_EMU:
        with Emu(unicard_sd=fresh_sd('sd-test-cloud'), unicard_rev2=False) as emu:
            start(emu, tb_flags=TBF_NOFX)
            idle(emu)
            check('release: no cloud: in the root', not text_has(screen(emu, SYM)[0], 'cloud:'))
        finish()
    os.environ['MZ800EMU_UNICARD_CLOUD'] = cloud_dir()
    sd = fresh_sd('sd-test-cloud')
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        caps = emu.word(SYM['uc_caps'])
        check('the mk3b with the cloud: CAP_CLOUD, no Wi-Fi (INFO [3] bit 0 is the cloud here, the network a cable)',
              caps & 0x20 and not caps & 0x08, '%04X' % caps)
        status_read(emu)
        text = screen(emu, SYM)[0]
        check('STATUS CLOUD=OK: the cloud in columns 66-67, not crossed out', emu.byte(SYM['net_cloud']) == 2
              and emu.byte(SYM['cloud_state']) == 1 and text[0][66:68] == '\x0c\x0d' and text[0][65] == ' '
              and text[0][68] == ' ' and not red66(emu), repr(text[0][64:72]))
        text = screen(emu, SYM)[0]
        check('root: cloud: first', cursor_name(emu) == 'cloud:', repr(text[23]))
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('cloud:/ listed', text[24].startswith('Path: cloud:/') and text_has(text, 'featured')
              and text_has(text, 'readme.txt'), repr(text[24]) + repr([l for l in text if 'featured' in l]))
        press(emu, 'DOWN')                  # .., featured
        check('cursor on featured', cursor_name(emu) == 'featured', cursor_name(emu))
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('cloud:/featured listed', text[24].startswith('Path: cloud:/featured') and text_has(text, 'Game.mzf')
              and text_has(text, 'Big.mzf'), repr(text[24]))
        press(emu, 'UP')                    # .. (Big.mzf, Game.mzf after it)
        press(emu, 'UP')
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('.. back to cloud:/ on featured', text[24].startswith('Path: cloud:/ ') and cursor_name(emu) == 'featured',
              repr(text[24]) + ' ' + cursor_name(emu))
        press(emu, 'UP')                    # ..
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('.. back to the root on cloud:', text[24].startswith('Path: / ') and cursor_name(emu) == 'cloud:',
              repr(text[24]) + ' ' + cursor_name(emu))

        # the viewer on a cloud file (API_FOPEN downloads first)
        press(emu, 'CR')
        emu.run(10)
        for _ in range(3):                  # .., featured, tools, readme.txt
            press(emu, 'DOWN')
        check('cursor on readme.txt', cursor_name(emu) == 'readme.txt', cursor_name(emu))
        alt(emu, 'V')
        emu.run(30)
        text = screen(emu, SYM)[0]
        check('viewer shows the cloud file', text_has(text, 'Hello from the cloud') and text_has(text, 'second line'),
              repr(text[:4]))
        press(emu, 'ESC')
        emu.run(10)

        # a program: download, then loaded as any MZF
        press(emu, 'UP')
        press(emu, 'UP')                    # featured
        press(emu, 'CR')
        emu.run(10)
        press(emu, 'DOWN')
        press(emu, 'DOWN')                  # .., Big.mzf, Game.mzf
        check('cursor on Game.mzf', cursor_name(emu) == 'Game.mzf', cursor_name(emu))
        press(emu, 'CR')
        check('confirmation', text_has(screen(emu, SYM)[0], 'Run Game.mzf?'))
        emu.key('Y')
        check('Game.mzf from the cloud ran', ran(emu, 0x5A))
        cache = os.path.join(sd, 'unicard', 'cloud.tmp')
        check('the download in /unicard/cloud.tmp', os.path.exists(cache) and open(cache, 'rb').read() == game())

    # a long download: the window with the progress, ESC cancels; then it runs
    with Emu(unicard_sd=fresh_sd('sd-test-cloud'), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'CR')
        emu.run(10)
        press(emu, 'DOWN')
        press(emu, 'CR')                    # featured
        emu.run(10)
        press(emu, 'DOWN')                  # Big.mzf
        press(emu, 'CR')
        emu.key('Y')
        seen = None
        for _ in range(40):
            emu.run(1)
            text = screen(emu, SYM)[0]
            if text_has(text, 'Downloading Big.mzf') and text_has(text, ' %'):
                seen = text
                break
        check('window: Downloading Big.mzf with the progress', seen is not None)
        press(emu, 'ESC')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('ESC: back in the browser, nothing ran', text[24].startswith('Path: cloud:/featured')
              and emu.region('ram', RESULT, 1)[0] != 0xA7, repr(text[24]))
        press(emu, 'CR')
        emu.key('Y')
        check('Big.mzf from the cloud ran', ran(emu, 0xA7, 2000))

    # the file manager (ALPHA+F), F5: a copy from the cloud to the SD card (the right panel "/": "/NAME" offered);
    # then the server does not have the file
    sd = fresh_sd('sd-test-cloud')
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        press(emu, 'CR')
        emu.run(10)
        press(emu, 'DOWN')
        press(emu, 'CR')
        emu.run(10)
        press(emu, 'DOWN')
        press(emu, 'DOWN')                  # Game.mzf
        alt(emu, 'F')
        check('the file manager: the left panel in the cloud directory',
              screen(emu, SYM)[0][1][2:39].strip(' ═') == 'cloud:/featured', repr(screen(emu, SYM)[0][1]))
        press(emu, 'F5')
        text = screen(emu, SYM)[0]
        check('copy from the cloud: /Game.mzf offered', text_has(text, 'Copy to') and text_has(text, '/Game.mzf')
              and not text_has(text, 'cloud:/featured/Game.mzf'), repr([l for l in text if 'Game' in l]))
        press(emu, 'CR')
        p = os.path.join(sd, 'Game.mzf')
        for _ in range(40):
            emu.run(10)
            if os.path.exists(p) and not text_has(screen(emu, SYM)[0], 'Copying'):
                break
        idle(emu)
        check('copy from the cloud: the file on the SD card', os.path.exists(p) and open(p, 'rb').read() == game())
        check('copy from the cloud: the right panel shows it', any('Game.mzf' in l[40:] for l in screen(emu, SYM)[0]))
        # a download that is not the size of the listing (the author 2026-11-25: a friend's copy on a failing network
        # ended well with a broken file): the copy deleted, a message
        press(emu, 'DOWN')                  # note.txt (listed 6 bytes)
        with open(os.path.join(os.environ['MZ800EMU_UNICARD_CLOUD'], 'featured', 'note.txt'), 'ab') as f:
            f.write(b'more bytes than listed\r\n')
        press(emu, 'F5')
        press(emu, 'CR')
        note = os.path.join(sd, 'note.txt')
        for _ in range(40):
            emu.run(10)
            if text_has(screen(emu, SYM)[0], 'broken download'):
                break
        text = screen(emu, SYM)[0]
        check('copy from the cloud, another size than listed: a message', text_has(text, 'note.txt: a broken download')
              and text_has(text, 'Deleted.'), repr([l for l in text if 'note' in l or 'Deleted' in l]))
        check('copy from the cloud, another size than listed: deleted', not os.path.exists(note))
        press(emu, 'CR')
        idle(emu)
        press(emu, 'UP')                    # Game.mzf again
        press(emu, 'F5', shift=True)    # F10
        check('F10: the browser in the cloud directory', screen(emu, SYM)[0][24].startswith('Path: cloud:/featured'),
              repr(screen(emu, SYM)[0][24]))
        os.remove(os.path.join(os.environ['MZ800EMU_UNICARD_CLOUD'], 'featured', 'Game.mzf'))
        press(emu, 'CR')
        emu.key('Y')
        emu.run(30)
        text = screen(emu, SYM)[0]
        check('missing file: the reason', text_has(text, 'Cloud: not found'), repr([l for l in text if 'loud' in l]))
        press(emu, 'CR')
        emu.run(10)
        check('back in the browser', screen(emu, SYM)[0][24].startswith('Path: cloud:/featured'))

    # CLOUD=FAIL (the card's check got no answer): no cloud (the author: no cross); WAIT: the cloud every other second
    os.environ['MZ800EMU_UNICARD_CLOUD_STATE'] = 'FAIL'
    with Emu(unicard_sd=fresh_sd('sd-test-cloud'), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        status_read(emu)
        emu.run(50)
        check('CLOUD=FAIL: no cloud, no cross', emu.byte(SYM['net_cloud']) == 3 and emu.byte(SYM['cloud_state']) == 0
              and screen(emu, SYM)[0][0][66:68] == '  ' and not red66(emu), str(emu.byte(SYM['net_cloud'])))
        t0 = time.time()                    # WAIT poked just after a STATUS (the next one 5 s later)
        while emu.byte(SYM['net_cnt']) != 4 and time.time() - t0 < 7:
            emu.run(5)
        emu.poke(SYM['net_cloud'], bytes([1]))
        t0 = time.time()
        while emu.byte(SYM['cloud_state']) == 0 and time.time() - t0 < 2:
            emu.run(5)
        seen = set()
        t0 = time.time()
        while time.time() - t0 < 2.2:
            emu.run(5)
            seen.add(emu.byte(SYM['cloud_state']))
        check('WAIT: the cloud blinks (no cross)', seen == {0, 1} and not red66(emu), str(seen))
    del os.environ['MZ800EMU_UNICARD_CLOUD_STATE']

    # the folder missing (the emulator: a card with the cloud, no network): entering cloud: says why and goes back
    os.environ['MZ800EMU_UNICARD_CLOUD'] = os.path.join(os.environ['MZ800EMU_UNICARD_CLOUD'], 'missing')
    with Emu(unicard_sd=fresh_sd('sd-test-cloud'), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check('no network: cloud: still offered (the card has the cloud)', cursor_name(emu) == 'cloud:')
        check('no network: CLOUD=OFF, no cloud pictogram', status_read(emu) and no_cloud(emu),
              str(emu.byte(SYM['net_cloud'])))
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('no network: the reason', text_has(text, 'Cloud: no network.'), repr([l for l in text if 'loud' in l]))
        press(emu, 'CR')
        emu.run(10)
        text = screen(emu, SYM)[0]
        check('back in the root on cloud:', text[24].startswith('Path: / ') and cursor_name(emu) == 'cloud:',
              repr(text[24]))
    # no MZ800EMU_UNICARD_CLOUD: the fw 0.37 has the volume cloud: always (the UC flag 80h), no server = no network
    del os.environ['MZ800EMU_UNICARD_CLOUD']
    with Emu(unicard_sd=fresh_sd('sd-test-cloud'), unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        check('no cloud folder: cloud: in the root all the same', cursor_name(emu) == 'cloud:', cursor_name(emu))
        check('no cloud folder: CLOUD=OFF, no cloud pictogram', status_read(emu) and no_cloud(emu))
    finish()


if __name__ == '__main__':
    main()
