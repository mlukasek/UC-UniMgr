# API karty Unicard (repository, porty 50h/51h)

Stav 2026-11-11.
- **Podrobný rozbor fw 0.26** s odkazy do zdrojáků je v `E:\SAPI_GIT\SAPI_DPI-firmware\docs\unicard.md`. Odkazy
  `C:` tam vedou do `src/emu_MZFREPO.c`.
- **Tady je:**
  - co z rozhraní používá manažer;
  - chyby fw 0.26, na které narazí, a jak je obchází;
  - specifikace rozšíření **UC API rev 2** (M6), které schválil autor (m6-navrh.md).
- **Zdroje:**
  - firmware mk3b v `..\unicard-mk3b`: `main` = fw 0.26 + oprava SEEK + NET, tag `V0.26` = čistá 0.26;
  - MZPico v `..\MZPico-firmware`: `src/mz_devices/unicard.cpp`;
  - emulace v `..\mz800emu-fork\src\emulator\hw-generic\unicard\` (větev `uc-api-rev2`).

## 1. Rozhraní

- **Porty:**
  - 50h: zápis = příkaz, čtení = stav (4 bajty);
  - 51h: data, tedy parametry, výstup příkazu, adresář nebo soubor.

  Každý přístup drží Z80 ve WAIT, dokud karta operaci nedokončí. Čekat na kartu v programu není třeba. Výjimka jsou
  operace na pozadí (stavový bit 6, NET).
- **Stav, bajt 0:**
  - bit 0: čeká na parametry;
  - bit 1: výstup připraven;
  - bit 2: otevřený adresář (proud záznamů);
  - bit 3: soubor pro čtení;
  - bit 4: soubor pro zápis;
  - bit 5: EOF;
  - bit 6: IN_PROGRESS (rozšíření);
  - bit 7: ERROR.
- **Stav, další bajty:**
  - bajt 1: poslední příkaz, F0h/F1h po čtení/zápisu souboru;
  - bajt 2: při chybě kód (fw 0.26 vždy 0, rev 2 viz §4.3), jinak zbývající bajty výstupu nebo volné místo pro
    parametry;
  - bajt 3: FRESULT posledního volání FatFs.
- **Ukazatel stavu:** nuluje ho zápis příkazu a pomalý přístup na data. Rychlé čtení souboru ho nenuluje (Q3).
  Manažer proto před každým čtením stavu pošle STSR (03h), viz `uc_status4` v `src/core/card.asm`.
- **Parametry:**
  - `B` je bajt;
  - `S` je řetězec ukončený libovolným bajtem < 20h (manažer posílá 0Dh);
  - buffer má 255 B.
- **Výstup:** čte se z 51h. Text končí 0Dh.
- **Jeden soubor a jeden adresář:** OPEN zavře adresář, READDIR a FILELIST zavřou soubor.
- **Jména:**
  - FatFs R0.13a, kódová stránka **CP852** (`FF_CODE_PAGE 852`), dlouhá jména do 31 znaků (`FF_MAX_LFN 32`);
  - delší jméno nebo jméno se znakem mimo CP852 karta podle zdrojů FatFs ukáže jako 8.3 a soubor jde otevřít
    i krátkým jménem (ověřit na HW: hw-otazky.md 5);
  - rozbor zdrojů fw 0.35 (2026-11-21): `pick_lfn` odmítne jméno od 32 znaků (`ff.c`, `i >= FF_MAX_LFN`), FatFs
    pak dá jméno 8.3 od Windows; zadat jméno od 32 znaků nejde (`create_name`: `FR_INVALID_NAME`), takže takový
    soubor jde jen krátkým jménem a nový soubor nebo adresář s delším jménem karta odmítne. FILELIST posílá celé
    jméno, READDIR a STAT ve FILINFO nejvýš 31 znaků (`pack_lfn`);
  - **velikost písmen jmen 8.3** (příznaky NT, `DIR_NTres`) FatFs zkomolí: `get_fileinfo` (`ff.c`, kopie
    `altname` do `fname`) bere příponu podle indexu `si >= 9` v řetězci s tečkou, ne podle pozice v položce. Malé
    jsou jen znaky od 10. místa: `README.TXt` za `README.txt`, `EMM1.MZE` za `EMM1.mze`, `readme.txT` za
    `readme.TXT`. Stejně se to ukázalo přes FTP karty (hw-otazky.md 41). Firmware se neměnil;
    opravila by to i FatFs R0.16 (vyvoj.md, „Knihovny a RAM firmwaru“, bod 4, s jmény do 255 znaků);
  - manažer: jméno do 64 znaků v paměti (`NAME_MAX`), prohlížeč nad 30 znaků prvních 25, `~` a příponu,
    `fileman` nad 26 znaků prvních 25 a `~`; nový adresář ve `fileman` nejvýš 31 znaků (`NAMEMAX`);
  - cesty `/` i `\`, `.` a `..`, velká a malá písmena se nerozlišují.
- **Záznam FILINFO** (READDIR, STAT), 55 B:
  - +0 velikost (DWORD);
  - +4 datum FAT;
  - +6 čas FAT;
  - +8 atributy (10h DIR);
  - +9 jméno 8.3 (13 B);
  - +22 délka dlouhého jména;
  - +23 dlouhé jméno (32 B). V fw 0.26 nevyplněné (Q2).

## 2. Příkazy, které manažer používá (fw 0.26)

| Kód | Příkaz | Parametry | Výstup | Kde v manažeru |
|---|---|---|---|---|
| 00 | RESET | – | – | start (`uc_detect`) |
| 03 | STSR | – | – | před každým čtením stavu |
| 04 | STORNO | – | – | po chybě neznámého příkazu (INFO na fw 0.26) |
| 06 | REVD | – | 4 B: verze 0, revize 26 (1Ah), podtyp 3, typ počítače | detekce karty |
| 10 | MOUNT | B jednotka 0–7, S cesta | – | `API_MOUNT` (`api.asm`), modul `mounts` (U) |
| 21 | CHDIR | S | – | prohlížeč |
| 30 | STAT | S | FILINFO | datum a čas v prohlížeči |
| 42 | FILELIST | S adresář | `jméno[/]` 0Dh `velikost` 0Dh … | `dir.asm` |
| 50 | OPEN | B režim, S cesta | – | spouštění, moduly, INI |
| 54 | CLOSE | – | – | |
| 56 | SIZE | – | DWORD | |
| 60, 61 | RTCSETD, RTCSETT | B den, měsíc, rok−1980 / hodina, minuta, sekunda | – | modul hodin |
| 62, 63 | RTCGETD, RTCGETT | – | 3 B | hodiny v záhlaví |
| 95 | INFO | – | 16 B (§4.1) | detekce rozšíření (na fw 0.26 chyba) |

- **Jednotky MOUNT:** 0–3 FDD, 4 RAM disk, 5 QD, 6 EMM, 7 SASI.
- **Konfigurace jednotky:** karta zapíše cestu bez konce řádku do `/unicard/fd0.cfg`–`fd3.cfg`, `ramdisc.cfg`,
  `qd.cfg`, `emm.cfg` nebo `sasi.cfg` a jednotku z ní načte. Prázdná cesta konfiguraci smaže. Relativní cesta se při
  načtení bere od kořene.
- **Režim OPEN:**
  - 01 READ, 02 WRITE, 04 CREATE_NEW, 08 CREATE_ALWAYS, 10 OPEN_ALWAYS;
  - 20h převádí data SharpASCII.

## 3. Chyby fw 0.26, na které manažer narazí

Číslování Q podle DPI `unicard.md` §9. Sloupec „Manažer“ popisuje, jak to manažer dělá v legacy režimu (bez rev 2).

| # | Chyba | Manažer | Rev 2 |
|---|---|---|---|
| Q1 | SEEK nehýbe proudem dat | soubor znovu otevře a přeskočí | opraveno (už v `main`, `b689d04`) |
| Q1b | TRUNC zkracuje na ukazateli FatFs | nepoužívá | zkrátit na logické pozici |
| Q2 | READDIR/STAT nevyplní dlouhé jméno | jména z FILELIST, datum ze STAT | vyplnit, nejvýš 31 znaků, doplnit nulami |
| Q3 | rychlé čtení nenuluje ukazatel stavu | STSR před čtením stavu | nulovat i na rychlé cestě |
| Q5 | OPEN nezavře předchozí soubor (cache se ztratí) | zavírá sám | OPEN napřed zavře soubor |
| Q6 | REV píše přes neplatný ukazatel | nepoužívá | opravit |
| Q7 | zápis bez FA_WRITE projde, zápis za 4 KB bez FA_READ selže | zápis otevírá s FA_READ | zápis bez FA_WRITE = chyba 4 |
| Q8 | FILELIST: velikost ≥ 10⁸ nesmysl | velké HDF ukáže špatně | opravit |
| Q10 | chyba `f_readdir` uprostřed adresáře čte za buffer | – | zavřít adresář, chyba 6 |
| Q11 | chybový kód vždy 0 | hlášky obecné | kódy podle §4.3 |
| Q14 | RTCSETD s rokem < 2000 přeteče | modul hodin hlídá 2000–2099 | chyba 2 |
| — | MOUNT s prázdnou cestou (vysunutí) hlásí chybu, i když disk vysune | bere jako úspěch | OK |
| — | MOUNT neexistujícího obrazu: chyba, konfigurace ale zůstane zapsaná a jednotka prázdná | hlásí chybu | stejně (chyba 6, FRESULT 4) |
| — | cesta QD ≥ 32 znaků přepíše zásobník (`emu_QD_reopen`, `newName[32]`) | cestu QD omezí na 31 znaků (modul `mounts`) | buffer na plnou cestu |
| — | `network.cfg` se čte jen při zapnutí, IP jen statická | modul sítě píše cfg, hláška „vypnout a zapnout“ | SETCONFIG použije hned, `DHCP=1` |
| — | zápis: `repo_write1` označil stránku cache za změněnou jen při jiném bajtu, než měl buffer. Po OPEN s CREATE_ALWAYS ale buffer držel starý obsah souboru, který klient předtím četl (`term.cfg`, `fm.cfg`): stejný text uložený znovu se nezapsal. Mezera za koncem (SEEK a zápis) dostala bajty jiného souboru z bufferu | – | opraveno ve fw 0.34 (`2c1f723`, `826da55`; verze se nezvýšila, autor) |
| — | zápis: `repo_write1` nastaví velikost souboru (`fh.obj.objsize`) hned, data jdou do FatFs až při CLOSE (`emu_RAMDISC_fsync`) a chyba `f_lseek`/`f_write` se nekontroluje. Když zápis selže (plná karta nebo špatný počet volných clusterů ve FSINFO: `create_chain` vrátí 0 a `f_write` skončí s FR_OK a 0 B; chyba SD), `f_sync` zapíše položku adresáře s velikostí a bez clusteru (`FA_MODIFIED` z `f_open`): soubor je nečitelný (FR_INT_ERR, FTP ho nestáhne), chkdsk ho zkrátí na 0 B. CLOSE hlásí OK | od 2026-11-15 hlásí neuložení (`sort.cfg`, `term.cfg`, `fm.cfg`, nastavení, editor) | opraveno ve fw 0.34 (`ca25d1e`): velikost pro klienta zvlášť (`MZFrepo.size`), CLOSE/SYNC/TRUNC/zápis přes stránku vrátí chybu 6 s FRESULT (7 = karta plná) |
| — | DNS: `dns_setserver` na sloty 1 a 2 | – | sloty 0 a 1 |
| — | FTP: špatné heslo nezabrání přihlášení | – | opravit |
| — | telnet trvale přesměruje výstup shellu a SIO B | – | vrátit po odpojení |

## 4. UC API rev 2

**Cíl:** jedno API pro Unicard mk3b a další karty, kompatibilní s MZPico, kde to jde (kódy 90h–9Ah, A0h–A9h, chybové kódy).
Klient napsaný pro fw 0.26 funguje beze změny: rev 2 opravuje chyby a přidává příkazy, nic neubírá.

### 4.1 Detekce: INFO 95h

Výstup 16 B. Karta bez INFO (fw 0.26) nastaví ERROR a klient pošle STORNO.

| Bajt | Obsah |
|---|---|
| 0 | revize rozšíření: 1 = MZPico a mk3b `main` (jen INFO a NET), **2 = UC API rev 2** |
| 1 | deska (jen při [0] = 2): 01h Unicard mk3b, jiné hodnoty jiné karty. Typ počítače dává REVD [3]. |
| 2 | 0 (MZPico: flash v MB) |
| 3 | příznaky MZPico: 01h Wi-Fi (mk3b od fw 0.31: cloud dostupný, je síť), 02h zvuk, 04h adresáře jako diskety, 08h NET A0–A9, 10h hodiny z NTP (mk3b od fw 0.28: s `TIMEZONE`) |
| 4–7 | 0 (MZPico: volná paměť) |
| 8–9 | **příznaky UC** (WORD), jen při [0] = 2, viz níže |
| 10–11 | jen při [0] = 2: **testovací verze firmwaru** (mk3b od fw 0.38b1): [10] písmeno přípony (ASCII, `b`), [11] její číslo; fw 0.38b1 = REVD 0, 38 a `b`, 1. Vydaná verze, starší firmware a MZPico 0, 0. REV 05h, REVD 06h a `GETCONFIG STATUS VERSION` příponu nemají (aplikace vidí 0.38). Manažer ji píše do titulku a do Info („fw 0.38b1“). |
| 12–15 | 0 |

**Příznaky UC (bajty 8–9):**

| Bit | Hodnota | Karta umí |
|---|---|---|
| 0 | 0001h | GETCONFIG 92h a SETCONFIG 99h |
| 1 | 0002h | MOUNTS 98h |
| 2 | 0004h | COPY 9Ah |
| 3 | 0008h | SEEK a TELL podle logické pozice (Q1) |
| 4 | 0010h | dlouhé jméno ve FILINFO (Q2) |
| 5 | 0020h | vysunutí (MOUNT s prázdnou cestou) hlásí OK |
| 6 | 0040h | RESTART 9Bh |
| 7 | 0080h | svazek `cloud:` (FILELIST, READDIR, OPEN, COPY) a LISTVOL 90h (fw 0.31) |
| 8 | 0100h | vzdálené klávesy RKEY 9Ch (§4.9, mk3b fw 0.37) |

Rev 2 znamená i opravy z §3 a chybové kódy z §4.3. Příznaky dovolí kartě (třeba nové, v začátcích) ohlásit, co
z rev 2 opravdu umí. **Manažer** nastaví `CAP_REV2` při [0] ≥ 2 a podle příznaků vybere cestu: READDIR místo
FILELIST + STAT, SEEK místo znovuotevření, MOUNTS místo čtení cfg, SETCONFIG místo zápisu INI.

### 4.2 Opravy chování (rev 2)

Opravy viz sloupec „Rev 2“ v §3. Navíc:
- **Jména:** CP852 jako fw 0.26. Jméno, které se nevejde, jako 8.3.
- **QD:** cesta celá (omezení na 31 znaků v manažeru pro rev 2 odpadá).
- **Síť:**
  - `DHCP=1` v `network.cfg` zapne DHCP;
  - SETCONFIG sekce `NETWORK` použije adresy hned (`netif_set_addr`);
  - DNS sloty 0 a 1;
  - FTP kontroluje heslo.

### 4.3 Chybové kódy (stav bajt 2 při ERROR)

Podle MZPico. Klient fw 0.26 čte jen bit 7 a nic nepozná.

| Kód | Význam | Příklad |
|---|---|---|
| 0 | neuvedeno | |
| 1 | NOT_IMPLEMENTED | neznámý příkaz |
| 2 | BAD_PARAM | jednotka MOUNT > 7, neplatné datum RTC, prázdný klíč SETCONFIG, zápis do sekce `STATUS` |
| 3 | OVERFLOW | přetečení bufferu parametrů |
| 4 | NO_FILE | TELL/SIZE/SEEK/TRUNC/SYNC bez otevřeného souboru, zápis do souboru bez FA_WRITE |
| 5 | BUSY | operace na pozadí běží (bit 6), COPY nebo SETCONFIG s otevřeným souborem |
| 6 | FATFS | chyba FatFs, FRESULT je v bajtu 3; od fw 0.34 i neuložená cache souboru při CLOSE, SYNC, TRUNC a zápisu přes hranici 4 KB (FRESULT 7 = karta plná, 1 = chyba SD); po fw 0.38b2 FRESULT 16 (`FR_LOCKED`) = soubor je připojený obraz disku (OPEN se zápisem, RENAME, UNLINK, cíl COPY a stahování), napřed ho odpojit |
| 7 | CLOUD | chyba svazku `cloud:`, v bajtu 3 kód CLOUD_ERR_* (§4.6) |

Příkazy NET A0h–A9h mají vlastní kódy 6–11 (`E:\SAPI_GIT\BomberNet\docs\net-protocol.md`). Význam kódu tedy
závisí na příkazu, stejně jako v MZPico.

**Relay NET (mk3b od fw 0.30):**
- **WebSocket (výchozí):** `ws://api.mzpico.com/net?game=G&create=1` nebo `&code=ABCD`, stejná relay jako MZPico
  a webová hra. V `network.cfg` `NETRELAY` = jméno, IP nebo `ws://jméno:port`; prázdné nebo chybí =
  `api.mzpico.com:80`.
- **TCP s JSON řádky:** `NETRELAYADDR` (IP), BomberNet `relay/relay.py`, port 8766. Tak to uměla fw 0.26–0.29.
- **`NETRELAYPORT`** mění port obou cest. CREATE a JOIN čekají na relay nejvýš 15 s.

### 4.4 Nové příkazy

| Kód | Příkaz | Parametry | Výstup |
|---|---|---|---|
| 92 | GETCONFIG | S sekce | proud záznamů 80 B: klíč 16 B + hodnota 64 B, obojí doplněné nulami |
| 98 | MOUNTS | – | text: řádek `jednotka:cesta` 0Dh pro každou jednotku |
| 99 | SETCONFIG | S sekce, S klíč, S hodnota | – |
| 9A | COPY | S zdroj, S cíl | – |
| 9B | RESTART | – | – |

**GETCONFIG 92h:**
- **Proud záznamů** jako READDIR: dokud záznamy jsou, svítí stavový bit 2. Konec poznáte tak, že bit 2 zhasne.
  Neexistující sekce nebo soubor = prázdný proud, ne chyba.
- **S otevřeným souborem chyba 5.** Firmware 0.27 skládá záznamy ve vyrovnávací paměti souboru. Otevřený adresář
  se zavře.
- **Konfigurační soubor nejvýš 4 KB**, větší je chyba 6 (FR_DENIED).
- **Klíče** jsou velkými písmeny, hodnoty tak, jak jsou v souboru (bez komentáře za `;` nebo `#`). Klíč bez
  hodnoty má hodnotu prázdnou.
- **Sekce:**

  | Sekce | Soubor | Obsah |
  |---|---|---|
  | `NETWORK` | `/unicard/network.cfg` (i řádky bez hlavičky sekce) | IPADDR, NETMASK, GATEWAY, DNSADDR, DNSADDR2, HWADDR, DHCP, TCPADDR, TCPPORT, NETRELAY (fw 0.30), NETRELAYADDR, NETRELAYPORT, CLOUDHOST (fw 0.31), FTP_NAME, FTP_PASSWORD, TIMEZONE, NTP_SERVER (fw 0.28) |
  | `MZ`, `MZ800`, `MZ700`, `MZ1500` | `/unicard/unicard.cfg`, sekce stejného jména | VGA, BORDER, BORDERLINE, QD_CHANGE, UART, (MZ-700) CGROM, CGROMFILE |
  | `STATUS` | jen ke čtení, skutečný stav | IPADDR, NETMASK, GATEWAY, DNSADDR, DNSADDR2, HWADDR (použité), LINK (0/1), DHCP (0/1), VERSION (text jako REV), NTP (fw 0.28, viz níže), CLOUD (fw 0.32, §4.6), OPENCPU (mk3b fw 0.36, MZ-800, §4.8); karta s Wi-Fi navíc RSSI (síla signálu v dBm, např. `-51`; návrh 2026-11-13 pro karty s Wi-Fi, manažer podle něj kreslí vějířek, bez něj plný) |

  `STATUS` nahrazuje výpis LANINFO ze sériového shellu karty.
- **Hodiny z NTP** (fw 0.28, rozhodnutí autora 2026-11-12):
  - `TIMEZONE` v sekci `NETWORK`: řetězec POSIX TZ, např. `CET-1CEST,M3.5.0,M10.5.0/3`. Bez něj se NTP nepoužije;
  - `NTP_SERVER`: jméno nebo adresa serveru, výchozí `pool.ntp.org`;
  - karta se zeptá, až naběhne síť, a jen když hodiny nejsou nastavené (rok 2000, hodnota RTC po výpadku napájení
    bez baterie). Nastavené hodiny nepřepíše a pravidelná synchronizace není. Přechod na letní čas proto hodiny
    samy nesledují;
  - `STATUS` klíč `NTP`: `OFF` (bez `TIMEZONE`), `BAD TIMEZONE`, `WAIT`, `FAIL` (bez odpovědi, zkouší dál každou
    minutu), `SET` (nastavené z NTP), `KEPT` (hodiny už byly nastavené);
  - INFO bajt 3 příznak 10h s platnou `TIMEZONE` (jako MZPico);
  - **MZPico** (`ntp_server`, `timezone` v `[cloud]`) nastavuje čas po každém připojení Wi-Fi a pak každou hodinu,
    výchozí pásmo tam je UTC;
  - emulátor síť nemá a jeho hodiny jdou podle PC: `NTP=KEPT` s `TIMEZONE`, jinak `OFF`.

**SETCONFIG 99h:**
- Přepíše klíč v sekci souboru podle tabulky výše. Komentáře, pořadí a ostatní sekce zůstanou. Chybějící klíč
  přidá na konec sekce, chybějící sekci na konec souboru.
- **Prázdná hodnota** klíč smaže.
- **Sekce `NETWORK`:** karta síť použije hned, bez vypnutí. Platí to pro adresu nebo DHCP, DNS, FTP a relay NET.
  Smazaný klíč platí jako výchozí. **MAC (HWADDR) platí až po zapnutí**, řadič Ethernetu ji má od startu.
- **Chyby:**
  - 2: prázdná sekce nebo klíč, `]` v sekci, `=` v klíči, sekce `STATUS`;
  - 5: otevřený soubor;
  - 6: chyba zápisu.

**MOUNTS 98h:**
- Pro každou jednotku jeden řádek `jednotka:cesta` 0Dh, v pořadí 0–7. Prázdná cesta = jednotka prázdná.
- **Jednotky:** `1:`–`4:` FDD 0–3 a `Q:` QD jako MZPico, mk3b navíc `R:` RAM disk, `E:` EMM a `S:` SASI. Pořadí
  řádků `1 2 3 4 R Q E S`.
- **Cesta** je ta, ze které je jednotka načtená (na mk3b obsah cfg).
- **Výstup může být delší než 255 B.** Klient čte, dokud nezhasne bit 1, a délce v bajtu 2 nevěří. Firmware 0.27
  posílá výstup po řádcích, bajt 2 počítá jen právě čtený řádek.

**COPY 9Ah:**
- Zkopíruje soubor a cíl přepíše (FA_CREATE_ALWAYS). Adresáře nekopíruje.
- **Chyby:**
  - 2: prázdná cesta;
  - 5: otevřený soubor;
  - 6: chyba FatFs. Stejná cesta zdroje a cíle je FR_DENIED, otevření cíle by zdroj smazalo.
- **Běží na pozadí** (autor 2026-11-12; od fw 0.28, fw 0.27 kopíruje celé pod WAIT, asi 2 s na MB):
  - příkaz zkontroluje parametry a soubory otevře; chyby výše hlásí hned;
  - pak kopie běží a svítí stavový bit 6 (IN_PROGRESS), bajt 2 ukazuje průběh v procentech (0–99);
  - klient čte stav (STSR a 4 bajty), dokud bit 6 nezhasne. Pak je stav OK, nebo chyba 6 s FRESULT;
  - mezitím ostatní příkazy a přístupy na data dostanou chybu 5 (BUSY) a kopie běží dál, STSR projde;
  - **STORNO a RESET kopii zruší** a nedokončený cíl smažou. Stav je pak OK.
- **Proti MZPico:** MZPico kopíruje na pozadí jen z `cloud:` a RESET ani STORNO tam kopii nezruší (BUSY); průběh
  nehlásí (bajt 2 = 0). Klient napsaný pro MZPico s tím funguje, rev 2 jen přidává zrušení a průběh.
- **Emulátor** zkopíruje 64 KB při každém čtení stavového bajtu 0.

**RESTART 9Bh:**
- Restart firmwaru karty, třeba po ruční změně `network.cfg`. Počítač se neresetuje.
- Repozitář je po restartu ve stavu po zapnutí a `network.cfg` je znovu načtený a použitý. Klient po RESTART
  pošle RESET a znovu detekci.
- **Firmware 0.27** restartuje programově. Úplný reset STM32 by počítači vzal zařízení, která karta emuluje.
  MAC a `unicard.cfg` proto platí až po zapnutí.

### 4.6 Svazek `cloud:` (fw 0.31)

Soubory z `api.mzpico.com` jako v MZPico (hry, jazyky, nástroje; jen ke čtení). Rozhodnutí v
rozhodnuti.md (2026-11-13).

- **Cesty:** `cloud:/`, `cloud:/featured`, `cloud:/featured/Bomber_Man.mzf`. Bez `cloud:` cesta patří SD kartě
  jako dřív.
- **Na pozadí:** FILELIST, READDIR, OPEN a COPY s cestou `cloud:` vrátí hned OK a pracují dál.
  - Svítí stavový bit 6 (IN_PROGRESS), u stahování je v bajtu 2 průběh v procentech.
  - Klient čte stav, dokud bit 6 nezhasne. Pak je OK, nebo chyba.
  - Mezitím STSR projde, STORNO a RESET požadavek zruší (nedokončený soubor se smaže), ostatní příkazy a data
    dostanou chybu 5.
- **FILELIST a READDIR:** po zhasnutí bitu 6 záznamy jako u adresáře na SD (bit 2). Složky napřed, bez `..`
  (ten si přidá klient). READDIR má datum 0 a 8.3 = začátek jména.
  - Neexistující složka je prázdný výpis (tak odpovídá server).
  - Výpis nejvýš 8 KB textu FILELIST (asi 300 her), větší = chyba 7/4.
- **OPEN** jen pro čtení (zápis = chyba 6 FR_WRITE_PROTECTED). Karta soubor stáhne do `/unicard/cloud.tmp`
  a otevře ho. Pak se čte jako každý soubor (i rychlou cestou a SEEK).
- **COPY** z cloudu stáhne soubor rovnou do cíle na SD. Do cloudu zapisovat nejde (FR_WRITE_PROTECTED).
- **LISTVOL 90h:** text `sd:` 0Dh, s funkční sítí i `cloud:` 0Dh (jako MZPico).
- **Detekce:** příznak UC 0080h v INFO (karta cloud umí); INFO [3] bit 0 = cloud je dostupný (je síť).
- **Kontrola serveru (fw 0.32, autor 2026-11-14):** GETCONFIG STATUS má klíč `CLOUD`, manažer podle něj kreslí
  obláček vlevo od sítě (`WAIT` bliká, `OK` svítí, jinak nic).

  | Hodnota | Význam |
  |---|---|
  | `OFF` | není síť (cloud nedostupný) |
  | `WAIT` | síť je, server ještě neověřený |
  | `OK` | server odpověděl |
  | `FAIL` | server neodpověděl (DNS, spojení, 10 s bez dat) |

  - Karta se zeptá 2 s po naběhnutí sítě a pak každou minutu: `GET /list?path=/`, stačí stavový řádek odpovědi
    (200 = `OK`, jiný kód = `FAIL`), spojení hned zavře.
  - Kontrola běží na pozadí jako požadavek MZ a požadavku MZ ustoupí: MZ kvůli ní nikdy nedostane BUSY a výpis,
    který právě čte, zůstane.
  - Stav nastaví i dokončený požadavek MZ: server odpověděl (i 404) = `OK`, neodpověděl = `FAIL`.
- **Chyby (kód 7, bajt 3 = CLOUD_ERR_* jako MZPico):**

  | Kód | Význam |
  |---|---|
  | 1 | NOT_CONNECTED: není síť, DNS nebo spojení selhalo |
  | 2 | TIMEOUT: 10 s bez dat od serveru |
  | 3 | FAILED: odpověď není 200 (soubor není), spojení přerušené |
  | 4 | TOO_LARGE: výpis se nevejde |
  | 5 | BUSY: už běží jiný požadavek |
  | 7 | INVALID: špatná odpověď, MZF kratší, než říká jeho hlavička |

  Chyba zápisu na SD při stahování je chyba 6 s FRESULT.
- **Server:** HTTP bez TLS, port 80: `GET /list?path=/featured` (JSON `{"path":…,"folders":[…],"files":[{"name":…,
  "size":…}]}`), `GET /download?path=/featured/x.mzf`. Stažené tělo `api.mzpico.com` posílá v kódování chunked
  i s hlavičkou Content-Length, karta to pozná podle prvního bajtu. `CLOUDHOST` v `network.cfg` = jiný server
  (jméno nebo IP[:port]).
- **Kontroly stažení (fw 0.38b1):** chunked za Content-Length musí skončit tam, kam ukazuje délka, a nesmí být
  delší; tělo bez délky do konce spojení jen u MZF; výpis jen celý JSON. Jinak chyba 7 / INVALID.
- **Proti MZPico:** MZPico stahuje do RAM (do 48 KB) a podává jen MZF, mk3b přes soubor na SD, takže i delší
  soubory a ne-MZF. STORNO a RESET MZPico během požadavku nezruší (BUSY). Klient napsaný pro MZPico funguje.
- **Emulátor** (vlastní build): místo serveru složka počítače z proměnné prostředí `MZ800EMU_UNICARD_CLOUD`.
  Bez ní karta cloud nemá, neexistující složka = cloud bez sítě. Výpis je hotový po třech čteních stavu,
  stahuje se 1 KB na čtení stavu. STATUS `CLOUD` je `OK`, když složka existuje, jinak `OFF`;
  `MZ800EMU_UNICARD_CLOUD_STATE` hodnotu přepíše (testy `WAIT`, `FAIL`).

### 4.7 TCP klient a DNS (80h–89h; fw 0.26, opravy fw 0.33)

Jedno spojení, jen klient (terminál manažeru). Firmware původních autorů a DPI-1 mají
totéž; MZPico ne (ERROR 1).

| Kód | Příkaz | Vstup | Výstup |
|---|---|---|---|
| 80h | TCPSTATUS | – | 10 B: připojeno (0/1), **stav** (fw 0.33), WORD bajtů k přečtení, IP (4 B), port (WORD) |
| 81h | TCPIP | 4 B IP (a.b.c.d) | – |
| 82h | TCPPORT | WORD | – |
| 83h | TCPOPEN | – | – (navazuje na pozadí) |
| 84h | TCPCLOSE | – | – |
| 85h | TCPSEND | WORD délka (bit 15 = odeslat hned) a data | – |
| 86h | TCPRECV | WORD nejvýš | WORD n a n bajtů (n ≤ 253) |
| 88h | DNSREQ | jméno (řetězec) | – |
| 89h | DNSRES | – | 5 B: stav (1 překládá, 2 hotovo, 3 neznámé, 4 špatné jméno), IP |

- **Stav v bajtu 1 TCPSTATUS (fw 0.33, čísla jako firmware DPI-1):** 0 nic, 1 navazuje, 2 spojeno, 3 selhalo
  (odmítnuto, reset, vypršel čas), 4 server zavřel (přijatá data jdou dál číst). Dřív tam byla vždy 0.
- **Příjem (fw 0.33):** data čekají v bufferu 3 KB, dokud je MZ nepřečte; serveru se potvrdí jen přečtené, takže
  server neposílá víc, než MZ stihne. Do 0.32 karta brala jen první kus paketu a do 1 KB, zbytek zahodila.
- **TCPSEND:** 1–252 B; delší = chyba 3 (fw 0.33; dřív odeslal paměť za bufferem, Q9).
- **TCPOPEN a TCPCLOSE** vypnou převod Sharp ASCII.
- **Emulátor** (vlastní build, `unicard_tcp.c`): skutečné spojení ze soketu počítače, neblokující; DNS přes
  resolver počítače hned (DNSRES pak 2 nebo 3); stavy jako fw 0.33. Windows hlásí odmítnuté spojení až asi
  za 2 s (opakuje SYN).

### 4.8 OpenCPU (CAh–CEh; mk3b fw 0.36, firmware pro MZ-800)

Program na MZ nahraje přes port 50h/51h do paměti karty kód ARM (Thumb) a spustí ho (NOBOMI; používá ho UniDoom).
Paměť je SRAM3 čipu STM32F429, **0x20020000–0x2002FFFF** (64 KB); F407 ji nemá. Tutéž paměť používá cache RAM
disku. Ve fw 0.36 proto OpenCPU funguje jen s `unicard.cfg` `[MZ800] RAMDISC_CACHE = OFF`. Od fw 0.37 si ji OpenCPU
půjčí: první příkaz CAh–CEh uloží změněné bloky cache na SD (MZ mezitím čeká, obvykle žádné nejsou) a RAM disk pak
do resetu MZ běží bez cache (pomaleji, data zůstanou); po resetu MZ zase s cache. Kód v SRAM3 reset MZ nepřežije,
program ho po startu nahraje znovu. Jestli jde OpenCPU použít, řekne předem `GETCONFIG STATUS` klíč **`OPENCPU`**
(`1` lze, `0` ne). Ostatní karty a cíle firmwaru klíč nemají a příkazy neznají (ERROR 1).

| Kód | Příkaz | Vstup | Výstup |
|---|---|---|---|
| CAh | CPUADDR | 4 B adresa (nižší bajt napřed) | – |
| CBh | CPUWRITE | 1 B | – (zapíše na adresu, adresa +1) |
| CCh | CPUREAD | – | 1 B (adresa +1) |
| CDh | CPUCALL | 4 B adresa (bit 0 = 1, Thumb) | – |
| CEh | CPUREAD16 | – | 16 B (adresa +16) |

- **Chyby:** 1 NOT_IMPLEMENTED, když OpenCPU nejde (`OPENCPU=0`: F407, ve fw 0.36 i zapnutá cache); paměť se
  nezmění, čtení nevrátí data.
  2 BAD_PARAM pro adresu mimo SRAM3. Za koncem SRAM3 adresa pokračuje od jejího začátku.
- **CPUCALL:** kód běží v hlavní smyčce karty. Dokud se nevrátí (`BX LR`), čte se z datového portu 51h hodnota
  CDh a karta jinak nic neobsluhuje (síť, SD, RAM disk, diskety); obraz VGA běží dál. Program na MZ tedy po CDh
  čte port 51h, dokud nedostane jinou hodnotu než CDh.
- **Registry:** firmware volá kód z hlavní smyčky jako funkci C (AAPCS). Kód musí zachovat r4–r11, s16–s31 a SP
  a vrátit se `BX LR` (nebo `POP {…, PC}`). Překladač C to zajistí sám, v assembleru se na to musí dát pozor.
  Hlavní smyčka má v těch registrech adresy portů GPIO. Přepsaný r4 (2026-11-24) poslal uvolnění WAIT do SRAM
  místo na pin. MZ zůstal ve WAIT bez obnovy DRAM a kartu vzkřísil až reset čipu
  (hw-otazky.md 46). Emulátor ve forku porušení hlásí.
- **Rychlost** (CPUTIME, fw 0.38b1, hw-otazky.md 46): karta stihne zhruba třetinu taktů
  Cortex-M4 při 168 MHz (2,8–3,1× déle než bez čekání). Například:
  - smyčka 6 instrukcí ALU: 139 ns;
  - smyčka 8 instrukcí se 3 čteními a 2 zápisy do SRAM3: 177 ns;
  - smyčka 6 instrukcí FPU: 167 ns;
  - smyčka s UDIV a SDIV: 225 ns.

  Od CDh do rozběhu kódu uplyne asi 0,1 ms.
- **Služby pro kód:** `SVC 0` = bod do VRAM MZ-800 (r0 x, r1 y, r2 barva 0–15). Adresa kopie VRAM je ve
  vektorové tabulce firmwaru na 0x08008228.

### 4.9 Vzdálené klávesy (RKEY 9Ch; mk3b fw 0.37)

Program na MZ (manažer) dostane klávesy poslané kartě po síti, jako by je někdo psal: dálkové ovládání
a automatizace (autor 2026-11-23). Klávesnici MZ čte 8255 na desce počítače, karta do ní zasáhnout nemůže. Klávesy
proto fungují jen v programech, které se karty ptají, ve hrách ne.

- **Fronta** 64 kódů v kartě. Plní ji shell karty (telnet, port 23):
  - `KEY hh hh …` přidá kódy (šestnáctkově), dokud je místo;
  - `KEY` jen vypíše stav, `KEY CLR` frontu vyprázdní;
  - odpověď `OK:KEY queued=n added=m`: ve frontě je n kódů, m z řádku se vešlo (zbytek poslat později).
- **RKEY 9Ch:** zápis na port 50h jen ohlásí, že příští čtení portu 51h vrátí další kód z fronty, nebo 0, když je
  prázdná. Karta obojí obslouží hned v přerušení, bez čekání na hlavní smyčku. **Stav repozitáře se nemění**
  (příkaz a jeho výstup, otevřený soubor nebo adresář, parametry), takže se dá ptát kdykoli. Jakýkoli jiný zápis na
  porty karty ohlášení zruší. V programu `ld a,9Ch` / `out (50h),a` / `in a,(51h)`.
- **Reset MZ** frontu vyprázdní: klávesy pro jeden program nedostane další.
- **Kódy** si určuje program, karta je jen přenáší. Manažer bere tvar svého `kbd_key` (`src/core/kbd.asm`):
  - znak 20h–7Eh, CR 0Dh, ESC 1Bh, BS 08h, TAB 09h, CTRL+písmeno 01h–1Ah;
  - zvláštní klávesa 80h + `K_*` (`build/gen/keys.inc`): šipky 81h–84h, F1–F10 90h–99h, příkazy ALPHA+písmeno
    0A0h–0B9h.
- **Detekce:** příznak UC 0100h v INFO (§4.1). Manažer se pak ptá v `kbd_poll`, když z klávesnice nic nečeká, tedy
  jednou za snímek (`CAP_RKEY`).
- **Nástroj:** `tools/ucremote.py` převede jména kláves a text na kódy, pošle je přes shell, umí počkat, až manažer
  frontu vybere, a stáhnout snímek obrazovky karty (vyvoj.md, „Vzdálené ovládání“).
- **Emulátor** (vlastní build) plní frontu ze souboru hostitele `MZ800EMU_UNICARD_RKEY` (test `run_rkey.py`).

### 4.10 Svazek `ftp:` (mk3b fw 0.38b1, 2026-11-25)

Autor 2026-11-25: klient FTP „s ohledem na RAM v Unikartě“, po rozboru („RAM 2026-11-25“ v vyvoj.md) svazek
ve firmwaru jako `cloud:`: sdílí jeho buffer výpisu (8 KB v CCM) a stahuje rovnou na SD; nová RAM asi 0,5 KB.

- **Servery** v `/unicard/ftp.cfg` (INI, sekce = jméno serveru, nejvýš 16 znaků bez `/`):

  ```
  [doma]
  HOST=192.168.1.10
  PORT=21
  USER=martin
  PASS=heslo
  ```

  `HOST` jméno nebo IP, `PORT` výchozí 21, `USER` výchozí `anonymous`, `PASS` výchozí prázdné. Řádky `;` a `#`
  jsou poznámky. V manažeru je upravuje modul `ftpcfg` (SHIFT+P, Setup „FTP servers“).
- **Cesty:** `ftp:/` je seznam serverů (adresáře, bez sítě), `ftp:/doma/cesta/soubor` cesta na serveru `doma`.
- **Detekce:** příznak UC 0200h v INFO (karta svazek umí); LISTVOL 90h vrací `ftp:`, když `ftp.cfg` má aspoň jeden
  server a je síť.
- **Příkazy s cestou `ftp:`** běží na pozadí jako u `cloud:` (stav bit 6, bajt 2 průběh, chyba 7 a kód v bajtu 3);
  najednou jen jedna úloha cloudu nebo FTP, jinak chyba 5 (BUSY):
  - FILELIST, READDIR: výpis adresáře (MLSD, když ho server hlásí ve FEAT, jinak LIST ve tvaru Unix `ls -l` nebo DOS);
  - OPEN jen pro čtení: stažení do `/unicard/cloud.tmp`, pak jako obyčejný soubor;
  - COPY z `ftp:` na SD stáhne do cíle, COPY z SD do `ftp:` nahraje (STOR); mezi dvěma servery ne;
  - MKDIR (MKD), UNLINK (soubor DELE, adresář RMD), RENAME na stejném serveru (RNFR, RNTO);
  - STAT (fw `8dda641`, autor 2026-11-25: „STAT přidej“): na pozadí čerstvý výpis nadřazeného adresáře na serveru
    a v něm jméno (napřed přesně, pak bez ohledu na velikost písmen). Starý výpis se nepoužije, buffer přepíše
    každé nahrání. FILINFO jako READDIR (velikost, `AM_DIR` nebo `AM_ARC`, datum 0); `ftp:/` je adresář hned.
    Není-li tam: chyba FatFs 4 (`FR_NO_FILE`) jako `f_stat`; výpis, který se nevejde: chyba 7, kód 4. Jméno čeká
    v `buf_byte` (ostatní příkazy karta mezitím odmítne), nová RAM žádná. **Klient na STAT s cestou `ftp:` musí
    čekat** (stav bit 6); prohlížeč jádra ho na síťových svazcích neposílá.
- **Protokol:** pasivní režim (EPSV, pak PASV), TYPE I; každý příkaz karty se přihlásí zvlášť a na konci odejde (QUIT),
  spojení se nedrží; 10 s bez odpovědi = TIMEOUT. Kódy v bajtu 3 jako cloud (1 bez sítě nebo spojení, 2 časový limit,
  3 záporná odpověď serveru, 5 BUSY, 7 špatná odpověď) a nový **8 = přihlášení odmítnuto** (530).
- **Emulátor:** `MZ800EMU_UNICARD_FTP` = složka počítače, každá podsložka je jeden server (bez skutečného FTP, jako
  cloud se složkou).
- **Manažer:** kořen ukáže svazky z LISTVOL (`cloud:`, `ftp:`) místo pevného `cloud:`; `fileman` kopíruje na server
  i ze serveru, maže, zakládá adresáře; po kopii ze serveru porovná velikost s výpisem jako u cloudu.
- **Stav 2026-11-25:** firmware hotový (`martin_038` `a6c8891`, `emu_FTPC.c`, data 524 B v CCM), host test
  `tests/fw/run_fwftpc.py` (179 kontrol: `ftp.cfg`, přihlášení, EPSV a PASV, LIST Unix a DOS, RETR se SIZE, STOR
  po 2 segmentech, MKD, DELE a RMD, RNFR a RNTO, chyby, časový limit, zrušení, BUSY proti cloudu). Na kartě zatím
  ne. STAT od `8dda641`.
- **Emulátor:** se složkou `MZ800EMU_UNICARD_FTP` jsou servery její podsložky (testy; fork `6aae3a7`); bez ní čte
  jako karta `/unicard/ftp.cfg` emulované SD a mluví se skutečnými servery přes síť počítače (fork `8988f1e`,
  `unicard_ftp.c`: každý požadavek ve vlastním vlákně, výsledek při čtení stavu; autor: „aby šel pak FTP modul
  testovat“). Zkušební server `tools/ftpsrv.py`.
- **Manažer** (2026-11-25): `CAP_FTP` (příznak UC 0200h); kořen ukáže `ftp:` za `cloud:`, když ho LISTVOL vrátí;
  chyby s předponou „FTP:“ a kódem 8 („the server refused the login.“); okno čekání s titulkem „FTP“; `fileman`
  kopíruje oběma směry, po stažení porovná velikost s výpisem, na MKDIR, UNLINK a RENAME na `ftp:` čeká (běží na
  pozadí). Od 2026-11-25 se před přepsáním souboru na serveru ptá (STAT na `ftp:`), po nahrání porovná velikost
  na serveru a F6 přesouvá mezi SD a `ftp:` kopií a smazáním zdroje ([fileman.md](fileman.md)). Test `run_ftp`
  (81 kontrol; `tools/ftpsrv.py --short` ukládá o bajt méně: rozbité nahrání).

### 4.5 Rozsahy kódů

- **90h–9Fh:** konfigurace a informace. MZPico používá 90h–9Ah (mk3b od fw 0.31 i LISTVOL 90h), UC 9Bh–9Fh
  (9Bh RESTART, 9Ch RKEY, 9Dh–9Fh volné).
- **A0h–AFh:** NET (A0h–A9h v MZPico i mk3b `main`).
- **B0h–BFh:** rezerva pro DPI/SAPI (návrh v DPI `unicard_mzpico.md`).
- **CAh–CEh:** OpenCPU (mk3b fw 0.36, §4.8).

## 5. Emulátor

- **Volby v sekci `[UNICARD]`** ve větvi `uc-api-rev2` (`..\mz800emu-fork`):
  - `fw_version` 1 = uc3, 0 = uc1;
  - **`uc3_version` `v0.26` (výchozí) nebo `v0.37` = uc3 jako firmware mk3b 0.37 s UC API rev 2**, jen MZ-800
    (do 2026-11-24 logická volba `api_rev2`; rozhodnutí v rozhodnuti.md).
- **Co emulátor v uc3 už dělá jako karta:** vyvoj.md, „Vlastní build“.
- **Rev 2 v emulátoru je celé** (INFO, chybové kódy, vysunutí, RTC, MOUNTS, COPY, GETCONFIG/SETCONFIG,
  RESTART, RKEY, OpenCPU). Síť jde přes sokety počítače: TCP a DNS, NET přes relay, `ftp:` (skutečné servery
  z `ftp.cfg`, nebo složka `MZ800EMU_UNICARD_FTP`), `cloud:` (stav 2026-12-01, fork `fcea29e`):
  - se složkou cloudu (`MZ800EMU_UNICARD_CLOUD`, `[UNICARD] cloud_dir`) ze složky: testy manažeru;
  - bez ní ze skutečného serveru jako karta: HTTP na api.mzpico.com, nebo `CLOUDHOST` v `/unicard/network.cfg`
    (jméno nebo IP, volitelně `:port`). Vypíná `[UNICARD] cloud_net = 0` nebo `MZ800EMU_UNICARD_CLOUD_NET=0`
    (`tools/emu/mzemu.py` to v testech dělá); STATUS `CLOUD` hlásí WAIT, pak OK nebo FAIL.

  Odchylky:
  - `STATUS` hlásí nastavené adresy a `LINK=1` (Ethernet karty emulátor nemá);
  - jednotky 5–7 (RAM disk, EMM, SASI) mají jen konfiguraci, zařízení za nimi emulátor nemá; QD (jednotka Q)
    jde podle `qd.cfg` jako na kartě;
  - INFO hlásí příznaky UC 03FFh i jako v0.37 (`ftp:` 0200h je až ve firmwaru 0.38; skutečná 0.37 dává 01FFh);
  - SEEK a dlouhé jméno ve FILINFO emulace uc3 dělá správně i bez rev 2.
- **Testy manažeru** poběží v obou osobnostech (fw 0.26 i rev 2).
