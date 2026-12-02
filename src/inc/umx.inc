; Interface of the modules of Unicard Manager 3.0 (docs/moduly.md). A module starts with
;
;           include "umx.inc"           ; (also includes hw.inc, keys.inc and api.inc)
;           org MOD_BASE
;           defb 'UMX', ABI             ; magic, ABI version
;           defb flags, menu, hotkey, 0 ; MF_*, MENU_*, upper case letter or 0
;           defw mod_end-MOD_BASE       ; size of the file
;           defw run_entry, file_entry  ; entries (0 = none)
;           defw caps                   ; capabilities of the card it needs (CAP_*, 0 = none)
;           defb 'Title'                ; 24 bytes with the 00h padding
;           defs MOD_BASE+MH_EXTS-$
;           defb 'TXT', 'CFG', 0, 0 ... ; 4 extensions of 3 characters (MF_FILE), 12 bytes; a 2-character one
;                                       ; ends with 00h: 'MD', 0
;           defb fkey, 'Label'          ; optional: a direct action on the F-key fkey (3, 4, 6-10; 0 none) with
;                                       ; its label on the menu line (at most 6 characters)
;           defs MOD_BASE+MH_START-$
;           defw start_entry            ; MF_START: called at the start of the manager, may use only C000h-FFFFh
;           defs MOD_BASE+MH_LEN-$
;
; and is built by pasmo --bin into NAME.umx (build.cmd). The entries are called with HL = full path of the
; selected entry of the browser, A = its type (FT_*), B = its flags (bit 0 directory); they return with RET.
; The module may use C000h-FFFFh (itself), the work area 6000h-7FFFh, and with MF_DIRAREA also 8000h-BFFFh.

        include "hw.inc"
        include "keys.inc"
        include "api.inc"

MOD_BASE    equ 0C000h
ABI         equ 1
UMX_FONT    equ 0800h           ; the core's font: 256 glyphs CP852 line-major (line k of the code c at UMX_FONT +
                                ; k * 256 + c; a byte a pixel line, bit 0 the left pixel); API_FONT takes 8 pages

MH_EXTS     equ 28h             ; header offsets
MH_FKEY     equ 34h             ; the F-key of a direct action (3, 4, 6-10; 0 none)
MH_FKLBL    equ 35h             ; its label (at most 6 characters, 00h-ended)
MH_START    equ 3Ch             ; the start entry (word; MF_START)
MH_LEN      equ 40h

MF_DIRAREA  equ 01h             ; flags: uses 8000h-BFFFh (the core reads the directory again afterwards)
MF_FILE     equ 02h             ; opens files with its extensions (CR in the browser: the file entry)
MF_VIEW     equ 04h             ; a viewer of its extensions: the module view (V, F3) hands their files to it
MF_START    equ 08h             ; its start entry (MH_START) is called at the start of the manager (the core's start
                                ; code lies in the work area then: only C000h-FFFFh, no drawing)

MENU_FILE   equ 0               ; the menu line (2026-11-25): F1 Help, F2 Apps, F3-F4 and F6-F10 the modules' F-keys,
MENU_APPS   equ 1               ; F5 Tools: the modules of File, Disk and Setup (by these groups)
MENU_DISK   equ 2
MENU_SETUP  equ 3
MENU_HELP   equ 4
MENU_NONE   equ 0FFh

VA_BEST     equ 0               ; the argument of a viewer (CI_NEXT + 1): the best view of the file
VA_TEXT     equ 1               ; as text
VA_HEX      equ 2               ; as hex
VA_OPEN     equ 80h             ; CR in the browser (open: a program file may run)
VA_TYPE     equ 40h             ; 40h + FT_*: the file handed on is another one than the browser's entry (pathbuf
                                ; changed), this is its type (newimg: the new image to the module mounts)

A_NORM      equ 0               ; attributes (API_ATTR)
A_BAR       equ 1
A_HI        equ 2
A_REV       equ 3
A_RED       equ 4
A_EDIT      equ 5
A_XRED      equ 6               ; red over what is there (mono: OR): a cross over a pictogram
A_XCLR      equ 7               ; clears what is under the set pixels

FT_OTHER    equ 0               ; types of the selected entry (A at the entry)
FT_RUN      equ 1
FT_DSK      equ 2
FT_QD       equ 3
FT_RAM      equ 4
FT_EMM      equ 5
FT_SASI     equ 6
FT_WAV      equ 7
FT_TEXT     equ 8

CAP_INFO    equ 0001h           ; capabilities of the card (core information block +5)
CAP_REV2    equ 0002h
CAP_NET     equ 0004h
CAP_WIFI    equ 0008h
CAP_MZPICO  equ 0010h
CAP_CLOUD   equ 0020h           ; the volume cloud: (docs/api.md 4.6)
CAP_RKEY    equ 0040h           ; remote keys (docs/api.md 4.9): API_GETKEY gives them too
CAP_FTP     equ 0080h           ; the volume ftp: (docs/api.md 4.10, the mk3b firmware 0.38)

W_ROW       equ 0               ; window descriptor (8 bytes, API_WIN_OPEN with IX)
W_COL       equ 1
W_H         equ 2
W_W         equ 3
W_TITLE     equ 4
W_DRAW      equ 6

CI_ABI      equ 0               ; core information block (API_INFO: HL)
CI_VERSION  equ 1               ; major, minor
CI_REVD     equ 3               ; pointers:
CI_CAPS     equ 5
CI_COLOR    equ 7
CI_CURPATH  equ 9
CI_PATHBUF  equ 11
CI_WORK     equ 13
CI_DIRAREA  equ 15
CI_TIME     equ 17
CI_BRCUR    equ 19              ; the browser's cursor (word; MF_DIRAREA: may be set with CI_CURPATH)
CI_FOLD     equ 21              ; fold_tab: a character without case and diacritics (256 bytes)
CI_FRAMES   equ 23              ; frames counted (word, 50 a second)
CI_UCINFO   equ 27              ; INFO 95h of the card (16 bytes; byte 8: the UC flags)
CI_MODCNT   equ 29              ; the modules found (a byte)
CI_MODTAB   equ 31              ; their records, MR_SIZE bytes each:
MR_SIZE     equ 52
MR_FLAGS    equ 13              ;   MF_*
MR_MENU     equ 14
MR_KEY      equ 15              ;   the key (a letter, 04h CTRL+D or 0)
MR_TITLE    equ 16              ;   the title (00h-ended)
MR_EXTS     equ 37              ;   the extensions (4 x 3)
CI_KBDTEXT  equ 33              ; byte: 1 = text is typed (SHIFT + letter a capital; API_INPUT sets it itself)
CI_MEMEXT   equ 35              ; byte: MemExt found at start: 0 none, 1 PEHU (Peroutka-Hucik), 2 Luftner
CI_APP      equ 37              ; byte: F2 Apps, the application to run + 1 (the module mounts; it clears it)
CI_NEXT     equ 39              ; 2 bytes: +0 a module to hand the entry to (its number in CI_MODTAB + 1; 0 none):
                                ; after this one returns the core calls its file entry with the same pathbuf (the
                                ; module may change it), without the browser between; +1 the argument for a
                                ; viewer (VA_*), set by the core before a call (0, CR: VA_OPEN) or by the module
CI_MODCR    equ 25              ; byte (MF_DIRAREA): 1 = afterwards CR on the entry; a module's key (upper case):
                                ; that module on the entry, then this one again
