# Font

Manažer kreslí 80×25 znaků 8×8 v režimu 640×200. Font má 256 znaků v kódové stránce **CP852**: v ní jsou jména
souborů na SD kartě Unikarty (FatFs mk3b). Font se skládá **za běhu z CG-ROM stroje** (`src/core/font.asm`,
`font_build`, ve startovní části jádra `init.asm`; glyfy napřed na `7000h`) do RAM na `0800h`. Autor chtěl vyjít z fontu MZ a háčky a čárky dokreslit jako Lamačova CP/M
(rozhodnutí 2026-11-11).

Bajt glyfu = jeden řádek pixelů, **bit 0 = levý pixel** (stejně v CG-ROM i ve VRAM režimu 640×200).

## Z čeho se font skládá

| Kódy | Zdroj |
|---|---|
| 20h–7Eh | CG-ROM přes převod ASCII → display code (`asc2dc` v `run.asm`, rezidentní: používá ho i spouštění, tabulka z Lamačovy CP/M, stejná jako `asc2cg` ve V2.11b) |
| čárové znaky, bloky, ä ö ü Ä Ö Ü, °, SHY | přímo glyf CG-ROM (`DC` v `tools/genfont.py`): ─ 78h, │ 79h, ┌ 5Ch, ┐ 5Dh, └ 1Ch, ┘ 1Dh, ├ 1Eh, ┤ 5Eh, ┬ 5Fh, ┴ 1Fh, ┼ BDh, ═ A1h, ║ A2h, █ 43h, ▄ 3Ah, ▒ D0h, ä 9Bh, ö ACh, ü ABh, Ä AEh, Ö AFh, Ü ADh, ° DBh |
| dvojité rohy ╔ ╗ ╚ ╝ ╠ ╣ ╦ ╩ ╬, ▀ ░ ▓ ■, × ÷ ¬ « » ¤ ß § | vlastní kresba `data/glyphs.txt` (dvojité čáry v geometrii CG-ROM A1h/A2h: řádky 1 a 5, sloupce 1 a 5) |
| písmena s diakritikou | základní písmeno z CG-ROM + dva řádky z `data/accents.txt` |
| 00h–1Fh, 7Fh | prázdné |

## Diakritika podle Lamačovy CP/M

Rozbor `..\Martin-MZ-FDC\Diskety\CPMv14 System.dsk` („60K Personal CP/M for Sharp MZ-800 Version 1.4“,
© 1988/89 Jiří Lamač, L.E.C.), 2026-11-11. Verze 4.1 má stejné tabulky. Podrobná zpráva s adresami a disassemblerem
vznikla ve `work/lamac/` (lokálně, mimo git).

- **Kódování Lamače:** KOI-8 čs2, malá písmena C0h–DFh, velká E0h–FFh (bit 5 = velikost).
- **Skládání (režim fontu z CG-ROM, ESC `(`):**
  - řádky 0–1 glyfu = ručně kreslená dvojice z tabulky (128 B na `F148h`, 2 B na kód);
  - řádky 2–7 = řádky 2–7 základního písmene z CG-ROM (tabulka 32 základních písmen na `EDA7h`:
    `" AECDER UIULLONOOARSTU EAYZ     "`, malá pro kódy pod E0h);
  - nic se neORuje, horní dva řádky se nahradí.
- **Malá písmena bez horního tahu** (a c e n o r s u y z) začínají v CG-ROM na řádku 2, dvojice je jen akcent.
  U písmen s horním tahem nese dvojice i kus písmene: ď (háček vedle bříška), ť a ľ (malý háček vpravo od
  dříku), ĺ (čárka vpravo), í (bez tečky).
- **Velká písmena:** řádek 0 = horní řádek akcentu, řádek 1 = ručně kreslený řádek, který nahradí původní řádky
  0–1 (vrchní tah E, R, T…, zploštělý vršek A, C, O…, u otevřených písmen N, U, Y, L spodní pixel akcentu mezi
  tahy). Písmeno je o pixel nižší a akcent na něm sedí bez mezery.
- **Tvary:** čárka `20 10`, háček `28 10`, přehláska `24 00`, kroužek `18 18`, vokáň `3C 00` (rovná čárka).

## Převod do CP852

`data/accents.txt`, řádek: znak, základní písmeno, režim, řádek 0, řádek 1.

- **R:** řádky 0 a 1 nahradí řádky základního písmene (Lamač). Všechna česká a slovenská písmena a ë Ë jsou
  převzatá z Lamačovy tabulky.
- **U:** obecně pro ostatní velká písmena CP852 (Ć Ś Ź Ż Ń Ő Ű Â Î Ă): řádek 0 = akcent, řádek 1 = spodní řádek
  akcentu OR původní řádek 0 písmene.
- **B:** značka pod písmenem do řádku 7 (ç ş ţ ą ę a velká): velká písmena a malá bez dolního tahu mají řádek 7
  prázdný.
- **P:** zatím jen písmeno bez znaménka (ł Ł đ Đ).
- Malá písmena ostatních jazyků (ć ś ź ż ń ő ű â î ă) mají režim R se samotným akcentem.
- Samostatné akcenty (ˇ ´ ¨ ˝ ˘ ˙ ¸ ˛) jsou akcent na prázdné buňce.

Přednost: glyf CG-ROM, pak vlastní kresba, pak skládání. Proto jsou ä ö ü Ä Ö Ü originální glyfy Sharpu, ne
Lamačovo skládání.

## Styly: tučné, kurzíva, podtržení (2026-11-25)

Autor: „kurzívu 2px a udělej i podtržené odkazy“. Jádro kreslí z tabulky 8 stránek (`scr_fontp`, `API_FONT`), ne
z pevné adresy: každý řádek pixelů má svou stránku 256 B. Styly si staví moduly ze stránek jádra
(`src/inc/fontvar.inc`, `mdview` a `term`), podrobně v [moduly.md](moduly.md). Podtržené písmo je proto jen
jedna stránka FFh navíc a kurzíva sdílí s fontem jádra řádky 3 a 4.

## Písmo Sharp v prohlížeči (2026-11-25)

Autor: „Písmo SHARP ASCII a Japonské je dobrý nápad, prosím přidej do prohlížeče.“ Modul `view` (SHIFT+A) si staví
8 stránek písma za svým kódem (`SF_HI`):
- **zdroj:** CG-ROM stroje (`API_CGROM`, 4 KB), nebo japonský font karty `/unicard/umgr/fonts/japan.cgf` (stejné
  uspořádání);
- **znak:** kód Sharp ASCII c má glyf svého display kódu podle tabulky `!ADCN` monitoru MZ-800 (ROM 0A92h; tabulka
  `adcn` v `view.asm` ověřená proti ROM v emulátoru 2.0.7, stejná jako `sharpmz_adcn_eu` v mz800emu). Japonské
  písmo bere stejné display kódy, jen 6Ch a 6Dh jako E9h a EAh (podle mz800emu, rozdíl CG-ROM MZ-1500). Display
  kód F0h („žádný znak“, řídicí kódy) je prázdný;
- **řádky** končí v Sharp ASCII znakem CR (LF se přeskočí), jak je píše MZ;
- **hex výpis** se kreslí stejným písmem (číslice, A–F a dvojtečka jsou v Sharp ASCII stejné);
- záhlaví, řádek kláves, hodiny a ikony zůstávají písmem jádra (`API_FONT` se nastaví jen na řádky souboru).

Dřívější režim Sharp ASCII převáděl kódy 90h–C0h na podobná písmena CP852 (`sharp_tab`); ten převod skončil.

## Velikost

Tabulky `build/gen/fonttab.inc` (`tools/genfont.py`): 24 dvojic CG-ROM, 22 vlastních glyfů po 9 B,
82 písmen po 5 B. Celkem asi 650 B kódu a dat v jádře, font v RAM 2 KB.
