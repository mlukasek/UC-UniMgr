# Unicard Manager 3.0

Správce souborů a ovládací program karty **Unicard mk3b** pro počítač **Sharp MZ-800**.
Nahrazuje Unicard Manager V2.11b.

![Prohlížeč SD karty](docs/img/browser.png)

**Stav: 3.0 beta 3** (prosinec 2026). Ověřeno na Sharp MZ-800 s Unicard mk3b.

## Co umí

- **Prohlížeč SD karty:** dva sloupce v režimu 640×200 (80×25), česká jména souborů (CP852, háčky a čárky ve
  fontu stroje), hledání psaním začátku jména, čtyři způsoby třídění, kontextové menu, hodiny karty.
- **Spouštění programů:** MZF, MZT a M12, i s japonskou znakovou sadou. U pásky MZT s více nahrávkami seznam,
  ze kterého se spustí vybraná. Informace z hlavičky (jméno, typ, adresy) u MZF i u každé nahrávky MZT.
- **Oblíbené a naposledy spuštěné programy** (F7): adresáře i soubory jedním výběrem.
- **Obrazy:** připojení a odpojení disket (A:–D:), Quick disku, RAM disku (i jen pro čtení), EMM a SASI.
- **F2 Apps:** předem nastavené sady, které připojí obrazy a spustí program jedním výběrem v menu.
- **Moduly ze SD karty:**
  - jedno prohlížení (F3): manažer pozná soubor a ukáže ho v nejlepším prohlížeči, TAB přepne na text a hex;
  - Markdown (`.md`) s odkazy a manuál manažeru v angličtině a češtině (F1 Help, Manual);
  - servery FTP jako svazek `ftp:` (firmware 0.38): procházení, kopírování oběma směry, seznam serverů v nastavení
    (SHIFT+P);
  - editor textu, nahrávky programových souborů MZF, MZT a M12;
  - správce souborů se dvěma panely (kopie, přesun, přejmenování, mazání, nové adresáře);
  - nové prázdné obrazy: diskety Disk BASIC a CP/M, Quick disk, RAM disk (SHIFT+K);
  - hledání souborů na kartě (CTRL+F), textu v prohlížeči (SHIFT+F) a v editoru (CTRL+F);
  - ovládání joystickem (JOY1, JOY2): šipky, palba 1 CR, palba 2 ESC;
  - přehrávač hudby VGM (Sega Master System, Game Gear) na PSG s padajícími notami, klávesnicí a měřiči;
  - obsah obrazů DSK, MZQ a MZR (adresáře CP/M, RomWBW, RAM soubor MZ-800 BASICu, mapa obsazení);
  - nastavení karty (VGA, border, PS/2 myš…), sítě a FTP, datum a čas;
  - terminál (telnet), informace o kartě a paměti.
- **Cloud** `cloud:` (programy ze serveru MZPico) a lišta průběhu u dlouhých operací.
- **Dálkové ovládání:** s firmwarem 0.37 bere manažer i klávesy poslané kartě po síti, jako by je někdo psal
  (`tools/ucremote.py`, [docs/api.md](docs/api.md) §4.9). Hodí se k automatizaci a zkouškám.

## Snímky

Z emulátoru mz800emu s ukázkovou SD kartou, obraz 640×200 s každým řádkem dvakrát jako na monitoru
(`tools/emu/readme_shots.py`).

| ![F2 Apps](docs/img/apps.png)<br>**F2 Apps:** sady z `apps.cfg` | ![Kontextové menu](docs/img/context.png)<br>**Kontextové menu** položky (SHIFT+CR) |
|---|---|
| ![Připojené obrazy](docs/img/mounts.png)<br>**Připojené obrazy** (SHIFT+U) | ![Správce souborů](docs/img/fileman.png)<br>**Správce souborů** (SHIFT+F) |
| ![Kopie](docs/img/copy.png)<br>**Kopie** na pozadí karty s lištou průběhu | ![Viewer](docs/img/view.png)<br>**Viewer** textu (SHIFT+V) |
| ![Obsah diskety CP/M](docs/img/dskview.png)<br>**Obsah diskety** CP/M (SHIFT+K) | ![RAM soubor BASICu](docs/img/mzrview.png)<br>**RAM soubor** MZ-800 BASICu v obrazu MZR (SHIFT+M) |

## Požadavky

- **Sharp MZ-800.** S rozšířením VRAM (MZ-1R25) barevně, bez něj jednobarevně. MZ-700 a MZ-1500 zatím ne.
- **Unicard mk3b:**
  - s firmwarem 0.26 funguje prohlížení, spouštění, připojování obrazů a prohlížeče;
  - kopírování, cloud, síť, terminál a rychlý posun v souborech potřebují rozšíření **UC API rev 2**
    ([docs/api.md](docs/api.md)), tedy firmware 0.34 a novější;
  - svazek `ftp:` a PS/2 myš potřebují firmware 0.38; k betě je přiložená jeho testovací verze 0.38b2.
- **MZPico:** podle API by měl fungovat, na HW zatím neověřeno.

## Instalace

1. Balíček `UC-UniMgr-3.0-beta3.zip` rozbalte do kořene SD karty. Přidá nebo přepíše:
   - `/unicard/umgr800.mzf`: manažer;
   - `/unicard/umgr/`: moduly, manuál (`help/`), japonskou znakovou sadu (`fonts/japan.cgf`) a ukázku
     `apps-example.cfg`;
   - `/unicard/mzfloader.cfg`: zavaděč karty spouští `/unicard/umgr800.mzf`.

   Vlastní nastavení (`apps.cfg`, `sort.cfg`, `fm.cfg`, `term.cfg`, `help.cfg`, oblíbené `fav.cfg`,
   `recent.cfg`) v balíčku nejsou, rozbalení je nepřepíše.
2. **Zpět na V2.11b:** do `/unicard/mzfloader.cfg` vraťte cestu ke staré verzi (obvykle `/unicard/mgr800.mzf`).
   Obě verze mohou být na kartě vedle sebe.
3. **Firmware 0.38b2** (jen Unicard mk3b; testovací verze 0.38, `unicard.app` v příloze vydání
   `unicard800_fw038b2.zip`, změny v textu vydání). Beta funguje i s firmwarem 0.37 (sharpwiki.cz), jen bez
   svazku `ftp:` a PS/2 myši. Nový firmware:
   - starý `/unicard.app` napřed přejmenujte, např. na `/unicard.037`, ať se dá vrátit;
   - nový `unicard.app` zkopírujte do kořene SD karty;
   - zavaděč karty ho po zapnutí nahraje, když se liší od nahraného firmwaru.


## Ovládání v kostce

Podrobně v [docs/ovladani.md](docs/ovladani.md). V manažeru je manuál v menu F1 Help (Manual, SHIFT+M; anglicky
a česky, L přepne) a seznam kláves na `?`.

| Klávesy | Co dělají |
|---|---|
| šipky, SHIFT+šipky, HOME | pohyb, o stránku, na začátek a konec |
| CR | otevře adresář, spustí program, připojí obraz, otevře soubor v jeho modulu |
| BREAK, ESC | o adresář výš, zpět, zavřít |
| písmena, číslice | hledání jména |
| SHIFT+CR, INST | kontextové menu položky |
| F3, F4 | prohlížení (manažer pozná soubor: obsah obrazů, text, hex; TAB přepíná), editor |
| F1, F2, F5 | menu Help, Apps, Tools |
| SHIFT podržet, F6–F10 | řádek menu ukáže F6–F10 (SHIFT+F1–F5): správce souborů, oblíbené a naposledy spuštěné, karta, připojené obrazy, terminál |
| SHIFT+písmeno | modul: V prohlížení, E editor, F správce souborů, U připojené obrazy, I informace, B terminál, N síť, C karta, T čas |
| SHIFT+S | další třídění (A-Z, Z-A, AZaz, zaZA) |
| SHIFT+R | reboot |

Místo SHIFT+písmeno funguje i ALPHA+písmeno.

## F2 Apps

Sady v `/unicard/umgr/apps.cfg`. Vzor je `apps-example.cfg`, celý formát v [docs/ovladani.md](docs/ovladani.md).

```
[Bad Apple MZ-800]
RAM-RO: /MZR/bad_apple_MZ800.mzr
RUN: /MZF/bad_apple_MZ.mzf

[CP/M z diskety]
A: /DSK/cpm.dsk
REBOOT
```

Kroky jsou `A:`–`D:`, `RAM:`, `RAM-RO:`, `QD:`, `EMM:`, `SASI:`, `RUN:` (`RUN-J:` s japonskou sadou) a `REBOOT`.
Mínus (`A: -`) jednotku vysune.

## Vývojové moduly (vypnuté)

Leží v `/unicard/umgr/disabled/`, manažer je nenačte. Zapnou se přesunem do `/unicard/umgr/`.

- **Diagnostika** (CTRL+D): režim obrazovky, atributy, celý font, kódy kláves, dialogy, lišty průběhu.
- **Bus load test** (SHIFT+L): čtení z portů karty různou hustotou a jeho vliv na VGA výstup karty (proto manažer
  čte z karty nejvýš bajt každých 42 T).

## Testovací programy

`build.cmd` přeloží i malé programy na zkoušení skutečného MZ-800 s kartou. Ve vydání nejsou: na SD kartu je
zkopírujte a spusťte z manažeru. Většina běží v režimu MZ-700 a výsledek ukáže na obrazovce.

| Program | Co zkouší |
|---|---|
| `build/uctest.mzf` (UCTEST) | firmware karty: každá zkouška UC API rev 2 vypíše OK nebo FAIL, výsledek uloží do `/UCTEST/RESULT.TXT`; pracuje v `/UCTEST` a své soubory po sobě smaže |
| `build/wftest.mzf` (WFTEST) | zápis do VRAM v režimu MZ-700 přes registr formátu zápisu WF jako na skutečném GDG (12 případů); ověřila se s ním oprava firmwaru karty i emulátoru mz800emu |
| `build/iowait.mzf` (IOWAIT) | čekací stavy portů karty 50h a 51h při čtení i zápisu proti portu bez zařízení, měřené čítačem 8253 |
| `build/joytest.mzf` (JOYTEST) | joysticky JOY1 a JOY2 a myši živě: myš Atari ST (Amiga) a MSX v portu joysticku, PS/2 myš karty na portu 71h |
| `build/sharpasc.mzf` (SHARPASC) | znaky Sharp ASCII 20h–FFh tak, jak je ukáže MZ sám (převod monitoru), k porovnání s prohlížečem manažeru (SHIFT+A) |
| `build/cputime.mzf` (CPUTIME) | jak dlouho běží kód OpenCPU (ARM) na kartě, k porovnání s emulátorem; jádra ARM jsou v `src/test/cputime_arm.bin` |

## Překlad

Potřeba: Python 3 a [pasmo](https://pasmo.speccy.org/) 0.5.3.

```
build.cmd
python tools/runtests.py
python tools/mkrelease.py --fw <unicard.app> --fw-version <verze>
```

Výsledek je `build/umgr800.mzf`, strom SD karty `build/sd/` a balíček ve `work/release/`. Testy běží v emulátoru
[mz800emu](https://github.com/michalhucik/mz800emu): vydaná verze 2.0.7 vedle repa a build s emulací UC API rev 2
z větve `uc-api-rev2` forku [mlukasek/mz800emu](https://github.com/mlukasek/mz800emu). Formát modulů a API jádra
jsou v [docs/moduly.md](docs/moduly.md), ovládání v [docs/ovladani.md](docs/ovladani.md).

## Autoři a práva

- Unicard Manager 3.0: Martin Lukášek, 2026.
- Vychází z práce Michala Hučíka (ORDOZ), Bohumila Nováčka (NOBOMI) a Michala Medka (Mikeš).
- Háčky a čárky ve fontu podle CP/M J. Lamače (L.E.C.).
- `fonts/japan.cgf`: japonská znaková sada Sharp MZ-700 (CG-ROM), převzatá z V2.11b.
- Firmware Unicard mk3b: Bohumil Nováček (NOBOMI) a autoři uvedení v jeho zdrojových souborech; rozšíření
  UC API rev 2 Martin Lukášek.

## Licence

GPL-3.0, viz [LICENSE](LICENSE). Firmware Unicard mk3b má vlastní licence podle svých zdrojových souborů.
