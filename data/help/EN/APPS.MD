# F2 Apps

**F2** opens your applications: each mounts images and runs a program by one choice in the menu.

They are in `/unicard/umgr/apps.cfg`, a text file you write (the example is `apps-example.cfg`):

```
[Bad Apple MZ-800 demo]
RAM-RO: /MZR/badapple.mzr
RUN: /MZF/badapple.mzf

[CP/M from the floppy]
A: /DSK/cpm.dsk
REBOOT
```

| Step | What it does |
|------|--------------|
| `A: path` | a floppy into drive A (B:, C:, D:) |
| `A: -` | ejects drive A |
| `RAM: path` | the RAM disk (`RAM-RO:` read-only) |
| `QD: path` | the Quick disk (`EMM:`, `SASI:`) |
| `RUN: path` | runs the program (`RUN-J:` Japanese) |
| `REBOOT` | resets the computer |

`RUN` and `REBOOT` are the last steps; without them the mounted images are shown. Lines starting with `;` or `#` are comments.

[Contents](INDEX.MD)
