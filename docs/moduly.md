# Moduly

Rozšíření manažeru jsou soubory `/unicard/umgr/*.umx` na SD kartě. Jádro při startu přečte jen jejich hlavičky
(`mod_scan`, nejvýš 24 modulů), modul nahraje do slotu `C000h–FFFFh` až při použití. Najednou je v paměti jeden
modul.

**Co jde, do modulů** (autor 2026-11-25: „Co jde, tak se snaž dávat do modulů, ať si zbytečně nezaplácáváme jádro
a máme prostor na další funkce“). Jádro má jen obecné mechanismy:
- přípony;
- předání souboru mezi moduly (`CI_NEXT`);
- řádek menu a F-klávesy z hlaviček;
- spouštění programů.

Bez modulů umí jen základ, moduly přidávají funkce, položky menu i F-klávesy („dynamické moduly“). Natažení modulu
trvá při 42 T na bajt asi 40 ms u 3 KB a 0,19 s u 16 KB.

## Spuštění modulu

- **Klávesou:** SHIFT (nebo ALPHA) + písmeno z hlavičky (velké). Písmena jádra (R, S) mají přednost, modul dostane
  jen volná. Místo písmene smí být CTRL+písmeno 01h–1Ah kromě BS a TAB (04h CTRL+D `diag`, 06h CTRL+F `find`;
  jádro je modulům předává od 2026-11-25, dřív jen 04h). Menu pak u položky ukáže první písmeno názvu
  a nápověda modul mezi písmeny nevypíše.
- **Z menu** (od 2026-11-25 číslo menu v hlavičce určuje skupinu):
  - F1 Help: `MENU_HELP`;
  - F2 Apps: jen aplikace z `apps.cfg`;
  - F5 Tools: `MENU_FILE`, `MENU_DISK` a `MENU_SETUP` v tomto pořadí.

  V menu UP/DOWN, CR, písmeno položky, LEFT/RIGHT a F1, F2, F5 jiné menu, ESC. Vpravo u položky je její zkratka
  (`SHIFT+V`, `CTRL+D`).
- **F-klávesou:** modul s F-klávesou v hlavičce (34h: 3, 4 nebo 6–10) je přímá akce na ní, s popiskem (35h) na řádku
  menu. F6–F10 ukáže řádek při podrženém SHIFT. Klávesu má první modul, který ji chce. F1, F2 a F5 jsou menu jádra.
- **Souborem:** modul s příznakem `MF_FILE` otevírá soubory se svými příponami: CR na takovém souboru v prohlížeči
  zavolá jeho vstup pro soubor. Spustitelné soubory a obrazy disků obsluhuje jádro.
- **Prohlížením** (V, F3, View v kontextovém menu): modul `view` najde prohlížeč přípony (příznak `MF_VIEW`)
  a předá mu soubor (`CI_NEXT`). Bez prohlížeče soubor ukáže sám jako text nebo hex.
- **Kontextovým menu** (SHIFT+CR, INST), u souboru v tomto pořadí:
  1. Open;
  2. View, View as text, View as hex (modul F3) a Edit (modul F4);
  3. moduly s `MF_FILE`, jejichž přípona sedí, bez `MF_VIEW`;
  4. ostatní moduly skupiny File.

  Spouští se vstupem z menu (run).

Vstup modulu dostane `HL` = celá cesta vybrané položky (`pathbuf`; u `..` a prázdného adresáře aktuální adresář),
`A` = typ (`FT_*`), `B` = příznaky (bit 0 = adresář). Modul se vrací `RET`. Jádro pak překreslí prohlížeč;
s `MF_DIRAREA` napřed znovu načte adresář a vrátí kurzor.

**Předání souboru jinému modulu** (`CI_NEXT`, 2 bajty; od 2026-11-25):
- modul zapíše číslo modulu v `CI_MODTAB` + 1 a argument a vrátí se;
- jádro nahraje ten modul a zavolá jeho vstup pro soubor se stejnou cestou (`pathbuf`, modul ji smí změnit), typem
  a příznaky;
- mezi tím nenačítá adresář ani nekreslí prohlížeč, to až po posledním modulu.

Modul, který předá jiný soubor než položku prohlížeče (změní `pathbuf`), dá do argumentu `VA_TYPE` 40h + jeho typ
`FT_*` (od 2026-11-26: `newimg` předá nový obraz modulu `mounts`, ten typ vezme z argumentu; jinak by dostal typ
položky pod kurzorem).

Argument pro prohlížeče je `VA_BEST` 0, `VA_TEXT` 1, `VA_HEX` 2, `VA_OPEN` 80h (CR v prohlížeči). Jádro ho nastaví
před každým voláním. Pomůcky jsou v `src/inc/viewer.inc`:
- `vw_arg` přečte argument;
- `vw_hand` předá soubor modulu;
- `vw_text` předá soubor modulu `view` jako text;
- `vw_special` najde prohlížeč přípony cesty;
- `vw_find_key` najde modul podle klávesy.

## Hlavička (64 bajtů na `C000h`)

| Offset | Délka | Obsah |
|---|---|---|
| 00h | 3 | `'UMX'` |
| 03h | 1 | verze ABI (teď 1); modul s vyšší verzí jádro vynechá |
| 04h | 1 | příznaky: `MF_DIRAREA` 01h (používá `8000h–BFFFh`), `MF_FILE` 02h (otevírá soubory svých přípon), `MF_VIEW` 04h (prohlížeč svých přípon: otevře ho V, F3), `MF_START` 08h (startovní vstup na 3Ch, od 2026-11-25) |
| 05h | 1 | skupina menu: 0 File, 1 Apps (modul nepoužije), 2 Disk, 3 Setup (0, 2 a 3 jsou v F5 Tools), 4 Help (F1), FFh žádné |
| 06h | 1 | klávesa: velké písmeno (SHIFT+písmeno), CTRL+písmeno 01h–1Ah kromě 08h a 09h (CTRL+D, CTRL+F) nebo 0 |
| 07h | 1 | 0 |
| 08h | 2 | velikost souboru (`mod_end-MOD_BASE`), nejvýš 16 KB |
| 0Ah | 2 | vstup z menu a klávesy (0 = žádný) |
| 0Ch | 2 | vstup pro soubor (0 = žádný) |
| 0Eh | 2 | schopnosti karty, které potřebuje (`CAP_*`); bez nich ho jádro vynechá |
| 10h | 24 | název (v menu nejvýš 20 znaků), doplněný 00h |
| 28h | 12 | 4 přípony po 3 znacích velkými písmeny, nevyužité 00h; dvouznaková končí 00h (`'MD', 0`) |
| 34h | 1 | F-klávesa přímé akce: 3, 4, 6–10, jinak 0 |
| 35h | 7 | její popisek na řádku menu (nejvýš 6 znaků, 00h) |
| 3Ch | 2 | startovní vstup (`MF_START`, od 2026-11-25): jádro ho zavolá jednou při startu manažeru, po načtení seznamu modulů |
| 3Eh | 2 | rezerva (nuly) |

**Startovní vstup** (`MF_START`, `MH_START` 3Ch; vzor `fav`): jádro ho volá ze svého startovního kódu
(`init.asm`, `mod_starts`), který leží v pracovní oblasti. Vstup proto smí používat jen paměť modulu
`C000h–FFFFh` (ne pracovní oblast ani `DIR_AREA`), nekreslí a nevolá dialogy; soubory a příkazy karty ano. Stojí to
natažení modulu při každém startu (42 T na bajt).

## Paměť

| Adresy | Modul smí |
|---|---|
| `C000h–FFFFh` | celé (kód a data modulu) |
| `6000h–7FFFh` | pracovní oblast (8 KB), mezi voláními se nezachovává |
| `8000h–BFFFh` | jen s `MF_DIRAREA`: jádro pak adresář načte znovu. Při kreslení je tam VRAM: kreslicí API si text napřed zkopíruje, takže se smí předat i odtud |
| ostatní | nesahat (jádro, jeho proměnné, zásobník na `0600h–07FFh`) |

Modul nesmí mapovat VRAM ani měnit režim obrazovky jinak než přes API. Přerušení jsou vypnutá a tak mají zůstat.

**Modul bez vlastní obrazovky** (bez `MF_DIRAREA` a bez `API_BASE`) kreslí jen do oken. Pod nimi zůstává prohlížeč:
`API_WIN_CLOSE` nad ním překreslí jen řádky zavřeného okna a po návratu modulu se prohlížeč už nekreslí znovu.
Modul, který potřebuje celou obrazovku, si nastaví `API_BASE` (pak se po něm prohlížeč překreslí celý).
Modul, kterému jiný předal soubor (`CI_NEXT`) nebo ke kterému se jádro vrací (`mod_ret`), má pod okny prázdnou
obrazovku, dokud si `API_BASE` nenastaví sám: rutina modulu před ním odešla ze slotu s ním (jádro `mod_load`
od 2026-11-25). Totéž modul s `MF_DIRAREA` (prohlížeč nad oblastí adresáře překreslit nejde). Zavřené okno nad
prázdnou obrazovkou smaže od 2026-12-02 jen své místo, ne celé řádky: co modul nechal vedle (třeba zbytek
prohlížeče vedle okna `fav`), zůstane.

## API jádra

Tabulka skoků od `2020h` (`src/core/api.asm`). Do `build/gen/api.inc` ji generuje `tools/genapi.py`, symboly
`API_*`. Položky se jen přidávají na konec. `data/api_abi.txt` je seznam ABI 1 a build hlídá, že se pořadí nezměnilo.

| Skupina | Volání |
|---|---|
| klávesnice | `API_GETKEY` (A, CF = speciální klávesa `K_*`), `API_KEY` (jeden snímek, klávesa jen když je stisknutá: Z = žádná; bez hodin, karta může být zaneprázdněná příkazem na pozadí), `API_KEY_NOW` (od 2026-11-14: totéž bez čekání na snímek, při proudu dat), `API_KEY_LATCH` (uvnitř dlouhé práce: nově stisknutá klávesa se zapamatuje pro další `API_KEY`), `API_FRAME` |
| obrazovka | `API_CLS`, `API_GOTO` (D řádek, E sloupec), `API_PUTC`, `API_PUTS`, `API_PUTSN`, `API_SPACES`, `API_ATTR` (A = `A_*`: `A_NORM`, `A_BAR`, `A_HI`, `A_REV`, `A_RED`, `A_EDIT` editované pole, `A_XRED` červeně přes to, co tam je, jednobarevně OR: křížek přes piktogram), `API_SIZE` (D řádky, E sloupce), `API_SCROLL_AREA` (řádky D až E), `API_SCROLL` (A = 1 nahoru, FFh dolů), `API_CLOCK` (hodiny znovu), `API_INVERT` (B buněk od řádku D, sloupce E invertovat: pruh nebo kurzor bez kreslení textu), `API_PBAR` (od 2026-11-16: lišta průběhu B buněk (8–80) od kurzoru, A = procenta 0–100 uprostřed („ 42 % “), hotová část inverzně s přesností na pixel, zbytek tečky ░ B0h; okno s průběhem ji má přes celou šířku: `API_WIN_GOTO` se sloupcem 0, B = šířka okna − 4, prázdný řádek nad i pod ní; zachová IX) |
| okna a dialogy | `API_WIN_OPEN` (IX = popis okna 8 B), `API_WIN_CLOSE`, `API_WIN_GOTO`, `API_MSG`, `API_YESNO`, `API_DLG_OPEN`, `API_CHOOSE` (od 2026-11-26: po `API_DLG_OPEN` se spodním řádkem tlačítek `[x]...` první zvýrazní, šipky ho posouvají, CR vezme; A = písmeno nebo 1Bh), `API_INPUT`, `API_REPAINT`, `API_BASE` (rutina překreslení obrazovky modulu) |
| čísla a řetězce | `API_DEC16`, `API_DEC32`, `API_HEX2`, `API_STRCPY`, `API_STRLEN`, `API_DIV8` (od 2026-11-16: HL = HL / C, C 1–255, A = zbytek; zachová DE; procenta pro `API_PBAR`, vzor `mzrview`) |
| karta | `API_FOPEN` (HL cesta, A režim `FA_*`; soubor z `cloud:` jádro napřed stáhne s oknem a průběhem, ESC = CF 1), `API_FREAD` (bajt každých 42 T: `INIR` po 21 T rozvlní VGA karty, 2026-11-16; dlouhá čtení modulů jen přes
     něj, `INIR` jen do 128 B), `API_FWRITE`, `API_FCLOSE`, `API_FSIZE`, `API_MOUNT`, `API_UC_STATUS`, `API_UC_SENDSTR` |
| dlouhá práce | `API_BREAK` (od 2026-11-13): NZ = BREAK (ESC) je právě stisknutý, od 2026-11-25 i palba 2 joysticku. Čte matici hned, bez čekání na snímek, takže jde volat po každém bloku dat. Po zastavení počkat na puštění (vzor `mzrview`), jinak klávesu vezme další `API_GETKEY` |
| jádro | `API_INFO`: HL = blok informací (`CI_*` v `src/inc/umx.inc`: ABI, verze, ukazatele na REVD, schopnosti, barvu, aktuální adresář, `pathbuf`, pracovní oblast, oblast adresáře, čas; od 2026-11-13 kurzor prohlížeče `CI_BRCUR`, `fold_tab` `CI_FOLD`, čítač snímků `CI_FRAMES`, příznak `CI_MODCR`; od 2026-11-14 `CI_MEMEXT`: bajt 0 bez MemExt, 1 PEHU, 2 Lüftner; od 2026-11-15 `CI_APP`: aplikace F2 Apps + 1 pro modul `mounts`, ten ji vynuluje; od 2026-11-25 `CI_NEXT`: předání souboru jinému modulu a argument prohlížeče) |
| spuštění | `API_RUN` (od 2026-11-15): HL = cesta programu (MZF …), A = 0 znaky stroje, 2 japonský font; bez dotazu, v adresáři programu. Vrátí se jen po chybě (ukázané). `API_RUN_AT` (od 2026-11-25): totéž od nahrávky na posunu (DE ukazatel na 32bitový posun) |
| písmo | `API_FONT` (od 2026-11-25): HL = tabulka 8 stránek (pro každý řádek pixelů horní bajt 256 B toho řádku, uspořádání jako font jádra `UMX_FONT` 0800h: řádek k znaku c na stránka + c), 0 = font jádra. Platí pro další texty, po návratu modulu jádro vrátí svůj. Tučné, kurzívu a podtržení staví `src/inc/fontvar.inc` (viz níže). `API_CGROM` (od 2026-11-25): DE = 4 KB, kopie CG-ROM stroje (2 sady po 256 glyfech podle display kódu, 8 B na glyf, bit 0 levý pixel; cíl ne v 1000h–1FFFh ani 8000h–BFFFh), z ní si modul postaví písmo Sharp (vzor `view`) |
| karta (popis) | `API_CARD_TEXT` (od 2026-11-13): DE = buffer, popis karty jako v záhlaví („Unicard fw 0.31 (UC API rev 2)“, „No Unicard found“), DE na jeho 00h. Blok informací má od téhož dne i `CI_UCINFO` (INFO 95h, 16 B), `CI_MODCNT` a `CI_MODTAB` (tabulka modulů: záznamy po `MR_SIZE` bajtech, `MR_KEY`, `MR_TITLE`…) |
| adresáře | `API_DIR_LOAD` (od 2026-11-13, jen s `MF_DIRAREA`): HL = cesta; načte a seřadí adresář jako prohlížeč (`..`, `cloud:`, čekání na cloud) do `DIR_AREA`. Out: CF = 1 chyba nebo ESC, HL = počet záznamů, DE = jejich index (ukazatele). Cesta se stane `cur_path` jádra |

**Klávesy v modulech** (zásady v ovladani-navrh.md část 3): ESC zpět, CR výchozí akce
a nikdy nezavírá, příkazy SHIFT+písmeno nebo ALPHA+písmeno (`API_GETKEY` je vrací jako zvláštní kód `K_ALT`
+ 0–25, CF = 1), SHIFT+S uložit (formulář `src/inc/form.inc`).
- **Modul, ve kterém se píše text mimo `API_INPUT`** (vzor editor), zapíše do `CI_KBDTEXT` 1. SHIFT pak dělá velká
  písmena a příkaz je jen ALPHA+písmeno (editor ukládá na ALPHA+S a CTRL+S). Jádro hodnotu po modulu vynuluje.
  `API_INPUT` si ji nastaví sám.
- **Odpověď písmenem** (Y/N, jednotka): SHIFT+písmeno přijde jako `K_ALT` + n. Vzor převodu na písmeno je `letter`
  v `fileman`, jádro má `ui_letter`.

**Hodiny:** jádro je kreslí na řádek 0 do sloupců 72–79, jen když se změní sekunda. Modul, který kreslí řádek 0
celý, potom zavolá `API_CLOCK` a vlastní text na řádku 0 nechá končit před sloupcem 71 (vzor: viewer, editor).

**Rychlé kreslení** (od 2026-11-12; jeden znak stojí asi 0,1 ms, řádek po 80 znacích 9 ms):
- **Pruh výběru** se posouvá `API_INVERT`: inverze `A_NORM` je přesně `A_BAR`, takže stačí invertovat starou
  a novou položku (vzor: `src/inc/form.inc`, menu jádra). Kurzor editoru je jedna invertovaná buňka.
- **Záhlaví** (řádek 0 v `A_REV`) přes `src/inc/head.inc`: `hd_draw` nakreslí jen část, která se změnila,
  `hd_reset` po `API_CLS`. Hodiny kreslí znovu, jen když změna sáhla do sloupců 72–79.
- **Řádky textu** přes `src/inc/rows.inc`: `rw_put` kreslí jen do délky delšího ze starého a nového textu,
  `rw_mark` započítá invertovanou buňku, `rw_scroll` posune délky s HW scrollem, `rw_reset` po `API_CLS`.
- Nic se nepočítá znovu při každé klávese, co jde spočítat jednou (viewer: konec souboru jednou na soubor
  a režim).

**HW scroll:**
- `API_SCROLL_AREA` udělá z řádků D až E oblast hardwarového scrollu MZ-800.
- `API_SCROLL` ji posune o řádek. Čeká přitom na zatemnění, tedy nejvýš jeden snímek.
- Kreslení dál píše na řádek, který je na obrazovce, protože GDG převádí adresy i pro procesor.
- Vsunutý řádek ukazuje stará data, dokud ho modul nenakreslí.
- `API_CLS` scroll vypne. Rutina z `API_BASE` proto po `API_CLS` nastaví oblast znovu (vzor: viewer).

Konvence registrů jsou u každé položky v `api.asm`. Platí jedna otevřená položka na kartě: modul svůj soubor zavře
dřív, než vrátí řízení nebo zavolá něco, co pracuje s kartou.

## Okna

Okno popisuje 8 bajtů v paměti modulu: řádek, sloupec, výška, šířka (s rámečkem), ukazatel na titulek (0 =
žádný), ukazatel na rutinu, která kreslí obsah (volá se s `IX` = popis). Okna si obrazovku pod sebou neukládají.
Zavření okna překreslí základní obrazovku (`API_BASE`) a okna, která zůstala otevřená.

- **Modul bez `MF_DIRAREA`:** základní obrazovka je dál prohlížeč, dialogy jsou nad ním.
- **Modul s `MF_DIRAREA`:** napřed prázdná obrazovka; modul s celou vlastní obrazovkou nastaví `API_BASE`.

## Nový modul

1. `src/mod/<jméno>/<jméno>.asm` (jméno souboru nejvýš 8 znaků), na začátku `include "umx.inc"` a hlavička podle
   vzoru v `umx.inc`.
2. `build.cmd` přeloží všechny složky `src/mod/*` do `build/mod/<jméno>.umx`. `tools/mkumx.py` zkontroluje:
   - hlavičku a velikost;
   - délku názvu (nejvýš 20 znaků);
   - klávesu: velké písmeno, řídicí kód kromě DEL a CR, nebo 0;
   - s `--keys build\mod`, že klávesu nemají dva moduly a že žádný modul nemá klávesu jádra (R, S).
3. `tools/mksd.py` je zkopíruje do `build/sd/unicard/umgr/`.

**Návrat do jiného adresáře** (modul s `MF_DIRAREA`, vzor `fileman`): modul smí přepsat `cur_path` (`CI_CURPATH`)
a kurzor (`CI_BRCUR`), jádro po něm ten adresář načte. Pak podle `CI_MODCR`:
- **1:** jádro na položce pod kurzorem udělá CR (spustí, připojí, otevře);
- **klávesa modulu** (velké písmeno): jádro spustí ten modul na položce a po něm znovu původní modul. Svůj stav si
  modul uloží sám (`fileman`: `fm.cfg`).

**Překreslení po zavření okna:** rutina z `API_BASE` dostane v D..E řádky, které má nakreslit:
- po zavření okna jeho řádky;
- při celém překreslení 0..24.

Starší moduly řádky nečtou a kreslí všechno, to dál platí. Vzor kreslení jen po řádcích: `fileman`.

Vzor v malém: `src/mod/info/` (Information, klávesa I, menu Help), celou obrazovku přes `API_BASE` má
`src/mod/diag/` (diagnostika: font, atributy, kódy kláves, dialogy; CTRL+D; od 2026-12-01 vypnutá v `/unicard/umgr/disabled/`), prohlížeč s pruhem
`src/mod/prog/`.

**Prohlížeče obrazů** (`dskview`, `mzqview`, `mzrview`: `MF_VIEW`, bez klávesy a menu, otevře je V, F3) sdílejí
`src/inc/imgview.inc` (a `viewer.inc`):
- `iv_open`, `iv_read`, `iv_goto` (dopředu: s rev 2 SEEK, jinak čtením do `IV_SCRATCH`);
- řádky: `iv_lines_init`, `ln_new` (DE = nový řádek), `ln_end`, `ln_text`, `ln_col` (mezery do sloupce),
  `ln_num3`, `ln_hex4`, `ln_sharp` (Sharp ASCII), `ln_type` (OBJ, BTX …);
- `pg_show` (HL = titulek): řádky na celé obrazovce, šipky, SHIFT+šipky stránka, začátek, konec; TAB soubor jako
  text (`vw_text`); ESC zpět (CR nezavírá, docs/ovladani-navrh.md část 3). **Výběrový pruh** (od 2026-11-25, modul
  `prog`): modul před voláním nastaví `pg_cr` (rutina pro CR, dostane HL = řádek pruhu), `pg_sfirst` a `pg_slast`
  (řádky, po kterých pruh smí) a případně `pg_keys` (vlastní klávesy na spodním řádku). Šipky a stránky pak posouvají
  pruh (`API_INVERT`, obrazovka se posune, jen když pruh vyjede), CR zavolá `pg_cr` a vrátí se do pageru. Pracovní oblast 6000h–7FFFh: řádky 6000h–76FFh (nejvýš 320), index 7700h, `IV_SCRATCH` 7F00h.
- `dskview` má `MF_DIRAREA`: data stopy v 8000h–BFFFh.

**Styly písma** (`src/inc/fontvar.inc`, od 2026-11-25, autor: „kurzívu 2px a udělej i podtržené odkazy“; `mdview`,
`term`):
- `fv_build` udělá z fontu jádra 21 stránek (5,25 KB) od `FV_HI` × 256 (nastaví modul; jen tam, odkud jádro
  kreslí: `2000h–7FFFh` nebo `C000h–FFFFh`), asi 60 ms:
  - **tučné:** každý řádek OR on sám o pixel vlevo (písmena MZ mají levý sloupec volný);
  - **kurzíva 2 px:** řádky 0–2 o pixel vpravo (jejich pravý sloupec se ztratí), 5–7 o pixel vlevo, 3–4 beze změny
    (stránky jádra);
  - **tučná kurzíva:** tučné z kurzívy;
  - **podtržení:** jedna stránka FFh jako řádek 7.
- Rámečky, bloky a stínování (`tt_graph` z `tools/gentermtab.py`) zůstávají ve všech stylech, jak jsou: ANSI grafika
  je kreslí tučně a z tučného ▒ by byl plný blok.
- Styl jsou bity 4–6 atributu (`ST_BOLD` 10h, `ST_ITAL` 20h, `ST_UL` 40h; barva `A_*` v bitech 0–3): `fv_font`
  nastaví písmo stylu, `API_FONT` s HL = 0 vrátí font jádra (před dialogy jádra).
- Testy čtou styly přes `screen(emu, sym, styles=True)` (`tools/emu/vramtext.py`: číslice na buňku, bit 0 tučné,
  1 kurzíva, 2 podtržení).

**Markdown** (`mdview`, od 2026-11-25; přípona MD, `MF_VIEW`, `MF_DIRAREA`, menu Help „Manual“, klávesa M):
- **Načtení:**
  - soubor do 18,5 KB (`TEXT_MAX`) do 7500h–BEFFh (6000h–74FFh jsou styly písma), větší dostane `view` jako text;
  - UTF-8 převede na CP852 fontu (tabulky `tools/gentermtab.py`, `build/gen/termtab.inc`), soubor, který není
    UTF-8, nechá, CR a BOM vypustí.
- **Rozvržení:** jeden průchod udělá řádky obrazovky (5 B: začátek, druh, odsazení, stav tučné/kód/odkaz) od
  `mod_end` po historii (asi 1 600 řádků).
- **Vykreslení:** stejný chodec `wk_line` jako při rozvržení, zlomy proto vyjdou stejně. Posun o řádek HW scrollem.
- **Markdown:**
  - nadpisy `#`–`######` (H1 a H2 podtržené `═`, `─`);
  - odstavce zalomené po slovech;
  - seznamy `- * +` a `1.` (vnořené podle mezer, odrážka `■`);
  - citace `>` (`│`);
  - kód ` ``` `;
  - čára `---`;
  - tabulky `|` se šířkami sloupců, nahoře a dole uzavřené `┌─┬─┐`, `└─┴─┘` (autor 2026-11-25);
  - v řádku `**tučné**`, `*kurzíva*` a `_kurzíva_` (`_` jen na kraji slova: `snake_case` zůstane, osamělá `*`
    také), `***obojí***`, `` `kód` ``, `[odkaz](cíl)` a `\`.
- **Písmo:** nadpisy a tučné tučně, kurzíva kurzívou, odkazy podtržené (i v mono).
- **Barvy:** nadpisy, tučné a odkazy žlutě, kód černě na žluté.
- **Odkazy:** TAB a SHIFT+TAB (`K_STAB`) vybírají na celé stránce (obrazovka se k odkazu posune), CR otevře:
  - `.md` tady, se zásobníkem stránek pro ESC (8 stránek, 0FB00h);
  - `#kotva`: nadpis podle slugu GitHubu bez velikosti písmen a diakritiky (`fold_tab` jádra);
  - jiný soubor předá `view`;
  - adresa s `:` ohlásí, že je mimo kartu.
- **Vstup z menu** (run) otevře manuál `/unicard/umgr/help/<jazyk>/INDEX.MD`, jazyk z `/unicard/umgr/help.cfg`
  (`EN`, `CS`; L ho přepne a uloží).

**Prohlížeč programů** (`prog`, od 2026-11-25 místo `mzfinfo`; přípony MZF, MZT, M12; V, F3, CR na MZT):
- projde nahrávky souboru (hlavička 128 B a tělo, SEEK s rev 2, jinak čtení);
- ukáže je s pruhem: typ, jméno, velikost, adresu nahrání a spuštění, posun v souboru;
- nespustí záznam rychlosti UniCMT (typ 00h, jméno `CMTSPEED`) ani prázdné tělo, useknuté tělo označí;
- CR spustí vybranou nahrávku přes `API_RUN_AT` (HL cesta, DE ukazatel na 32bitový posun, A 0 nebo 2 jako
  `API_RUN`), dotaz Run? má jako jádro volbu J (japonské znaky);
- s argumentem `VA_OPEN` (CR v prohlížeči) a jedinou nahrávkou se rovnou zeptá na spuštění se jménem souboru;
- jádro: CR na MZT dá napřed modulu přípony, bez něj spustí první nahrávku jako dřív (`be_file`), `run_file`
  přeskočí na `run_off` (`rf_skip`).
