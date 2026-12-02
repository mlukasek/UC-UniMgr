# Správce souborů (modul `fileman`)

Dvouokenní správce souborů ve stylu Norton Commanderu. Od 2026-11-13 nahrazuje modul `fileops`.
- **Spuštění:** SHIFT+F v prohlížeči, menu File nebo kontextové menu položky.
- **Zdroj:** `src/mod/fileman/fileman.asm`.
- **Test:** `tests/emu/run_fileman.py`, kopie z cloudu v `run_cloud.py`.

## Obrazovka

| Řádek | Obsah |
|---|---|
| 0 | záhlaví `File manager`, hodiny |
| 1 | horní okraj panelů s cestou; aktivní panel ji má inverzně |
| 2–21 | 20 položek: značka `*`, jméno (26 znaků, delší končí `~`), velikost v bajtech nebo `<DIR>`, `<UP>`, `<VOL>` |
| 22 | dolní okraj: `D dirs, F files` nebo `N marked, B bytes`, `, more` když se adresář nevešel |
| 23 | celé jméno položky pod kurzorem, při hledání `Find: …` |
| 24 | klávesy |

Panel, který byl naposledy aktivní, začíná v adresáři prohlížeče na jeho kurzoru. Druhý panel ukáže adresář
z minula i s kurzorem (`/unicard/umgr/fm.cfg`), napoprvé je vlevo prohlížeč a vpravo kořen.

## Klávesy

| Klávesy | Co dělají |
|---|---|
| TAB | druhý panel |
| F3, SHIFT+V | viewer na souboru, po ESC zpět ve správci jako předtím |
| F4, SHIFT+E | editor na souboru, po ESC zpět ve správci |
| šipky, SHIFT+šipky, LEFT/RIGHT | pohyb, stránka, začátek a konec (zásada 3 v [ovladani.md](ovladani.md)) |
| CR | adresář otevře (`..` nadřazený, `cloud:` jeho kořen). Na souboru: zpět do prohlížeče, který na něm udělá CR (spustí, připojí, otevře) |
| BREAK, ESC | nadřazený adresář, kurzor na adresáři, ze kterého se odešlo; v kořeni zpět do prohlížeče; při hledání jen hledání ukončí (od 2026-11-15 jako v prohlížeči, autor; DEL nic) |
| F10 | zpět do prohlížeče v adresáři aktivního panelu, na jeho kurzoru |
| INST | označí nebo odznačí položku, kurzor dolů |
| `+`, `-` | označí, odznačí soubory podle masky (`*` libovolné znaky, `?` jeden; velikost písmen a diakritika nerozhodují) |
| `*` | obrátí značky souborů |
| písmena, číslice | hledání jména jako v prohlížeči |
| F5, SHIFT+C | kopie do druhého panelu |
| F6, SHIFT+M | přesun do druhého panelu nebo přejmenování |
| F7, SHIFT+N | nový adresář |
| F8, SHIFT+D | smazání |
| SHIFT+R | oba panely znovu |
| F1, `?` | nápověda |

F6–F10 jsou na MZ-800 SHIFT+F1 až SHIFT+F5. Místo SHIFT+písmeno jde i ALPHA+písmeno.

## Operace

Operace pracují s označenými položkami, a když žádná označená není, s položkou pod kurzorem (ne s `..` a ne se
svazkem).
- **Kopie (F5):**
  - Jedna položka: cíl jde upravit, předvyplní se druhý panel + jméno. Víc položek: dotaz
    `Copy N entries to` + cesta.
  - Adresář se kopíruje s celým obsahem (MKDIR, pak rekurzivně).
  - Existující cíl: dotaz Y, N, A (všechny), ESC (zruší vše).
  - Kopíruje karta na pozadí (COPY 9Ah, UC API rev 2), okno ukazuje jméno a lištu průběhu s procenty uprostřed
    (`API_PBAR`), ESC pošle STORNO. Karta
    bez rev 2 dostane zprávu.
  - Ze `cloud:` jde kopírovat na SD kartu. To je náhrada za plánovanou položku „Copy to the SD card“.
  - Dotaz na přepsání: STAT cíle (na `ftp:` běží na pozadí, `uc_wait`); s „All“ se STAT už neposílá. Po kopii ze
    `cloud:` nebo `ftp:` i na `ftp:` se porovná velikost s výpisem zdroje, jiná kopie se smaže se zprávou.
- **Přesun (F6):** RENAME 34h, adresáře celé jedním příkazem. Jedna položka: cíl jde upravit, takže přejmenování
  je přesun s jiným jménem. Do sebe sama adresář nejde.
  - **Mezi SD kartou a `ftp:`** (autor 2026-11-25: „F6 přesun bych naimplementoval“): RENAME tam nejde, proto
    kopie (okno s průběhem, adresář se vším uvnitř) a pak smazání zdroje. Zdroj se smaže, jen když se zkopírovalo
    všechno a velikost sedí (`size_check`: po stažení STAT na SD, po nahrání STAT na `ftp:`, tedy čerstvý výpis
    adresáře na serveru). Zdroj zůstane se zprávou, když uživatel u dotazu na přepsání odpoví N („not all
    copied, it stays here“) nebo když server velikost neřekne (výpis se nevejde, síť). Kopie s jinou velikostí se
    smaže („a broken upload … Deleted there“) a přesun skončí jako chyba. `cloud:` je jen ke čtení: tam dál
    RENAME a chyba karty. Mezi dvěma servery také (karta mezi servery nekopíruje).
- **Nový adresář (F7):** jméno, MKDIR v aktivním panelu, kurzor na něm. Jméno nejvýš 31 znaků (`NAMEMAX`,
  dlouhá jména FatFs karty, [api.md](api.md) „Jména“; od 2026-11-21, dřív 63 a delší karta odmítla).
- **Smazání (F8):** dotaz, adresáře s celým obsahem. Napřed se smažou podadresáře, pak soubory, nakonec
  adresář sám.
- Po každé operaci se oba panely načtou znovu (značky zmizí).

## Jak to funguje

- **Adresáře čte jádro.** `API_DIR_LOAD` (cesta v HL) načte a seřadí adresář jako prohlížeč, do `DIR_AREA`.
  Výsledek obsahuje `..`, `cloud:` a čekání na kartu u cloudu. Modul si záznamy zkopíruje do panelu:
  - levý panel do pracovní oblasti `6000h–7FFFh`;
  - pravý panel za kód modulu až po `F900h`, asi 8 KB;
  - záznam je stejný jako v jádře, bit 3 příznaků je značka;
  - nevejde-li se adresář, panel ukáže začátek a `, more`.
- **Rekurze** (kopie a smazání adresáře) volá `API_DIR_LOAD` pro každý podadresář. Panely to nezmění, jsou to
  kopie. Po návratu z podadresáře se nadřazený adresář načte znovu. Cesty se prodlužují na místě, `srcp` a `dstp`
  mají 250 znaků.
- **Návrat do prohlížeče:**
  - modul zapíše jádru `cur_path` (`CI_CURPATH`) a kurzor `br_cur` (`CI_BRCUR`); seřazení je stejné, takže index
    sedí;
  - u CR na souboru navíc nastaví `CI_MODCR`;
  - jádro po modulu s `MF_DIRAREA` adresář načte a s `CI_MODCR` udělá CR na položce.
- **Hledání** používá `fold_tab` jádra (`CI_FOLD`) a čítač snímků (`CI_FRAMES`).
- **`fm.cfg`:** zapisuje se při odchodu (i při F3, F4). Obsah:
  - řádek 1: cesta neaktivního panelu;
  - řádek 2: strana aktivního panelu (`L`, `R`), kurzor a první zobrazená položka neaktivního panelu, po 4 hex
    číslicích (`R00120000`).
- **F3, F4:**
  - modul zapíše do `CI_MODCR` klávesu viewer `V` nebo editoru `E` a skončí jako při ESC;
  - jádro načte adresář, spustí modul s tou klávesou na položce pod kurzorem a potom znovu správce;
  - správce si podle `fm.cfg` obnoví obě strany.
- **Překreslení po zavření okna:**
  - jádro předá rutině `API_BASE` řádky zavřeného okna v D..E;
  - správce nakreslí jen ty řádky, každý celý (oba panely), dialog tak zmizí asi za pětinu času;
  - celá obrazovka (`fm_paint`) se kreslí jen po operaci a na začátku, napřed `API_CLS`.

## Později

- Třídění v panelech (dnes se řídí volbou prohlížeče), velikost označených, datum.
