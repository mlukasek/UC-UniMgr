; Core API for the modules (docs/moduly.md): a table of jumps at 2020h. Entries are only ever added at the end
; (tools/genapi.py checks the order against data/api_abi.txt and writes build/gen/api.inc for the modules).
; Register conventions are those of the routines; the comment of every entry says what it takes and keeps.

ABI_VERSION equ 1

api_table:
api_getkey:     jp ui_getkey            ; wait for a key (clock, effects meanwhile). Out: A, CF = special (K_*)
api_cls:        jp scr_cls              ; clear the screen, cursor home
api_goto:       jp scr_goto             ; cursor to row D, column E
api_putc:       jp scr_putc             ; character A at the cursor. Keeps BC, DE, HL
api_puts:       jp scr_puts             ; string HL (00h) to the row end. Out: HL past it. Keeps BC, DE
api_putsn:      jp scr_putsn            ; B characters from HL, padded with spaces. Keeps BC, DE, HL
api_spaces:     jp scr_spaces           ; B spaces. Keeps BC, DE, HL
api_attr:       jp api_set_attr         ; attribute A (0 normal, 1 bar, 2 highlight, 3 reverse, 4 red, 5 edited field)
api_size:       jp api_scr_size         ; Out: D = rows, E = columns
api_win_open:   jp win_open             ; open the window IX (8-byte descriptor). CF = 1: too many
api_win_close:  jp win_close            ; close the top window, repaint below
api_win_goto:   jp win_goto             ; cursor to row D, column E inside the window IX
api_msg:        jp dlg_msg              ; message HL (lines ended by 0Dh), waits for a key. Out: A, CF
api_yesno:      jp dlg_yesno            ; question HL. Out: CF = 0 yes, CF = 1 no
api_input:      jp ui_input             ; edit string HL (room B) at row D, column E, C wide. CF = 1: ESC
api_dec16:      jp fmt_dec16            ; HL in decimal to (DE), DE past it. Keeps BC
api_dec32:      jp fmt_dec32            ; the 32-bit number at (HL) in decimal to (DE). Keeps BC
api_hex2:       jp fmt_hex2             ; A as 2 hex digits to (DE). Keeps BC, HL
api_strcpy:     jp str_copy             ; HL -> DE with the 00h, DE on the 00h. Keeps BC
api_strlen:     jp str_len              ; B = length of HL. Keeps DE, HL
api_uc_status:  jp uc_status4           ; STSR + 4 status bytes. Out: A = byte 0. Keeps BC, DE, HL
api_uc_sendstr: jp uc_send_str          ; string HL and 0Dh to the data port. Out: HL past the 00h
api_fopen:      jp api_file_open        ; open the file HL with mode A (FA_*). Out: CF = 1 error
api_fread:      jp api_file_read        ; read BC bytes to HL (past the end: 00h). Out: HL past them
api_fwrite:     jp api_file_write       ; write BC bytes from HL. Out: CF = 1 error
api_fclose:     jp api_file_close       ; close the file (written data to the card). Out: CF = 1 error
api_fsize:      jp api_file_size        ; size of the open file to (HL), 4 bytes
api_info:       jp api_get_info         ; Out: HL = the core information block (docs/moduly.md)
api_repaint:    jp win_repaint          ; repaint: ui_base and the open windows
api_base:       jp api_set_base         ; HL = routine repainting the module's screen (0 = blank screen)
api_frame:      jp frame_wait           ; wait for the next frame
api_dlg_open:   jp dlg_open             ; open a dialog: text HL, bottom line DE (0 = none); close: api_win_close
api_mount:      jp api_mount_path       ; mount the image HL to unit A. Out: CF = 1 error
api_scroll_area: jp scr_scroll_area     ; rows D..E (E > D): HW scroll area, offset 0 (API_CLS ends it). Keeps BC, DE, HL
api_scroll:     jp scr_scroll           ; A = 1: the area one row up, FFh: one row down (waits for VBLN). Keeps BC, DE, HL
api_clock:      jp clock_draw           ; the clock again at row 0, columns 72-79 (after drawing row 0). Keeps the cursor, attribute
api_key:        jp ui_key               ; one frame, the key if pressed: Z = none, else A, CF = special (K_*). No clock
api_invert:     jp scr_invert           ; B cells from row D, column E inverted (a bar on or off, no text drawn). Keeps BC, DE, HL
api_dir_load:   jp api_load_dir         ; HL = path: read and sort it into DIR_AREA (MF_DIRAREA; it becomes cur_path). Out: CF = 1 error or ESC, HL = entries, DE = their index
api_break:      jp api_break_now        ; NZ: BREAK (ESC) held now (the matrix read at once, no frame: long work). Keeps BC, DE, HL
api_card_text:  jp ui_card_text         ; the card as in the header ("Unicard fw 0.31 (UC API rev 2)") to (DE), DE on its 00h
api_key_now:    jp api_key_scan         ; the key if pressed, no frame waited (a data stream): Z = none, else A, CF = special
api_key_latch:  jp api_latch            ; inside a long work: a key gone down is kept for API_KEY(_NOW). Keeps BC, DE, HL
api_run:        jp api_run_path         ; run the program HL (MZF, full path) without asking, A = 0 the machine's characters, 2 the Japanese font. Returns only after an error (shown)
api_pbar:       jp scr_pbar             ; a progress bar of B cells (8-80) at the cursor, A percent (0-100) in its middle, the done part inverse to the pixel. Keeps IX
api_div8:       jp div8                 ; HL = HL / C (C 1-255), A = the remainder. Keeps DE
api_run_at:     jp run_at_path          ; run the program HL (full path) from the record at the offset (DE: 4 bytes) without asking, A = 0 / 2 as API_RUN (an inner record of an MZT). Returns only after an error (shown)
api_font:       jp api_set_font         ; the font of the next texts: HL = its 8 pages (one byte each: the high byte of the 256 bytes of a pixel line, line-major as UMX_FONT); 0 the core's. The core sets 0 again when the module returns
api_cgrom:      jp api_copy_cgrom       ; a copy of the machine's CG-ROM (4 KB: 2 sets of 256 glyphs by display code, 8 B each, a byte a pixel line, bit 0 the left pixel) to DE (not in 1000h-1FFFh or 8000h-BFFFh)
api_choose:     jp dlg_choose           ; after API_DLG_OPEN with a bottom line of buttons "[x]...": the first marked, the arrows (a joystick) mark another, CR takes it, a letter its button. Out: A = the letter (upper case) or 1Bh (ESC). Uses IX
api_table_end:

; ---- helpers behind the table ----
api_key_scan:
        call kbd_scan
        jp kbd_poll

api_latch:
        push bc
        push de
        push hl
        call kbd_latch
        pop hl
        pop de
        pop bc
        ret

api_break_now:
        ld a,0F8h               ; column 8 (the joystick strobes off), BREAK is bit 7
        out (P_KBD_PA),a
        in a,(P_KBD_PB)
        cpl
        and 80h
        ret nz
        push bc                 ; fire 2 of a joystick is ESC too
        ld a,0CFh               ; (both strobes low)
        out (P_KBD_PA),a
        in a,(P_JOY1)
        ld b,a
        in a,(P_JOY2)
        and b
        cpl
        and 20h
        ld a,0F0h
        out (P_KBD_PA),a
        pop bc
        ret

api_load_dir:
        ld de,cur_path
        call str_copy
        call dir_load
        ld hl,(dir_count)
        ld de,DIR_INDEX
        ret

api_set_attr:
        ld (scr_attr),a
        ret

api_set_font:
        ld (scr_fontp),hl
        ret

api_copy_cgrom:                 ; (only the core maps memory: the module viewer's fonts of Sharp ASCII)
        in a,(P_BANK0)          ; CG-ROM at 1000h (and VRAM at 8000h)
        ld hl,CGROM
        ld bc,1000h
        ldir
        out (P_BANK0),a         ; CG-ROM off (RAM at 1000h), then the VRAM off (as font_build)
        jp vram_off

api_scr_size:
        ld de,ROWS*256+COLS
        ret

api_set_base:
        ld a,h
        or l
        jr nz,asb_set
        ld hl,mod_blank
asb_set:
        ld (ui_base),hl
        ret

api_file_open:
        push af
        ld a,UC_OPEN
        out (UC_CMD),a
        pop af
        out (UC_DATA),a
        push hl
        call uc_send_str
        pop hl
        call bg_volume
        call uc_status4
        bit UCS_BUSY,a          ; the cloud, ftp: the card downloads first
        jr z,afo_now
        call path_name
        ex de,hl
        ld hl,s_bg_get
        call bg_wait
        ret c                   ; ESC
afo_now:
        and 80h
        ret z                   ; CF = 0 (AND clears it)
        scf
        ret

; api_file_read: the rest (C) first, then B parts of 256, a byte every 42 T (uc_inis). INIR (21 T, 2026-11-13 to -16)
; made the card's VGA wave and its network slow (2026-11-16, docs/hw-otazky.md 40: 42 T clean, 34 T snow on
; some characters, 26 T waves)
api_file_read:
        ld a,b
        or c
        ret z
        push de
        ld d,b
        ld b,c
        ld c,UC_DATA
        ld a,b
        or a
        call nz,uc_inis
        ld a,d
        or a
        jr z,afr_end
afr_part:
        call uc_inis            ; (B = 0: 256)
        dec d
        jr nz,afr_part
afr_end:
        pop de
        ret

; ---- uc_inis: B bytes (0 = 256) from the port C to HL, a byte every 42 T (INI, 4 NOPs, JP NZ): as fast as the card's
;      VGA stays clean (above). Out: B = 0, HL past them ----
uc_inis:
        ini                     ; 16
        nop                     ; 4 x 4
        nop
        nop
        nop
        jp nz,uc_inis           ; 10
        ret

api_file_write:
        ld a,b
        or c
        jr z,afw_status
        push de
        ld e,c
        ld d,b
        ld c,UC_DATA
afw_loop:
        outi
        dec de
        ld a,d
        or e
        jr nz,afw_loop
        pop de
afw_status:
        call uc_status4
        rlca
        ret

api_file_close:
        ld a,UC_CLOSE
        out (UC_CMD),a
        call uc_status4
        rlca
        ret

api_file_size:
        ld a,UC_SIZE
        out (UC_CMD),a
        ld bc,4*256+UC_DATA
        inir
        ret

api_get_info:
        ld hl,core_info
        ret

api_mount_path:
        ld (mnt_unit),a
        ld de,pathbuf
        call str_copy
        ld a,UC_MOUNT
        out (UC_CMD),a
        ld a,(mnt_unit)
        out (UC_DATA),a
        ld hl,pathbuf
        call uc_send_str
        call uc_status4
        rlca
        ret

; ---- core information block (pointers stay valid for the ABI version) ----
core_info:
        defb ABI_VERSION        ; +0 ABI
        defb 3, 0               ; +1 version 3.0
        defw uc_revd            ; +3 REVD (4 bytes)
        defw uc_caps            ; +5 capabilities (2 bytes)
        defw scr_color          ; +7 0 = mono, 1 = colour
        defw cur_path           ; +9 current directory
        defw pathbuf            ; +11 full path of the selected entry (set before a module is called)
        defw WORK_AREA          ; +13 work area of the modules (8 KB)
        defw DIR_AREA           ; +15 directory area (16 KB, only with MF_DIRAREA; the core reloads it)
        defw clk_new            ; +17 time read from the card (hours, minutes, seconds)
        defw br_cur             ; +19 the browser's cursor (an MF_DIRAREA module may set it and cur_path)
        defw fold_tab           ; +21 the characters without case and diacritics (256 bytes: find by letters)
        defw frame_cnt          ; +23 frames counted (50 a second, 2 bytes)
        defw mod_cr             ; +25 an MF_DIRAREA module sets it: 1 CR on the entry afterwards, a key: that module on it and then this one again
        defw uc_info            ; +27 INFO 95h of the card (16 bytes, zero without it)
        defw mod_count          ; +29 the modules found (a byte)
        defw mod_table          ; +31 their records (MOD_REC bytes each: MR_* in src/inc/umx.inc)
        defw kbd_text           ; +33 1: text is typed (SHIFT + letter a capital, not a command); the core clears it after a module
        defw memext             ; +35 MemExt: 0 none, 1 PEHU (Peroutka-Hucik), 2 Luftner (a byte)
        defw app_sel            ; +37 F2 Apps: the application chosen + 1 for the module mounts (it clears it)
        defw next_mod           ; +39 2 bytes: a module (number + 1) to hand the entry to after this one, the
                                ;     argument of a viewer (VA_*: the core sets it before a call)
