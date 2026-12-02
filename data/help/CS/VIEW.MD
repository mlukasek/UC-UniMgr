# Prohlížení a úpravy souborů

**F3** nebo **SHIFT+V** ukáže vybraný soubor v nejlepším prohlížeči: manažer pozná soubor podle přípony.

| Soubor | Prohlížeč |
|--------|-----------|
| TXT, CFG, INI, ASM | text |
| MD | Markdown (jako tento manuál) |
| MZF, M12 | informace o programu: jméno, typ, velikost, adresy, hlavička šestnáctkově |
| MZT | nahrávky pásky |
| DSK | soubory na disketě |
| MZQ | soubory na Quick disku |
| MZR, IMG | RAM disk |
| VGM | přehrávač hudby |
| jiný | text nebo hex podle obsahu |

**TAB** v prohlížeči: soubor jako text, jako hex a zpět v jeho prohlížeči. V Markdownu TAB vybírá odkazy: text a hex souboru `.md` jsou v kontextovém menu (**SHIFT+CR**, View as text, View as hex).

## Text a hex

- **Šipky**: řádek; **SHIFT+UP**, **SHIFT+DOWN**: stránka
- **SHIFT+LEFT**, **SHIFT+RIGHT**: začátek, konec
- **SHIFT+A**: Sharp ASCII písmem stroje (řádky končí CR; soubor s CR a bez LF, text z MZ, má řádky podle CR i bez něj), znovu: japonským písmem, znovu: zpět
- **SHIFT+F**: najde text (velikost písmen nerozhoduje) od začátku obrazovky; **SHIFT+N**: další. Nalezený řádek se ukáže a text v něm inverzně. Pruh ukazuje, kam v souboru hledání došlo (text, který v souboru není, přečte soubor do konce: asi půl minuty na megabajt); **ESC** hledání zastaví.

Soubor může být libovolně velký: prohlížeč čte jen to, co ukazuje.

## Hudba (VGM)

**CR**, **F3** nebo **SHIFT+V** na souboru `.vgm` ho přehraje na PSG MZ-800 (SN76489). Soubory VGM ze Sega Master Systemu, Game Gear nebo BBC Micro hrají tak, jak jsou, z jiných (třeba Mega Drive) jen jejich část pro PSG. Soubor `.vgz` je zabalený: napřed ho rozbalte v PC (třeba přejmenovat na `.vgm.gz` a rozbalit 7-Zipem nebo gzipem).

Noty padají shora v barvě svého kanálu (žlutá, červená, bílá; šum vpravo), klávesnice pod nimi rozsvítí hrané klávesy, měřiče ukazují notu a hlasitost každého kanálu; pak název a autor ze souboru, čas a průběh. Soubor se smyčkou ji přehraje ještě jednou.

- **SPACE**: pauza, znovu: dál; na konci: od začátku
- **TAB**: soubor jako text a hex
- **T**: původní výška tónu zapnout a vypnout. Vpravo od měřičů jsou hodiny čipu, pro který soubor vznikl, a **[x] Pitch correction**: soubor pro hodiny NTSC (3,58 MHz) se přeladí pro PSG MZ-800 (3,55 MHz); bez toho hraje o 16 centů (asi 1 %) níž, šestinu půltónu. Soubor PAL (3,55 MHz) má hodiny jako MZ-800: **No correction needed**.
- **ESC**: zpět (PSG ztichne)

## Úpravy

**F4** nebo **SHIFT+E**: editor textu (do 23 KB). **CTRL+S** nebo **ALPHA+S** uloží, **ESC** se při změnách zeptá. **CTRL+F** nebo **ALPHA+F** najde text od kurzoru, **CTRL+N** nebo **ALPHA+N** další.

[Obsah](INDEX.MD)
