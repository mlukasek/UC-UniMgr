# Procházení SD karty

Prohlížeč ukazuje aktuální adresář ve dvou sloupcích: napřed adresáře, pak soubory.

## Pohyb

- **Šipky**: kurzor; **LEFT**, **RIGHT** druhý sloupec
- **SHIFT+UP**, **SHIFT+DOWN**: stránka
- **SHIFT+LEFT**, **SHIFT+RIGHT**: první, poslední položka
- **Písmena**, **číslice**: další jméno, které tak začíná; rychle napsané celý začátek jména
- **ESC**, **BREAK**: nadřazený adresář

## Co udělá CR

| Položka | CR |
|---------|----|
| adresář | vejde do něj |
| MZF, M12 | spustí program |
| MZT | spustí ho; páska s více nahrávkami: jejich seznam |
| DSK, MZQ, MZR | připojí obraz |
| TXT, MD | ukáže ho |

## Joystick

Joystick v JOY1 nebo JOY2 ovládá všechno jako klávesy: směry jsou šipky (držené se opakují), palba 1 je **CR** (otevřít, spustit, ano), palba 2 je **ESC** (zpět, ne; zastaví i kopii nebo hledání).

V otázce (`[Y]es   [N]o`, mechanika `[A]  [B]  [C]  [D]` a další) je tlačítko, které vezme **CR**, inverzně, napřed Yes nebo první. **Šipky vlevo a vpravo** (i joystickem) zvýrazní jiné, **CR** (palba 1) ho vezme, písmeno vezme svoje tlačítko hned, **ESC** (palba 2) zruší.

## Řádek menu

`F1 Help`, `F2 Apps`, `F3 View`, `F4 Edit`, `F5 Tools`. Podržte samotný **SHIFT**: ukáže se `F6` až `F10`, správce souborů, oblíbené, karta, připojené obrazy a terminál (**SHIFT+F1** až **SHIFT+F5**).

## Hledání souborů

**CTRL+F** (**F5 Tools**, Find files): soubory a adresáře v zobrazeném adresáři a všech pod ním, jejichž jméno obsahuje napsaný text (velikost písmen nerozhoduje); s **\*** a **?** celé jméno (`*.MZF`, `HRA?.MZT`). **CR** na jednom z nich vás tam přenese, **ESC** zpět. Písmena napsaná v prohlížeči hledají jméno v zobrazeném adresáři.

## Oblíbené

**F7** (**SHIFT+F2**): oblíbené a naposledy spuštěné programy. **INST** přidá položku pod kurzorem, soubor i adresář; **CR** ji otevře (program se spustí jako CR tady); **DEL** ji ze seznamu odebere (napřed se zeptá, soubor zůstane); **SHIFT+UP**, **SHIFT+DOWN** ji posunou; **TAB** (nebo **RIGHT**, zpět **LEFT**) ukáže posledních deset spuštěných programů, **INST** tam jeden přidá do oblíbených. Seznamy jsou `/unicard/umgr/fav.cfg` a `recent.cfg`.

**SHIFT+CR** nebo **INST**: kontextové menu položky: Open, View, View as text, View as hex, Edit a další.

## Obrazovka

- Horní řádek: karta a její firmware, cloud, síť, hodiny.
- Druhý řádek: připojené obrazy (R RAM disk, Q Quick disk, A a B diskety).
- Dole: vybraná položka (datum, atributy, typ programu) a cesta.
- **SHIFT+S**: další třídění (A-Z, Z-A, AZaz, zaZA), manažer si ho pamatuje.

[Obsah](INDEX.MD)
