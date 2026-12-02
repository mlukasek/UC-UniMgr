# Spouštění programů

**CR** na souboru MZF, M12 nebo MZT se zeptá `Run NAME?`:

- **Y** nebo **CR**: spustí ho se znaky stroje
- **J**: s japonskými znaky (když je na kartě `/unicard/umgr/fonts/japan.cgf`)
- **N** nebo **ESC**: zpět

Program startuje v režimu MZ-700, jako by se nahrál z pásky: manažer ho nahraje na jeho adresu a spustí. Smí mít až 59 KB, i pod VRAM a ROM.

## Pásky (MZT)

Soubor MZT je páska: programy jeden za druhým. Když jich je víc, **CR** ukáže jejich seznam:

- typ, jméno, velikost, adresa nahrání a spuštění, posun v souboru;
- **UP**, **DOWN**: pruh; **CR** spustí vybranou nahrávku;
- **V**: informace o nahrávce v okně (jméno, typ, velikost, adresy, hlavička šestnáctkově), **CR** v něm nahrávku spustí, **ESC** vrátí do seznamu;
- páskový zavaděč, který čte z pásky, z karty fungovat nemůže: vyberte program za ním;
- záznam rychlosti UniCMT (CMTSPEED) není program.

**F3** na MZF ukáže informace o programu (hlavičku, **CR** ho spustí), na MZT seznam nahrávek.

[Obsah](INDEX.MD)
