# F2 Apps

**F2** otevře vaše aplikace: každá připojí obrazy a spustí program jedním výběrem v menu.

Jsou v `/unicard/umgr/apps.cfg`, textovém souboru, který si napíšete (vzor je `apps-example.cfg`):

```
[Bad Apple MZ-800 demo]
RAM-RO: /MZR/badapple.mzr
RUN: /MZF/badapple.mzf

[CP/M z diskety]
A: /DSK/cpm.dsk
REBOOT
```

| Krok | Co udělá |
|------|----------|
| `A: cesta` | disketa do mechaniky A (B:, C:, D:) |
| `A: -` | vysune mechaniku A |
| `RAM: cesta` | RAM disk (`RAM-RO:` jen pro čtení) |
| `QD: cesta` | Quick disk (`EMM:`, `SASI:`) |
| `RUN: cesta` | spustí program (`RUN-J:` japonsky) |
| `REBOOT` | restartuje počítač |

`RUN` a `REBOOT` jsou poslední kroky; bez nich se ukážou připojené obrazy. Řádky začínající `;` nebo `#` jsou poznámky.

[Obsah](INDEX.MD)
