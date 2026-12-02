"""Setting modules (M7): network (network.cfg), cardcfg (unicard.cfg and the switch files), clock (RTC).
With the own emulator build also the network module on a card with the UC API rev 2 (SETCONFIG, STATUS).

The emulator does not set its RTC (docs/vyvoj.md), so the clock module reports the card refusing it.

    python tests/emu/run_settings.py      (after build.cmd)
"""
import os

from common import DEV_EMU, Emu, SYM, check, finish, fresh_sd, idle, alt, press, screen, start, type_text

TBF_NOFX = 2

NETWORK = (b'# network of the card\r\n[NETWORK]\r\nIPADDR = 192.168.1.10\r\nNETMASK=255.255.255.0\r\n'
           b'GATEWAY=192.168.1.1 ; the router\r\nFTP_NAME=sharp\r\n')
UNICARD = b'[MZ800]\r\nVGA=640x480@60\r\nBORDER=5\r\n[MZ700]\r\nVGA=800x600@60\r\n'


def find(text, s):
    return any(s in line for line in text)


def main():
    sd = fresh_sd(extra={'unicard/network.cfg': NETWORK, 'unicard/unicard.cfg': UNICARD})
    with Emu(unicard_sd=sd) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        # network: the values from the file
        alt(emu, 'N')
        text, _ = screen(emu, SYM)
        check('network: form', find(text, 'Network and FTP (network.cfg)'))
        check('network: IP from the file', find(text, 'IP address            192.168.1.10'),
              repr([l for l in text if 'IP' in l]))
        check('network: gateway without the comment', find(text, 'Gateway               192.168.1.1 '))
        check('network: FTP user', find(text, 'FTP user              sharp'))
        check('network: game relay field', find(text, 'Game relay (NET)'), repr(text))
        # IP .10 -> .77, DNS 8.8.8.8 (a new key)
        press(emu, 'CR')
        text, attrs = screen(emu, SYM)
        row = [r for r in range(25) if 'IP address' in text[r]][0]
        col = text[row].index('192.168.1.10')
        cur = col + len('192.168.1.10')
        check('editing: the field highlighted (A_EDIT), the cursor after the text',
              attrs[row][col:cur] == 'e' * 12 and attrs[row][cur] != 'e', attrs[row][col - 2:cur + 4])
        blink = set()
        for _ in range(8):
            emu.run(5)
            blink.add(screen(emu, SYM)[1][row][cur])
        check('editing: the cursor blinks', len(blink) == 2, repr(blink))
        press(emu, 'DEL')
        press(emu, 'DEL')
        type_text(emu, '77')
        press(emu, 'CR')
        for _ in range(3):
            press(emu, 'DOWN')
        press(emu, 'CR')
        type_text(emu, '8.8.8.8')
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('network: edited', find(text, '192.168.1.77') and find(text, '8.8.8.8'))
        press(emu, 'S')
        check('network: S alone does not save', not find(screen(emu, SYM)[0], 'Switch the card off'))
        alt(emu, 'S')
        text, _ = screen(emu, SYM)
        check('network: saved message', find(text, 'Switch the card off and on'), repr([l for l in text if 'Saved' in l]))
        press(emu, 'BREAK')
        data = open(os.path.join(sd, 'unicard', 'network.cfg'), 'rb').read()
        check('network.cfg: IP replaced, spacing kept', b'IPADDR = 192.168.1.77\r\n' in data, repr(data))
        check('network.cfg: DNS added at the start', data.startswith(b'DNSADDR=8.8.8.8\r\n# network'), repr(data[:40]))
        check('network.cfg: comment and other keys kept', b'GATEWAY=192.168.1.1 ; the router\r\n' in data
              and b'FTP_NAME=sharp\r\n' in data and data.endswith(b'\r\n'))
        check('network.cfg: empty fields not added', b'DNSADDR2' not in data and b'HWADDR' not in data
              and b'TIMEZONE' not in data and b'NTP_SERVER' not in data and b'NETRELAY' not in data
              and b'DHCP' not in data, repr(data))
        # a wrong address is refused
        alt(emu, 'N')
        press(emu, 'CR')
        type_text(emu, '9')
        press(emu, 'CR')
        alt(emu, 'S')
        check('network: wrong IP refused', find(screen(emu, SYM)[0], 'An address is not right'))
        press(emu, 'CR')
        press(emu, 'BREAK')
        check('network: ESC cancels', open(os.path.join(sd, 'unicard', 'network.cfg'), 'rb').read() == data)
        # card settings
        alt(emu, 'C')
        text, _ = screen(emu, SYM)
        check('cardcfg: VGA from [MZ800]', find(text, 'VGA output            640x480@60'),
              repr([l for l in text if 'VGA' in l]))
        check('cardcfg: border', find(text, 'Border colour         5'))
        check('cardcfg: mouse off', find(text, 'PS/2 mouse (port 71h) [ ] no'))
        press(emu, 'CR')                # the list of VGA modes, the current one chosen
        text, attrs = screen(emu, SYM)
        check('cardcfg: VGA list', find(text, '800x600@72'))
        press(emu, 'DOWN')
        press(emu, 'CR')                # 640x480@73
        for _ in range(5):
            press(emu, 'DOWN')
        press(emu, 'CR')                # mouse on
        alt(emu, 'S')
        press(emu, 'BREAK')
        data = open(os.path.join(sd, 'unicard', 'unicard.cfg'), 'rb').read()
        check('unicard.cfg: VGA of MZ800 changed, MZ700 kept',
              data == b'[MZ800]\r\nVGA=640x480@73\r\nBORDER=5\r\n[MZ700]\r\nVGA=800x600@60\r\n', repr(data))
        check('mouse.cfg created', os.path.exists(os.path.join(sd, 'unicard', 'mouse.cfg')))
        alt(emu, 'C')
        for _ in range(5):
            press(emu, 'DOWN')
        check('cardcfg: mouse on read back', find(screen(emu, SYM)[0], 'PS/2 mouse (port 71h) [x] yes'))
        press(emu, 'SPACE')             # SPACE changes a check box as CR (the author 2026-12-02)
        check('cardcfg: SPACE: mouse off', find(screen(emu, SYM)[0], 'PS/2 mouse (port 71h) [ ] no'))
        press(emu, 'SPACE')
        check('cardcfg: SPACE again: on', find(screen(emu, SYM)[0], 'PS/2 mouse (port 71h) [x] yes'))
        press(emu, 'UP')
        press(emu, 'SPACE')             # on a number nothing (no editing: DOWN and CR then change the mouse)
        press(emu, 'DOWN')
        press(emu, 'CR')
        check('cardcfg: SPACE on another field: nothing', find(screen(emu, SYM)[0], 'Border colour         5')
              and find(screen(emu, SYM)[0], 'PS/2 mouse (port 71h) [ ] no'))
        alt(emu, 'S')
        press(emu, 'BREAK')
        check('mouse.cfg deleted', not os.path.exists(os.path.join(sd, 'unicard', 'mouse.cfg')))
        # clock
        alt(emu, 'T')
        text, _ = screen(emu, SYM)
        row = [l for l in text if 'Date (DD.MM.YYYY)' in l]
        check('clock: date of the card', row and row[0].split('Date (DD.MM.YYYY)')[1].strip()[2:3] == '.', repr(row))
        press(emu, 'CR')
        for _ in range(10):
            press(emu, 'DEL')
        type_text(emu, '31.02.1999')
        press(emu, 'CR')
        alt(emu, 'S')
        check('clock: wrong date refused', find(screen(emu, SYM)[0], 'Wrong date or time.'))
        press(emu, 'CR')
        press(emu, 'CR')
        for _ in range(10):
            press(emu, 'DEL')
        type_text(emu, '24.12.2030')
        press(emu, 'CR')
        alt(emu, 'S')
        text, _ = screen(emu, SYM)
        if DEV_EMU:
            check('clock: set', find(text, 'Date and time set.'), repr([l for l in text if 'date' in l.lower()]))
            press(emu, 'CR')
            alt(emu, 'T')             # the card's clock reads back the new date
            row = [l for l in screen(emu, SYM)[0] if 'Date (DD.MM.YYYY)' in l]
            check('clock: read back', row and '24.12.2030' in row[0], repr(row))
            press(emu, 'BREAK')
        else:
            # the release 2.0.7 has no RTC set
            check('clock: the emulator refuses the setting (no RTC set yet)', find(text, 'did not take'),
                  repr([l for l in text if 'date' in l.lower()]))
            press(emu, 'CR')
        check('back in the browser', screen(emu, SYM)[0][24].startswith('Path: /'))
    if DEV_EMU:
        rev2_network()
    finish()


def rev2_network():
    """Network module on a card with the UC API rev 2: the state in the title, SETCONFIG of the changed fields only
    (the card uses them at once), the state again in the message."""
    sd = fresh_sd('sd-test-rev2', extra={'unicard/network.cfg': NETWORK})
    with Emu(unicard_sd=sd, unicard_rev2=True) as emu:
        start(emu, tb_flags=TBF_NOFX)
        idle(emu)
        alt(emu, 'N')
        text, _ = screen(emu, SYM)
        check('rev2 network: title with the state', find(text, 'Network and FTP: IP 192.168.1.10, link 1, NTP OFF'),
              repr([l for l in text if 'Network' in l]))
        for _ in range(8):
            press(emu, 'DOWN')          # time zone
        press(emu, 'CR')
        type_text(emu, 'CET-1CEST,M3.5.0,M10.5.0/3')
        press(emu, 'CR')
        press(emu, 'DOWN')
        press(emu, 'DOWN')
        press(emu, 'DOWN')              # DHCP (after NTP server and game relay)
        press(emu, 'CR')
        text, _ = screen(emu, SYM)
        check('rev2 network: new fields', find(text, 'Time zone (POSIX TZ)  CET-1CEST,M3.5.0,M10.5.0/3')
              and find(text, 'Address from DHCP     [x] yes'), repr([l for l in text if 'zone' in l or 'DHCP' in l]))
        alt(emu, 'S')
        text, _ = screen(emu, SYM)
        check('rev2 network: applied message', find(text, 'Saved, the card uses it now.')
              and find(text, 'IP 192.168.1.10, link 1, NTP KEPT'), repr([l for l in text if 'IP' in l or 'Saved' in l]))
        press(emu, 'CR')
        data = open(os.path.join(sd, 'unicard', 'network.cfg'), 'rb').read()
        check('rev2 network.cfg: TIMEZONE and DHCP by SETCONFIG', b'TIMEZONE=CET-1CEST,M3.5.0,M10.5.0/3' in data
              and b'DHCP=1' in data, repr(data))
        check('rev2 network.cfg: unchanged keys untouched', b'IPADDR = 192.168.1.10\r\n' in data
              and b'GATEWAY=192.168.1.1 ; the router\r\n' in data, repr(data))
        alt(emu, 'N')                 # DHCP off again: DHCP=0
        for _ in range(11):
            press(emu, 'DOWN')
        press(emu, 'CR')
        alt(emu, 'S')
        press(emu, 'CR')
        data = open(os.path.join(sd, 'unicard', 'network.cfg'), 'rb').read()
        check('rev2 network.cfg: DHCP=0', b'DHCP=0' in data, repr(data))
        alt(emu, 'T')                 # the clock module: the NTP state in the title
        text, _ = screen(emu, SYM)
        check('rev2 clock: NTP state in the title', find(text, 'Date and time of the card (NTP: KEPT)'),
              repr([l for l in text if 'Date and time' in l]))
        press(emu, 'BREAK')
        check('rev2: core running', emu.byte(SYM['core_state']) == 1)


if __name__ == '__main__':
    main()
