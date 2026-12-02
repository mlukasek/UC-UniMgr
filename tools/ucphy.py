"""The Ethernet PHY of a running Unicard mk3b over ST-LINK (CubeProgrammer CLI, HOTPLUG: the core keeps running).
docs/hw-otazky.md 45: the PHY (a KSZ8081, ID 0022h 1561h; the firmware calls it KSZ8031) once held its RMII
output while the link stayed up, and only a new auto-negotiation brought the network back.

The firmware checks the link once a second over MDIO (main.c phy_eth_timeout: every 50 frames Eth_Link_ITHandler,
then ETH_RxWatchdog). While MDIO is ours the check is paused (phy_eth_timeout = 0), then restored (50). The address
comes from ../unicard-mk3b/APPbuild800/APP.map: it must be the build running on the card.

    python tools/ucphy.py read [REG ...]      PHY registers (hex; default: the useful ones)
    python tools/ucphy.py write REG VALUE     one PHY register (hex); write 0 3300 = restart the auto-negotiation
                                              (as unplugging the cable: the link drops for 2-3 s)
"""
import os
import re
import subprocess
import sys
import time

CLI = r"C:\Program Files\STMicroelectronics\STM32Cube\STM32CubeProgrammer\bin\STM32_Programmer_CLI.exe"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAP = os.path.join(ROOT, '..', 'unicard-mk3b', 'APPbuild800', 'APP.map')
MIIAR = 0x40028010              # ETH MACMIIAR, MACMIIDR
MIIDR = 0x40028014
PA = 0                          # KSZ8031_PHY_ADDRESS of the firmware
CR = 4 << 2                     # MDC HCLK/102, as the firmware
REGS = (0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x15, 0x16, 0x17, 0x18, 0x1B, 0x1E, 0x1F)


def cp(*args):
    r = subprocess.run([CLI, '-c', 'port=SWD', 'mode=HOTPLUG', *args], capture_output=True, text=True,
                       errors='replace')
    return r.stdout + r.stderr


def rd(addr, n):
    vals = []
    for line in cp('-r32', '0x%08X' % addr, str(n)).splitlines():
        m = re.match(r'0x[0-9A-F]{8} : (.*)', line.strip())
        if m:
            vals += [int(x, 16) for x in m.group(1).split()]
    return vals


def wr(addr, v):
    return 'Error' not in cp('-w32', '0x%08X' % addr, '0x%08X' % v)


def timeout_addr():
    with open(MAP, encoding='latin-1') as f:
        for line in f:
            m = re.match(r'\s+phy_eth_timeout\s+(0x[0-9a-fA-F]{8})\s+Data\s+4\s', line)
            if m:
                return int(m.group(1), 16)
    sys.exit('phy_eth_timeout not in ' + MAP)


def pause(addr):
    v = rd(addr, 4)
    if len(v) != 1 or v[0] > 50:
        sys.exit('phy_eth_timeout at 0x%08X reads %s, not 0-50: another firmware build? Nothing written.' % (addr, v))
    for _ in range(5):
        wr(addr, 0)
        time.sleep(0.3)
        if rd(addr, 4) == [0]:
            return
    sys.exit('could not pause the link check')


def resume(addr):
    wr(addr, 50)
    print('link check resumed: phy_eth_timeout =', rd(addr, 4))


def mdio_read(reg):
    for _ in range(3):
        wr(MIIAR, PA << 11 | reg << 6 | CR | 1)     # (CubeProgrammer reports a failed verify: MB clears)
        v = rd(MIIAR, 8)
        if len(v) == 2 and (v[0] >> 6) & 0x1F == reg and not v[0] & 1:
            return v[1] & 0xFFFF
    return None


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ('read', 'write') or (sys.argv[1] == 'write' and len(sys.argv) != 4):
        sys.exit(__doc__)
    addr = timeout_addr()
    pause(addr)
    try:
        if sys.argv[1] == 'read':
            for reg in [int(x, 16) for x in sys.argv[2:]] or REGS:
                v = mdio_read(reg)
                print('reg %02Xh: %s' % (reg, '----' if v is None else '%04X' % v))
        else:
            reg, val = int(sys.argv[2], 16), int(sys.argv[3], 16)
            wr(MIIDR, val)
            if rd(MIIDR, 4) != [val]:
                sys.exit('MIIDR not set, nothing written')
            wr(MIIAR, PA << 11 | reg << 6 | CR | 2 | 1)
            time.sleep(0.2)
            print('reg %02Xh <- %04X, MIIAR %s' % (reg, val, ['%08X' % x for x in rd(MIIAR, 4)]))
    finally:
        resume(addr)


main()
