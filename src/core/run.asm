; Running a program (MZF, MZT, M12: a 128-byte header and one body), as Unicard Manager V2.11b
; (..\unimanager\mzfloader.asm, sharp_init.asm), rewritten:
;   1. confirmation (Y / N, J = Japanese character set when /unicard/umgr/fonts/japan.cgf exists);
;   2. CHDIR to the directory of the program (it finds its files on the card), OPEN, the header checked (size,
;      type) - up to here an error returns to the browser;
;   3. MZ-700 mode, "LOADING name" in the top left corner (as the monitor), the character set into the CG-RAM (C000h, from the CG-ROM or the font file),
;      stage 2 copied to 1007h, the header to 10F0h (the monitor's tape header);
;   4. stage 2 reads the body to 1200h (up to FFFFh: the RAM under the VRAM and the ROM is mapped), closes the
;      file, flashes the border, initialises the machine through the ROM like the IPL, BC' = 0300h (BASIC
;      thinks it was loaded from QD) and jumps to rGOPGM (ECFCh), which moves the body to its load address
;      and starts it.
; After step 3 the manager's memory is gone: the stack and the header go to the work area first (0000h-0FFFh
; turns into ROM).

RUN_FONT    equ WORK_AREA       ; 4096 bytes of the character set read from the SD card
RUN_HDR     equ WORK_AREA+1000h ; the header (128 bytes)
RUN_FLAG    equ WORK_AREA+1080h ; copy of run_jfont (the variables at 0100h are under the ROM after OUT (E4h))
RUN_STACK   equ WORK_AREA+1F00h
ST2_ADDR    equ 1007h           ; stage 2 runs here (as V2.11b)
HDR_ADDR    equ 10F0h           ; monitor tape header
BODY_ADDR   equ 1200h
BODY_MAX    equ 0EE00h          ; 1200h-FFFFh

; ---- run_file: run the program of the entry HL ----
run_file:
        call run_off_clear
        ld de,6
        add hl,de
        push hl                 ; name
        call br_full_path       ; pathbuf = the program
        pop hl
        jp c,be_long
        ld (run_name),hl
        call font_exists        ; run_jfont = 1 when the Japanese font is there
        ld hl,(run_name)        ; "Run NAME?"
        ld de,txtbuf
        push de
        ld hl,s_run1
        call str_copy
        ld hl,(run_name)
        ld b,40                 ; at most 40 characters of the name (the entry is in DIR_AREA: copy it now)
rf_name:
        ld a,(hl)
        or a
        jr z,rf_name_end
        ld (de),a
        inc hl
        inc de
        djnz rf_name
rf_name_end:
        ld a,'?'
        ld (de),a
        inc de
        xor a
        ld (de),a
        pop hl
        ld de,s_run_yn
        ld a,(run_jfont)
        or a
        jr z,rf_ask
        ld de,s_run_ynj
rf_ask:
        call dlg_open
        call dlg_choose         ; (the buttons marked: arrows, CR, a joystick)
        cp 'Y'
        jr z,rf_yes
        cp 'J'
        jr nz,rf_no
        ld a,2                  ; Japanese (its button only with the font)
        jr rf_go
rf_no:
        jp win_close
rf_yes:
        xor a                   ; the machine's character set
        ld (run_jfont),a
rf_go:
        ld (run_jfont),a        ; 0 = CG-ROM, 2 = the font file
        call win_close
rf_load:                        ; --- the font file into the work area (one file at a time: before the program is opened)
        call run_last
        ld a,(run_jfont)
        or a
        jr z,rf_chdir
        ld a,UC_OPEN
        out (UC_CMD),a
        ld a,FA_READ
        out (UC_DATA),a
        ld hl,s_jfont
        call uc_send_str
        call uc_status4
        and 88h
        cp 08h
        jp nz,rf_err_font
        ld hl,RUN_FONT
        ld bc,4096              ; 256 x 16 bytes, a byte every 42 T (INIR: the card's VGA waves)
        call api_file_read
        ld a,UC_CLOSE
        out (UC_CMD),a
rf_chdir:                       ; the program's directory becomes the card's current one (it finds its files): pathbuf
        ld hl,pathbuf           ; up to its last '/', as cur_path ("/" and "cloud:/" with it)
        call path_name
        dec hl                  ; the '/'
        dec hl
        ld a,(hl)
        inc hl
        cp ':'
        jr z,rfc_slash
        ld de,pathbuf+1
        or a
        sbc hl,de
        add hl,de
        jr nc,rfc_cut
rfc_slash:
        inc hl
rfc_cut:
        ld c,(hl)
        ld (hl),0
        push hl
        push bc
        ld a,UC_CHDIR
        out (UC_CMD),a
        ld hl,pathbuf
        call uc_send_str
        pop bc
        pop hl
        ld (hl),c
        ld a,UC_OPEN
        out (UC_CMD),a
        ld a,FA_READ
        out (UC_DATA),a
        ld hl,pathbuf
        call uc_send_str
        call uc_status4
        bit UCS_BUSY,a          ; the cloud: the card downloads first
        jr z,rf_opened
        ld hl,pathbuf
        call path_name
        ex de,hl
        ld hl,s_bg_get
        call bg_wait
        ret c                   ; ESC: the card has stopped
rf_opened:
        and 88h                 ; error clear, file open for reading
        cp 08h
        jp nz,rf_err_open
        call rf_skip            ; to the record (an inner one of an MZT: API_RUN_AT)
        ld hl,RUN_HDR
        ld bc,128*256+UC_DATA
        inir
        ld hl,(RUN_HDR+12h)     ; size
        ld a,h
        or l
        jp z,rf_err_empty
        ld de,BODY_MAX+1
        or a
        sbc hl,de
        jp nc,rf_err_big
        ld a,(RUN_HDR)          ; type 01h = machine code; anything else: ask
        cp 1
        jp z,run_go
        ld de,txtbuf
        ld hl,s_type1
        call str_copy
        ld a,(RUN_HDR)
        call fmt_hex2
        ld hl,s_type2
        call str_copy
        ld hl,txtbuf
        call dlg_yesno
        jp nc,run_go
        ld a,UC_CLOSE
        out (UC_CMD),a
        ret

; ---- api_run_path (API_RUN): the program HL (full path) without asking, A = 0 the machine's character set, 2 the
;      Japanese font (the module mounts: F2 Apps). api_run_at (API_RUN_AT): the record at the offset (DE: 4 bytes) of
;      the file (run_at_path; the module prog: an inner one of an MZT). Back only after an error, shown ----
run_at_path:
        push af
        push hl
        ex de,hl
        ld de,run_off
        ld bc,4
        ldir
        pop hl
        pop af
        jr arp_go
api_run_path:
        call run_off_clear
arp_go:
        ld (run_jfont),a
        ld de,pathbuf
        call str_copy
        jp rf_load

; run_last: pathbuf into /unicard/umgr/last.cfg (the module fav takes it among the recently run programs at the next
; start of the manager; the author 2026-11-25); before the program is opened (one file at a time), errors ignored
run_last:
        ld hl,s_last
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call api_file_open
        ret c
        ld hl,pathbuf
        call str_len            ; B = its length
        ld c,b
        ld b,0
        call api_file_write
        jp api_file_close

; run_off_clear: the first record of the file. Keeps AF, HL
run_off_clear:
        ld de,0
        ld (run_off),de
        ld (run_off+2),de
        ret

; rf_skip: the open file to run_off: SEEK with the UC API rev 2, else read and dropped (the firmware 0.26 does not
; move the data by SEEK, docs/api.md Q1)
rf_skip:
        ld hl,(run_off)
        ld de,(run_off+2)
        ld a,h
        or l
        or d
        or e
        ret z
        ld a,(uc_caps)
        and CAP_REV2
        jr z,rs_read
        ld a,UC_SEEK            ; from the start
        out (UC_CMD),a
        xor a
        out (UC_DATA),a
        ld hl,run_off
        ld bc,4*256+UC_DATA
        otir
        ret
rs_read:                        ; DEHL bytes: 128 at a time into the header's place (read again after)
        ld a,d
        or e
        jr nz,rs_128
        ld a,h
        or a
        jr nz,rs_128
        ld a,l
        or a
        ret z
        cp 128
        jr c,rs_n
rs_128:
        ld a,128
rs_n:
        push de
        push hl
        ld c,a
        ld b,0
        push bc
        ld hl,RUN_HDR
        call api_file_read
        pop bc
        pop hl
        pop de
        or a
        sbc hl,bc
        jr nc,rs_read
        dec de
        jr rs_read

; ---- run_go: point of no return ----
run_go:
        di
        ld a,(run_jfont)        ; nothing below 1000h may be read from here on
        ld (RUN_FLAG),a
        ld sp,RUN_STACK
        ld a,DMD_700            ; MZ-700 mode
        out (P_DMD),a
        nop                     ; (as V2.11b after the mode change)
        ld a,PL_I               ; WF, RF 01h before any write to the VRAM: the MZ-700 mode writes through WF (SM800:
        out (P_WF),a            ; 01h for the MZ-700 mode). The manager may leave WF in XOR (the bar): the screen
        out (P_RF),a            ; would keep the old picture under LOADING (seen on a real MZ-800, 2026-11-12)
        out (P_BANK4),a         ; ROM, VRAM D000h
        in a,(P_BANK1)          ; CG-ROM and CG-RAM unmapped
        ld hl,0D000h            ; characters 0, attributes 71h (white on blue)
        ld de,0D001h
        ld bc,0800h
        ld (hl),0
        ldir
        ld bc,07FFh
        ld (hl),71h
        ldir
        ld hl,s_loading         ; "LOADING " and the program's name from the header in the top left corner, as the
        ld de,0D000h            ; monitor writes them loading from a tape (display codes)
        ld bc,S_LOADING_LEN
        ldir
        ld hl,RUN_HDR+1         ; the name up to its 0Dh (or 00h), at most 17 characters
        ld b,17
rg_name:
        ld a,(hl)               ; Sharp ASCII: 20h-7Eh as ASCII, the small letters 90h-C0h through rg_sharp, then
        inc hl                  ; the ASCII -> display code table; others '?'
        cp 0Dh
        jr z,rg_noname
        or a
        jr z,rg_noname
        cp 90h
        jr c,rg_ascii
        cp 0C1h
        jr nc,rg_ascii
        push hl
        sub 90h
        ld l,a
        ld h,0
        push de
        ld de,rg_sharp
        add hl,de
        pop de
        ld a,(hl)
        pop hl
rg_ascii:
        sub 20h
        cp 7Fh-20h
        jr c,rg_dc
        ld a,'?'-20h
rg_dc:
        push hl
        ld l,a
        ld h,0
        push de
        ld de,asc2dc
        add hl,de
        pop de
        ld a,(hl)
        pop hl
        ld (de),a
        inc de
        djnz rg_name
rg_noname:
        ld a,07h                ; PIO interrupts off
        out (P_PIO_CA),a
        out (P_PIO_CA+1),a
        in a,(P_BANK0)          ; CG-ROM at 1000h, CG-RAM at C000h (WF, RF set above)
        ld hl,CGROM
        ld a,(RUN_FLAG)
        or a
        jr z,rg_cg
        ld hl,RUN_FONT
rg_cg:
        ld de,0C000h
        ld bc,1000h
        ldir
        in a,(P_BANK1)
        xor a                   ; floppy motor off
        out (0DCh),a
        out (P_BANK4),a         ; stage 2: ROM, VRAM; then the RAM at D000h-FFFFh for the body
        in a,(P_BANK1)
        out (P_BANK1),a
        ld hl,stage2
        ld de,ST2_ADDR
        ld bc,stage2_end-stage2
        ldir
        ld hl,RUN_HDR
        ld de,HDR_ADDR
        ld bc,128
        ldir
        ld sp,HDR_ADDR
        jp ST2_ADDR

rg_sharp:                       ; Sharp ASCII 90h-C0h as ASCII (the small letters; as the modules view, mzfinfo)
        defb '_ e ~ tgh bxdrpcqazwsui  kfv   jn  m   ol    y{ |'
s_loading:
        defb 0Ch, 0Fh, 01h, 04h, 09h, 0Eh, 07h, 00h     ; "LOADING " in display codes (as the monitor's message)
S_LOADING_LEN equ $-s_loading

; ---- stage 2: copied to 1007h, position independent (relative jumps only) ----
stage2:
        ld hl,BODY_ADDR
        ld de,(HDR_ADDR+12h)    ; size
        ld c,UC_DATA
st2_read:
        ini
        dec de
        ld a,d
        or e
        jr nz,st2_read
        ld a,UC_CLOSE
        out (UC_CMD),a
        ld de,4000h             ; stripes on the border (V2.11b: "never enough of them")
        ld bc,SR_BCOL*256+P_SCROLL
st2_border:
        out (c),l
        inc l
        dec de
        ld a,e
        or d
        jr nz,st2_border
        xor a
        out (c),a
        out (P_BANK4),a         ; ROM, VRAM
        in a,(P_BANK1)
        xor a
        ld (0E008h),a           ; music off
        call 073Eh              ; 8255, 8253 interrupt
        xor a                   ; time in the 8253: AM, 0 s
        ld (1170h),a
        ld de,0
        call 0308h
        ld bc,04FCh             ; PIO: data of the ROM
        ld hl,0EE9Ah
        otir
        ld bc,04FDh
        otir
        ld a,01h                ; SIO B (QD)
        out (0F7h),a
        xor a
        out (0F7h),a
        ld b,4                  ; PSG silent
        ld a,9Fh
st2_psg:
        out (P_PSG),a
        add a,20h
        djnz st2_psg
        ld a,01h                ; 8255 port C bits
        ld (0E003h),a
        ld a,05h
        ld (0E003h),a
        ld a,16h                ; CLS
        call 0012h
        ld a,71h                ; attributes white on blue
        ld hl,0D800h
        call 09D5h
        ld hl,03D8h             ; interrupt vector of the monitor
        ld a,0C3h
        ld (1038h),a
        ld (1039h),hl
        ld a,4                  ; normal tempo (TEMPW, as the monitor's start): the beep's notes last tempo x their
        ld (119Eh),a            ; length, and 119Eh holds what the manager left there (its directory index: 0 = a
                                ; beep of seconds on a blue screen, seen on real MZ-800s with mk3b and mk4)
        call 02BEh              ; music stop
        call 0009h              ; CR when not at the line start
        call 0577h              ; beep
        ld a,1                  ; no beep on every key
        ld (119Dh),a
        ld bc,0300h             ; BC' = 0300h: "loaded from QD" for BASIC
        exx
        ld hl,HDR_ADDR+12h      ; header SIZE: rGOPGM moves the body and starts it
        jp 0ECFCh
stage2_end:

; ---- font_exists: run_jfont = 1 when the Japanese font file is on the card (STAT) ----
font_exists:
        xor a
        ld (run_jfont),a
        ld a,UC_STAT
        out (UC_CMD),a
        ld hl,s_jfont
        call uc_send_str
        call uc_status4
        and 82h
        cp 02h
        ret nz
        ld hl,stat_buf          ; (the STAT data are not needed; read them away)
        ld bc,55*256+UC_DATA
        inir
        xor a
        ld (br_stat_ok),a       ; stat_buf no longer of the selected entry
        inc a
        ld (run_jfont),a
        ret

rf_err_font:
        ld hl,s_err_font
        jr rf_err
rf_err_open:
        ld hl,pathbuf           ; the cloud: the reason
        call path_cloud
        jp z,cloud_err_msg
        ld hl,s_err_open
        jr rf_err
rf_err_empty:
        ld hl,s_err_empty
        jr rf_err
rf_err_big:
        ld hl,s_err_big
rf_err:
        push hl
        ld a,UC_CLOSE
        out (UC_CMD),a
        pop hl
        jp dlg_msg

s_run1:
        defb 'Run ', 0
s_run_yn:
        defb '[Y]es   [N]o', 0
s_run_ynj:
        defb '[Y]es   [N]o   [J]apanese characters', 0
s_jfont:
        defb '/unicard/umgr/fonts/japan.cgf', 0
s_last:
        defb '/unicard/umgr/last.cfg', 0
s_type1:
        defb 'Not a machine code program (type ', 0
s_type2:
        defb 'h).', 0Dh, 'Run it anyway?', 0
s_err_font:
        defb 'Cannot read the Japanese font.', 0
s_err_open:
        defb 'Cannot open the file.', 0
s_err_empty:
        defb 'The program is empty (size 0).', 0
s_err_big:
        defb 'The program is too big (over 59 KB).', 0

; ASCII 20h-7Eh -> MZ display code (Lamac's CP/M v1.4 BIOS table, the same in V2.11b asc2cg)
asc2dc:
        defb 00h, 61h, 62h, 63h, 64h, 65h, 66h, 67h, 68h, 69h, 6Bh, 6Ah, 2Fh, 2Ah, 2Eh, 2Dh    ; 20h  !"#$%&'()*+,-./
        defb 20h, 21h, 22h, 23h, 24h, 25h, 26h, 27h, 28h, 29h, 4Fh, 2Ch, 51h, 2Bh, 57h, 49h    ; 30h 0-9 :;<=>?
        defb 55h, 01h, 02h, 03h, 04h, 05h, 06h, 07h, 08h, 09h, 0Ah, 0Bh, 0Ch, 0Dh, 0Eh, 0Fh    ; 40h @A-O
        defb 10h, 11h, 12h, 13h, 14h, 15h, 16h, 17h, 18h, 19h, 1Ah, 52h, 59h, 54h, 0BEh, 0BFh  ; 50h P-Z [\]^_
        defb 0A4h, 81h, 82h, 83h, 84h, 85h, 86h, 87h, 88h, 89h, 8Ah, 8Bh, 8Ch, 8Dh, 8Eh, 8Fh  ; 60h `a-o
        defb 90h, 91h, 92h, 93h, 94h, 95h, 96h, 97h, 98h, 99h, 9Ah, 0BCh, 80h, 40h, 0A5h        ; 70h p-z {|}~
