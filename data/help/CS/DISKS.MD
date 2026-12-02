# Obrazy disků

Karta napodobuje mechaniky MZ-800: jejich obrazy jsou soubory na SD kartě.

| Přípona | Mechanika |
|---------|-----------|
| DSK | disketa A až D |
| MZQ | Quick disk |
| MZR | RAM disk |
| MZE | EMM |
| HDF, MZS | disk SASI |

- **CR** na obrazu ho připojí; u diskety se manažer zeptá na mechaniku.
- RAM disk smí být jen pro čtení (**R**): karta pak zápisy ignoruje.
- **SHIFT+U** nebo **F9** (**SHIFT+F4**): připojené obrazy; písmeno mechaniky ji vysune.
- **F3**: obsah obrazu DSK, MZQ nebo MZR bez připojení.

## Nový obraz

**SHIFT+K** (**F5 Tools**, New disk image) vytvoří prázdný obraz v zobrazeném adresáři: vyberte druh, napište jméno (bez přípony dostane příponu druhu), **CR**. **ESC** zápis zastaví a rozepsaný soubor smaže. Pak manažer nabídne nový obraz připojit, stejně jako **CR** na něm: **CR** ho připojí (disketu do zvýrazněné mechaniky, napřed A; šipky vyberou jinou), **ESC** ho nechá nepřipojený.

- Quick disk (MZQ): naformátovaný, bez souborů.
- Disketa, Disk BASIC 320 KB nebo 640 KB: naformátovaná pro Disk BASIC MZ-800 (bez IPL: nebootuje).
- Disketa, CP/M 360 KB, 720 KB nebo 1,44 MB: prázdný adresář, jako disketa Lamačovy CP/M.
- RAM disk 64 KB, 256 KB nebo 1 MB (MZR): nuly; BASIC nebo CP/M si ho připraví, až ho použijí.

**CR** na novém obrazu ho připojí.

Druhý řádek obrazovky ukazuje, co je připojené: R RAM disk, Q Quick disk, A a B diskety.

[Obsah](INDEX.MD)
