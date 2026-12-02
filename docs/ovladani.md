# Ovládání manažeru

Pravidla ovládání, která platí v jádře i v modulech. Vznikla z ovladani-navrh.md (rešerše,
důvody) a z rozhodnutí autora 2026-11-13 (rozhodnuti.md). Nový modul se jimi řídí.

## Zásady

1. **ESC/BREAK = zpět nebo zrušit:** jediná klávesa pro opuštění okna, menu i modulu.
2. **CR = výchozí akce nebo potvrzení:** otevřít položku, editovat pole, odpovědět ano. Obrazovku ani okno CR
   nezavírá. Výjimka jsou zprávy (`API_MSG`), které zavře jakákoli klávesa.
3. **Pohyb:**
   - šipky po položce;
   - SHIFT+UP/DOWN o stránku (MZ-800 nemá PGUP/PGDN);
   - SHIFT+LEFT/RIGHT na začátek a konec, HOME taky na začátek;
   - LEFT/RIGHT bez SHIFT: vodorovný pohyb, ve dvou sloupcích prohlížeče sloupec.
4. **Písmena a číslice v seznamu hledají jméno.** Ve formulářích a v editoru se jimi píše, v menu vybírají
   položku (písmeno vlevo).
5. **Příkazy jsou SHIFT+písmeno, všude stejné** (autor 2026-11-13; dřív ALPHA+písmeno, ALPHA je ale úzká klávesa
   mezi SHIFT a mezerníkem):
   - ALPHA+písmeno funguje dál jako druhá cesta; ovladač bere ALPHA jako přeřaďovač, samotná nic nedělá;
   - kde se píše text (vstupní řádek, editor), dělá SHIFT velká písmena a příkaz je jen ALPHA+písmeno;
   - `API_GETKEY` vrátí obojí jako zvláštní kód `K_ALT` + 0–25 (CF = 1); odpovědi písmenem (Y/N, písmeno v menu,
     jednotka) berou SHIFT+písmeno jako písmeno;
   - S uložit: ve formulářích SHIFT+S, v editoru ALPHA+S nebo CTRL+S;
   - modul má v hlavičce jedno písmeno, to je jeho zkratka SHIFT+písmeno;
   - CTRL+D je diagnostika (vývojový modul, od 2026-12-01 vypnutý v `/unicard/umgr/disabled/`), CTRL+F hledání
     souborů (od 2026-11-25), ostatní CTRL+písmeno jsou volné pro moduly.
6. **F-klávesy jako Norton Commander a M602** (autor 2026-11-25):
   - F1 Help, F2 Apps a F5 Tools jsou menu;
   - F3 View a F4 Edit jsou přímé akce;
   - F6–F10 (SHIFT+F1–F5) jsou akce dalších modulů. Lišta je ukáže hned, když se SHIFT drží samotný (autor
     2026-11-25: „by se měly ty klávesy v menu změnit hned“).

   MZ-800 má jen 5 F-kláves. Nápověda je i na `?`.
7. **Co se děje, je vidět:**
   - napsaný začátek jména (`Find: MUS`);
   - třídění vpravo na řádku cesty, zarovnané na konec čáry řádku 22: `Sort: A-Z` (`Z-A`, `AZaz`, `zaZA`),
     S inverzně jako klávesa SHIFT+S;
   - síť vlevo od hodin (jen v prohlížeči): kabel připojený nebo odpojený, Wi-Fi vějířek s 1–3 oblouky podle
     síly signálu (bez ní plný), při připojování bliká (kabel po zapnutí, než naskočí linka, nejvýš 15 s); bez
     sítě (vytažený kabel, Wi-Fi odpojená nebo chyba) je piktogram přeškrtnutý červeným křížkem (jednobarevně
     bílým, s černým lemem);
   - terminál (SHIFT+B): stav spojení na řádku 0, menu F1 nebo CTRL+] (BREAK patří vzdálenému programu jako ESC);
   - cloud vlevo od sítě (jen v prohlížeči, karta s fw 0.32): obláček bliká, dokud karta server `api.mzpico.com`
     neověří, svítí, když odpovídá, a není, když neodpovídá nebo není síť;
   - režim modulu v jeho záhlaví (prohlížení: `TEXT`, `HEX`, `SHARP`);
   - zkratky vpravo v menu;
   - modul s vlastními příkazy má dole řádek kláves.

## Prohlížeč

| Klávesy | Co dělají |
|---|---|
| šipky, SHIFT+šipky, HOME | pohyb (zásada 3) |
| CR | adresář otevře, program spustí (MZT s víc nahrávkami: seznam modulu `prog`, CR na nahrávce ji spustí; od 2026-11-25, autor: „Víc nahrávek → seznam“), obraz připojí (RAM disk i jen pro čtení: [R]ead-only), soubor otevře v modulu jeho přípony (text a `.md` k prohlížení) |
| F3, SHIFT+V | prohlížení: nejlepší prohlížeč souboru (obsah obrazů DSK, MZQ, MZR; text; jiný soubor text nebo hex podle obsahu), TAB přepne text, hex a zpět (autor 2026-11-25: „prostě dá view na soubor, manažer pozná co je to za soubor“) |
| F4, SHIFT+E | editor |
| SHIFT+CR, INST | kontextové menu položky (níže) |
| BREAK, ESC | nadřazený adresář; při hledání podle písmen jen hledání ukončí (od 2026-11-15, autor: „Já bych tam dal BREAK/ESC místo DEL … z toho DEL mám pořád strach, že si něco máznu“; DEL v prohlížeči nic nedělá) |
| písmena, číslice | další jméno začínající tímto znakem, dokola. Znaky napsané do 1 s hledají celý začátek jména. Velikost písmen ani diakritika nerozhodují (`C` najde i `Čaj`). Znak, který nic nenajde, se zahodí. Jiná klávesa nebo uplynulý čas hledání ukončí |
| SHIFT+R | reboot (s dotazem); na řádku menu je `Reboot` se zvýrazněným R |
| SHIFT+U | připojené obrazy |
| SHIFT+I | informace |
| SHIFT+H, `?` | nápověda |
| SHIFT+S | další třídění: A-Z, Z-A, AZaz, zaZA dokola (AZaz a zaZA rozlišují velikost písmen, pořadí bajtů; pamatuje se v `/unicard/umgr/sort.cfg`) |
| SHIFT+písmeno modulu | modul: V prohlížení, E edit, F správce souborů, B terminál, C karta, T čas, N síť, P servery FTP, K nový obraz (K, Q, M a D od 2026-11-25 nejsou: obsah obrazů i hlavičky programů ukáže V) |
| CTRL+D | diagnostika (modul `diag`, jen zapnutý: vývojová pomůcka v `/unicard/umgr/disabled/`) |
| CTRL+F | hledání souborů v zobrazeném adresáři a pod ním (modul `find`, od 2026-11-25) |
| joystick JOY1, JOY2 | směry jsou šipky (s opakováním), palba 1 CR, palba 2 ESC; všude, kde klávesy (od 2026-11-25, autor: „pojď na ovládání joystickem“) |
| F1, F2, F5 | menu Help, Apps, Tools |
| F6–F10 (SHIFT+F1–F5) | správce souborů, oblíbené, karta, připojené obrazy, terminál (F-klávesy modulů; od 2026-11-25 F7 oblíbené, F9 připojené obrazy, čas jen v F5 Tools a SHIFT+T) |

**Řádek menu:** `F1Help F2Apps F3View F4Edit F5Tools`, klávesy F1–F5 inverzně (autor 2026-11-13). Od 2026-11-25
F-klávesy jako Norton Commander a M602 (autor: „na F1 bych dal Help, na F2 Apps, jako je, na F3 View a na F4 Edit,
F5 pak můžou být další položky menu“):
- F1 Help: Manual (manuál v `.md`, anglicky a česky), Keys, Information (moduly menu Help). Diagnostika (CTRL+D)
  a Bus load test (SHIFT+L) od 2026-12-01 vypnuté v `/unicard/umgr/disabled/` (autor: „jsou to vývojové pomůcky“);
- F2 Apps: aplikace z `/unicard/umgr/apps.cfg` (níže);
- F3 View a F4 Edit: přímé akce modulů, menu nemají;
- F5 Tools: `Sort: next order` (SHIFT+S) a moduly skupin File, Disk a Setup v tomto pořadí (správce souborů,
  terminál, připojené obrazy, karta, čas, síť);
- **SHIFT podržený samotný** hned přepne řádek na `F6Files F7Fav F8Card F9Mount F10Term`, po puštění zpět (autor
  2026-11-25: oblíbené na SHIFT+F2 vedle F2 Apps, „Co to dát na SHIFT+F2?“; Mount na F9, Clock z řádku pryč).
  SHIFT+F1–F5 jsou F6–F10 i bez čekání. Zpoždění brání blikání při SHIFT+písmeno a SHIFT+šipkách.

F-klávesu si modul zabere v hlavičce ([moduly.md](moduly.md)). Bez modulu zůstane místo na řádku prázdné.

V menu UP/DOWN, CR nebo písmeno položky ji spustí, LEFT/RIGHT a F1, F2, F5 jiné menu (Help, Apps, Tools dokola),
ESC zavře. Vpravo u položky je
zkratka (`SHIFT+V`, `CTRL+D`). Písmeno položky je inverzně jako F1–F5 na řádku menu, na vybrané položce (inverzní
pruh) normálně (autor 2026-11-15).

**F2 Apps** (autor 2026-11-15: „nabídky, které vyvolají posloupnost akcí, třeba Bad Apple MZ-800 demo namapuje
RAMdisk … a spustí …“, „Konfiguraci bych dělal asi v textovém souboru a nedělal bych na to editor“): předem
nastavené sady v `/unicard/umgr/apps.cfg`. Položka menu je název sady (až 29 znaků), klávesy podle pořadí `1`–`9`,
pak `A`–`Z` (autor 2026-11-15; dřív první písmeno názvu). Sada začíná řádkem `[název]`, pak kroky po řádcích, v tomto pořadí:

| Krok | Co udělá |
|---|---|
| `A: /cesta/obraz.dsk` (také `B:`, `C:`, `D:`) | disketa do mechaniky; `A: -` mechaniku vysune |
| `RAM: /cesta/obraz.mzr` | RAM disk pro čtení i zápis; `RAM-RO:` jen pro čtení (atribut obrazu, jako R v dialogu) |
| `QD:`, `EMM:`, `SASI:` | Quick disk, EMM, disk SASI |
| `RUN: /cesta/program.mzf` | spustí program bez ptaní, v jeho adresáři (jako CR v prohlížeči); `RUN-J:` s japonskou znakovou sadou. Poslední krok |
| `REBOOT` | hned restartuje počítač, bez dotazu a bez panelu (jako Reboot; po připojení diskety ji IPL nabootuje). Poslední krok; od 2026-11-15, autor: „Hodí se to po namountování Floppy“ |

- Prázdné řádky a řádky začínající `;` nebo `#` se přeskočí, velikost písmen klíčových slov je jedno, mezery kolem
  cesty se ignorují.
- Bez `RUN` a `REBOOT` se nakonec ukáže panel připojených obrazů. Klíčové slovo bez hodnoty (`REBOOT`) smí být bez
  dvojtečky.
- Neznámý krok, chybějící obraz (`Image not found:`) nebo neúspěšné připojení: hláška s řádkem, zbytek sady se
  neprovede.
- Bez `apps.cfg` ukáže menu `(empty) /unicard/umgr/apps.cfg`.
- Ukázka formátu je ve vydání jako `/unicard/umgr/apps-example.cfg` (`data/apps-example.cfg`). Vlastní `apps.cfg`
  vydání nikdy nepřepíše.

**Klávesy v dialozích** (od 2026-11-15, autor: „[Y]es apod. tak zkus znegovat to Y, inverzně“): ve spodním
žlutém řádku dialogu je písmeno v `[x]` černě na žluté (mono inverzně), např. `[Y]es   [N]o`, `[A]  [B]  [C]  [D]`
(`keys_rev` ve `win.asm`, platí pro dialogy jádra i modulů). Panel připojených obrazů má písmena jednotek také
v závorkách: `[A] Floppy A`.

**Výchozí volba v dialozích** (od 2026-11-26, autor: „není jasné co potvrzuju prvním tlačítkem, … naznačit default
výběr a mít možnost ho šipkami změnit, to samé by pak mohlo jít i klávesnicí - default volba by šla na CR“):
tlačítko pro CR je inverzně, šipky vlevo a vpravo (i nahoru a dolů, kvůli joysticku) zvýrazní jiné, CR (palba 1)
vezme zvýrazněné, písmeno svoje tlačítko, ESC (palba 2) zruší. Zvýrazněné je první tlačítko, tedy Yes jako dřív
CR (autor: „všude Yes jako dnes“), u volby mechaniky A. Nově tak CR funguje i tam, kde dřív nedělalo nic (uložit
v editoru, volba mechaniky).

**Kontextové menu** (SHIFT+CR, INST) se otevře pod položkou, a když se tam nevejde, nad ní. Obsahuje:
1. Open (co udělá CR);
2. u souboru View (V), View as text (T), View as hex (X) a Edit (E), tedy moduly na F3 a F4;
3. ostatní moduly, které otevírají soubory s příponou položky (`MF_FILE`), bez prohlížečů (ty jsou ve View),
   u adresáře žádné;
4. ostatní moduly skupiny File.

Nové moduly se v něm objeví samy. LEFT/RIGHT v něm nic nedělají.

## Moduly

| Modul | Klávesy |
|---|---|
| prohlížení (`view`) | TAB text, hex a zvláštní prohlížeč (je-li pro příponu), SHIFT+A Sharp ASCII písmem stroje, japonským písmem a zpět CP852 (od 2026-11-25; v Sharp ASCII končí řádek CR), pohyb, SHIFT+F najde text (od začátku obrazovky, čte soubor dál po 4 KB, ESC zastaví), SHIFT+N další, ESC zpět |
| editor (`edit`) | psaní (SHIFT velká písmena), pohyb, DEL backspace, SHIFT+INST smaže znak, ALPHA+S nebo CTRL+S uložit, ALPHA+F nebo CTRL+F najde text od kurzoru, ALPHA+N nebo CTRL+N další, ESC (s dotazem, je-li změna) |
| hledání souborů (`find`, CTRL+F) | část jména, nebo celé jméno s `*` a `?`; seznam celých cest (pager s pruhem), CR přenese prohlížeč na soubor, ESC zpět |
| přehrávač VGM (`vgm`, CR, V, F3 na `.vgm`) | SPACE pauza a dál (na konci od začátku), TAB text a hex, T původní výška tónu (soubor NTSC), ESC zpět (PSG ztichne) |
| formuláře (`network`, `cardcfg`, `clock`) | UP/DOWN pole, CR edituje pole, zaškrtávací políčko i SPACE (autor 2026-12-02: „je to celkem zvyklost“), SHIFT+S uložit, ESC zrušit |
| oblíbené (`fav`, F7 = SHIFT+F2) | TAB Favourites a Recent, LEFT Favourites, RIGHT Recent (autor 2026-12-02); pruh UP/DOWN; CR otevře (adresář v prohlížeči, soubor jako CR v prohlížeči); INST přidá položku prohlížeče (v Recent vybraný program do oblíbených); DEL (backspace; autor: „mazání přes DEL“, maže jen řádek seznamu), F8 nebo SHIFT+INST odebere s dotazem; SHIFT+UP/DOWN posune oblíbenou; ESC zpět |
| servery FTP (`ftpcfg`, SHIFT+P) | pruh UP/DOWN, CR upraví server (formulář), INST nebo F7 nový, F8 nebo SHIFT+INST smaže (s dotazem; DEL ne, je to backspace), ESC zpět; každá změna se hned zapíše do `ftp.cfg` |
| obsah obrazů (`dskview`, `mzqview`, `mzrview`; přes V, F3) | pohyb, TAB soubor jako text (pak hex, zpět sem), ESC zpět; CR je volné pro budoucí „otevřít“ |
| Markdown a manuál (`mdview`; `.md` přes V, F3, CR; F1 Help, Manual, SHIFT+M) | šipky řádek, LEFT/RIGHT a SHIFT+UP/DOWN stránka, SHIFT+LEFT/RIGHT začátek a konec, TAB a SHIFT+TAB další a předchozí odkaz na celé stránce (pruh, obrazovka se k němu posune; autor 2026-11-25: „TAB skákal po hyperlincích, to je celkem zvyklost“), CR ho otevře (stránka `.md` tady, ESC zpět; `#kotva` její nadpis; jiný soubor prohlížení), ESC zpět o stránku, jinak ven, L druhý jazyk manuálu. Text a hex `.md` jen z kontextového menu. Tučné, kurzíva a podtržené odkazy písmem (2026-11-25) |
| programy (`prog`; přes V, F3, CR na MZT) | MZF a M12 s jednou nahrávkou: stránka s informacemi (pruh na jménu, CR spustí); seznam nahrávek: pruh, CR spustí vybranou (dotaz Run?, J japonské znaky), V informace o ní v okně nad seznamem (CR v něm spustí, ESC zpět); TAB text a hex, ESC zpět |
| diagnostika (`diag`) | M zpráva, Q otázka, E vstupní řádek, P lišty průběhu, ESC zpět |
| zátěž sběrnice (`busload`, ALPHA+L, jen beta) | P port 51h/EAh, 1–5 a 0 `INIR`, 6–9 `INI` po 42–26 T, M obrazovka 640/320, SPACE start, klávesa stop, ESC zpět |
| správce souborů (`fileman`) | TAB panel, F5 kopie, F6 přesun, F7 adresář, F8 smazání, INST a `+ - *` značky, písmena hledají, BREAK/ESC o adresář výš (v kořeni zpět), F10 zpět (podrobně [fileman.md](fileman.md)) |

**Hlavička modulu:**
- klávesa je velké písmeno (SHIFT+písmeno), CTRL+písmeno (kromě BS a TAB) nebo 0;
- F-klávesa přímé akce (3, 4, 6–10) s popiskem na řádku menu, nepovinná;
- prohlížeč přípony (`MF_VIEW`) nemá klávesu ani menu, otevře ho V (F3);
- písmena jádra R, S mají přednost (U, I, H jsou od 2026-11-13 moduly `mounts`, `info`, `help`);
- `tools/mkumx.py --keys` v buildu hlídá, že žádnou klávesu nemají dva moduly a že žádný modul nemá klávesu
  jádra.

## Co přijde

- **Další volby** v `umgr.cfg` (modul nastavení manažeru).
