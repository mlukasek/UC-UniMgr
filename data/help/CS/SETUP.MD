# Nastavení

**F5 Tools** obsahuje nastavení:

- **Card settings** (**SHIFT+C**, **F8**): výstup VGA, barvy okraje, výměna strany Quick disku, rychlost RS-232, myš PS/2, start z diskety A, USB shell. Platí po vypnutí a zapnutí karty.
- **Date and time** (**SHIFT+T**): hodiny karty.
- **Network and FTP** (**SHIFT+N**): adresa, maska, brána, DNS, uživatel FTP.
- **FTP servers** (**SHIFT+P**, firmware 0.38): servery svazku `ftp:` (níže).
- **Sort** (**SHIFT+S**): A-Z, Z-A, AZaz, zaZA.

Ve formuláři: **UP**, **DOWN** pole, **CR** ho upraví (zaškrtávací políčko i **SPACE**), **SHIFT+S** uloží, **ESC** odejde bez uložení.

**F1 Help**, **Information** (**SHIFT+I**): karta, její firmware, paměť a síť.

## Servery FTP

Svazek `ftp:` v kořeni ukazuje soubory serverů FTP (firmware 0.38). **FTP servers** (**SHIFT+P**) je vypíše: **CR** upraví server pod pruhem, **INST** přidá nový, **F8** ho smaže (napřed se zeptá), **ESC** vrátí zpět. Ve formuláři je jméno (`ftp:/jméno`), počítač (jméno nebo adresa IP), port (21), uživatel (prázdný: anonymous) a heslo. Každá změna se hned uloží.

Servery jsou v `/unicard/ftp.cfg`, každý jako sekce:

```
[doma]
HOST=192.168.1.10
PORT=21
USER=martin
PASS=heslo
```

`ftp:/doma/` je pak server `doma`. Soubory se tam a zpět kopírují ve správci souborů.

[Obsah](INDEX.MD)
