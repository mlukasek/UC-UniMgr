; File browser: the directory cur_path in two columns of LIST_ROWS rows (PAGE entries a page), as Unicard Manager
; V2.11b. Keys: cursor keys (LEFT / RIGHT jump to the other column), SHIFT+UP / DOWN a page, SHIFT+DEL or
; SHIFT+LEFT first, SHIFT+RIGHT last, CR enter a directory, DEL = back to the parent directory, R reboot.
; Date and attributes of the selected entry come from STAT a moment after the cursor stops (br_idle).

PAGE        equ 2*LIST_ROWS
COL_W       equ 40
NAME_W      equ 30
INFO_DELAY  equ 8               ; frames from the last cursor move to the STAT
DET_DATE    equ 43              ; row 23: the column of the MZ type and the date (the name before them)
BL2_TRUNC   equ 24              ; row 22: the column of the warning of a cut directory
BL2_PAGE    equ 56              ; of the page number
PATH_MAX    equ 250

; ---- br_start: the browser as the main screen, in the root directory ----
br_start:
        ld hl,cur_path
        ld (hl),'/'
        inc hl
        ld (hl),0
        xor a
        ld (br_find),a
        ld hl,br_repaint
        ld (ui_base),hl
        ld hl,br_key
        ld (ui_keyh),hl
        ld hl,br_idle
        ld (ui_idle),hl
        ld a,1
        ld (br_ready),a
        call br_load
        jp br_repaint

; ---- br_resume: the browser again as the main screen, the directory and the cursor as they were (after a module
;      or the diagnostic screen); br_start when it never ran (the diagnostic screen at start) ----
br_resume:
        ld a,(br_ready)
        or a
        jr z,br_start
        call br_handlers
        jp br_repaint

; br_handlers: the browser's base screen, keys and idle task (nothing drawn)
br_handlers:
        ld hl,br_repaint
        ld (ui_base),hl
        ld hl,br_key
        ld (ui_keyh),hl
        ld hl,br_idle
        ld (ui_idle),hl
        ret

; ---- br_repaint_rows: rows D..E of the browser again after a window over them closed: those rows cleared, then
;      what lies in them drawn (the header, the slots of those rows, rows 22-24, the logos). All while the effects
;      still run ----
br_repaint_rows:
        ld a,(fx_state)
        or a
        jp nz,br_repaint
        ld (brr_rows),de
        call scr_clear_rows
        ld de,(brr_rows)
        ld a,d
        cp LIST_ROW
        jr nc,brr_list
        ld a,(fx_shown)         ; rows 0-3: the MZ-800 logo, the header
        or a
        jr z,brr_head
        xor a
        call logo_draw
brr_head:
        call ui_header
brr_list:
        ld de,(brr_rows)        ; the slots of rows max(D, 4) .. min(E, 21), both columns
        ld a,d
        cp LIST_ROW
        jr nc,brr_l1
        ld a,LIST_ROW
brr_l1:
        ld d,a
brr_slot:
        ld a,d
        cp LIST_ROW+LIST_ROWS
        jr nc,brr_bar
        cp e
        jr z,brr_one
        jr nc,brr_bar
brr_one:
        push de
        sub LIST_ROW
        push af
        call brr_redraw_slot
        pop af
        add a,LIST_ROWS
        call brr_redraw_slot
        pop de
        inc d
        jr brr_slot
brr_bar:
        ld a,(br_bar)           ; the bar again when its slot was drawn
        inc a
        call z,br_bar_cur
        ld de,(brr_rows)
        ld a,e
        cp LIST_ROW+LIST_ROWS-1 ; above row 21: done (rows 21-24 hold the Sharp logo)
        ret c
        ld a,LINE2_ROW          ; rows 22, 23, 24 when in D..E
        call brr_in
        call z,br_draw_line2
        ld a,DETAIL_ROW
        call brr_in
        jr nz,brr_path
        xor a
        ld (br_name_len),a
        ld (br_date_on),a
        call br_draw_detail
brr_path:
        ld a,PATH_ROW
        call brr_in
        call z,br_draw_path
        jp fx_sharp_fix

; brr_in: Z = row A (> 0) lies in brr_rows
brr_in:
        ld de,(brr_rows)
        cp d
        jr c,bri_no
        cp e
        jr z,bri_yes
        jr nc,bri_no
bri_yes:
        cp a
        ret
bri_no:
        or a
        ret

; brr_redraw_slot: slot A blank on the screen now: drawn (the bar off when it was there)
brr_redraw_slot:
        ld c,a
        ld b,0
        ld hl,br_slot_st
        add hl,bc
        ld (hl),0
        ld hl,br_bar
        cp (hl)
        jr nz,brs_draw
        ld (hl),0FFh
brs_draw:
        jp br_draw_slot

; ---- br_load: read cur_path; the cursor on the directory named in br_find, else on the first entry ----
br_load:
        call dir_load
        jr nc,bl_ok
        ld hl,cur_path          ; the cloud, ftp: the reason (not after ESC), back to the root on the volume
        call path_cloud
        jr nz,bl_sd
        ld a,(bg_cancel)
        or a
        call z,cloud_err_msg
        ld hl,cur_path          ; its name ("cloud:", "ftp:") to find in the root
        ld de,br_find
bl_vol:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        cp ':'
        jr nz,bl_vol
        xor a
        ld (de),a
        ld hl,cur_path
        ld (hl),'/'
        inc hl
        ld (hl),0
        call dir_load
        jr nc,bl_ok
        jr bl_fail
bl_sd:
        ld a,(cur_path+1)       ; error: back to the root (once)
        or a
        jr z,bl_fail
        xor a
        ld (cur_path+1),a
        ld (br_find),a
        call dir_load
        jr nc,bl_ok
bl_fail:
        ld hl,0                 ; nothing readable
        ld (dir_count),hl
bl_ok:
        ld hl,0
        ld (br_cur),hl
        ld a,(br_find)
        or a
        jr z,bl_page
        ld bc,0                 ; find the directory we came from
bl_find:
        ld hl,(dir_count)
        or a
        sbc hl,bc
        jr z,bl_found_none
        push bc
        ld h,b
        ld l,c
        call dir_entry
        bit DF_DIR,(hl)
        jr z,bl_nodir
        ld de,6
        add hl,de
        ld de,br_find
        call str_eq
        pop bc
        jr z,bl_found
        jr bl_find_next
bl_nodir:
        pop bc
bl_find_next:
        inc bc
        jr bl_find
bl_found:
        ld (br_cur),bc
bl_found_none:
        xor a
        ld (br_find),a
bl_page:
        call br_page_of_cur
        jp br_stat_later

; br_page_of_cur: br_first = first entry of the page with br_cur
br_page_of_cur:
        ld hl,(br_cur)
        ld c,PAGE
        call div16_8            ; A = cursor mod PAGE
        ld hl,(br_cur)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld (br_first),hl
        ret

; ---- br_repaint: the whole browser screen (ui_base) ----
br_repaint:
        call scr_cls
        ld hl,br_slot_st        ; the slots are blank now, no bar, no name
        ld b,PAGE
brp_st:
        ld (hl),0
        inc hl
        djnz brp_st
        ld a,0FFh
        ld (br_bar),a
        xor a
        ld (br_name_len),a
        call fx_static
        call ui_header
br_redraw:
        call br_draw_list
        call br_draw_line2
        call br_draw_detail
        call br_draw_path
        jp fx_sharp_fix

; br_draw_list: all PAGE slots (a key pressed meanwhile is kept: kbd_latch)
br_draw_list:
        xor a
bdl_slot:
        push af
        call br_draw_slot
        call kbd_latch
        pop af
        inc a
        cp PAGE
        jr nz,bdl_slot
        ; fall through: the bar

; br_bar_cur: the bar on the cursor's slot (br_bar)
br_bar_cur:
        ld hl,(br_cur)
        ld de,(br_first)
        or a
        sbc hl,de
        ld a,l
        ld (br_bar),a
        ; fall through

; br_invert: slot A inverted in place (scr_invert): the bar on or off without drawing the text again
br_invert:
        call bs_goto
        ld b,COL_W
        jp scr_invert

; bs_goto: the cursor to the first cell of slot A (D = row, E = column). Keeps BC
bs_goto:
        ld d,LIST_ROW
        ld e,0
        cp LIST_ROWS
        jr c,bsg_left
        sub LIST_ROWS
        ld e,COL_W
bsg_left:
        add a,d
        ld d,a
        jp scr_goto

; br_draw_slot: slot A (0..PAGE-1) of the page in A_NORM: entry br_first + A (the bar: br_bar_cur after it). It is
; drawn only where it differs from the screen (br_slot_st: what the slot shows): the name as long as the longer of
; the old and the new one, then the size column; the spaces between stay. A page of short names draws in about half
; the time. The slot under the bar is drawn whole (the bar goes off).
SST_ALL     equ 0FFh            ; the whole slot may show anything (unknown)
SST_SIZE    equ 80h             ; the size column shows something
SST_LEN     equ 3Fh             ; length of the name shown
br_draw_slot:
        ld c,a
        ld b,0
        ld hl,br_bar
        cp (hl)
        jr nz,bds_nobar
        ld (hl),0FFh
        ld hl,br_slot_st
        add hl,bc
        ld (hl),SST_ALL
        ld a,c
bds_nobar:
        call bs_goto
        push de                 ; the slot's row and column
        ld hl,(br_first)
        add hl,bc               ; entry number
        push bc
        call br_format          ; txtbuf, bf_st
        pop bc                  ; C = slot
        ld b,0
        ld hl,br_slot_st
        add hl,bc
        ld a,(bf_st)
        ld b,a                  ; B = new state
        ld c,(hl)               ; C = old state
        ld (hl),a
        ld a,c
        cp SST_ALL
        jr z,bds_all
        and SST_LEN             ; the name: as long as the longer one
        ld e,a
        ld a,b
        and SST_LEN
        cp e
        jr nc,bds_name
        ld a,e
bds_name:
        or a
        jr z,bds_size
        push bc
        ld b,a
        ld hl,txtbuf
        call scr_putsn
        pop bc
bds_size:
        pop de
        ld a,b                  ; the size column when either shows one
        or c
        and SST_SIZE
        ret z
        ld a,e
        add a,NAME_W+1
        ld e,a
        call scr_goto
        ld hl,txtbuf+NAME_W+1
        ld b,8
        jp scr_putsn
bds_all:
        pop de
        ld hl,txtbuf
        ld b,COL_W
        jp scr_putsn

; br_format: the slot text of entry HL into txtbuf (COL_W characters + 00h): name, size or <DIR> / <UP>; bf_st
; for br_draw_slot (SST_*)
br_format:
        xor a                   ; bf_st: nothing shown (an empty slot)
        ld (bf_st),a
        ld de,txtbuf            ; all spaces first
        ld b,COL_W
        ld a,' '
bf_clear:
        ld (de),a
        inc de
        djnz bf_clear
        xor a
        ld (de),a
        ex de,hl
        ld hl,(dir_count)
        scf
        sbc hl,de               ; count - 1 - entry < 0: empty slot
        ret c
        ex de,hl
        call dir_entry
        push hl
        ld de,5
        add hl,de
        ld b,(hl)               ; length
        inc hl                  ; name
        ld de,txtbuf
        ld a,b
        cp NAME_W+1
        jr nc,bf_long
        or SST_SIZE             ; bf_st: the name's length, a size
        ld (bf_st),a
        ld c,b
        ld b,0
        ldir
        jr bf_size
bf_long:                        ; first NAME_W - 5 characters, '~', the last 4 (the extension)
        ld a,NAME_W+SST_SIZE
        ld (bf_st),a
        push hl
        push bc
        ld bc,NAME_W-5
        ldir
        ld a,'~'
        ld (de),a
        inc de
        pop bc                  ; B = length
        pop hl                  ; name
        ld a,b
        sub 4
        ld c,a
        ld b,0
        add hl,bc
        ld bc,4
        ldir
bf_size:
        pop hl                  ; entry
        ld de,txtbuf+NAME_W+1
        ld a,(hl)
        bit DF_UP,a
        ld bc,s_up
        jr nz,bf_word
        bit DF_DIR,a
        ld bc,s_dir
        jr nz,bf_word
        inc hl                  ; size: right-aligned in 8 characters
        inc hl
        inc hl
        inc hl
        ld a,(hl)               ; top byte
        cp 5                    ; >= 83 886 080: in MB (9 digits do not fit)
        dec hl
        dec hl
        dec hl
        jr nc,bf_mb
        push de
        ld de,linebuf
        call fmt_dec32
        ex de,hl                ; HL past the digits
        ld de,linebuf
        or a
        sbc hl,de               ; digits
        ld a,l
        pop de
        jr bf_right
bf_mb:                          ; size >> 20 in 16 bits (bytes 2, 3 >> 4)
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,4
bf_shr:
        srl h
        rr l
        djnz bf_shr
        ld de,linebuf
        call fmt_dec16
        ld a,'M'
        ld (de),a
        inc de
        ex de,hl
        ld de,linebuf
        or a
        sbc hl,de
        ld a,l
        ld de,txtbuf+NAME_W+1
bf_right:
        cp 9                    ; at most 8 characters
        jr c,bf_r1
        ld a,8
bf_r1:
        ld c,a
        ld a,8
        sub c
        add a,e
        ld e,a
        jr nc,bf_r2
        inc d
bf_r2:
        ld hl,linebuf
        ld b,0
        ldir
        ret
bf_word:
        ld h,b
        ld l,c
        ld bc,8
        ldir
        ret

s_up:
        defb '    <UP>'
s_dir:
        defb '   <DIR>'

; br_draw_line2: row 22 (columns 0 to TEXT_W - 1, the Sharp logo keeps the rest): the thick line with the counts
; and the page, composed in txtbuf and drawn in one pass (the warning of a cut directory in A_HI)
br_draw_line2:
        ld hl,txtbuf
        ld b,TEXT_W
bl2_fill:
        ld (hl),GL_LINE
        inc hl
        djnz bl2_fill
        ld de,txtbuf+1          ; " 11 dirs, 7 files " from column 1
        ld a,' '
        ld (de),a
        inc de
        ld hl,(dir_ndirs)
        call fmt_dec16
        ld hl,s_dirs
        call str_copy
        ld hl,(dir_nfiles)
        call fmt_dec16
        ld hl,s_files
        call str_copy
        ld a,GL_LINE            ; the line again over the 00h
        ld (de),a
        ld a,(dir_trunc)
        or a
        jr z,bl2_page
        ld de,txtbuf+BL2_TRUNC
        ld hl,s_trunc
        call str_copy           ; (its 00h goes under the page text)
bl2_page:
        ld de,txtbuf+BL2_PAGE   ; " page X/Y "
        ld hl,s_page
        call str_copy
        ld hl,(br_cur)
        ld c,PAGE
        call div16_8
        inc hl
        call fmt_dec16
        ld a,'/'
        ld (de),a
        inc de
        ld hl,(dir_count)
        ld bc,PAGE-1
        add hl,bc
        ld c,PAGE
        push de
        call div16_8
        pop de
        ld a,h
        or l
        jr nz,bl2_pages
        inc hl                  ; an empty directory has one page
bl2_pages:
        call fmt_dec16
        ld a,' '
        ld (de),a
        inc de
        ld a,GL_LINE
        ld (de),a
        ld de,LINE2_ROW*256
        call scr_goto
        ld hl,txtbuf
        ld a,(dir_trunc)
        or a
        ld b,TEXT_W
        jp z,scr_putsn
        ld b,BL2_TRUNC          ; with the warning: three parts
        call scr_putsn
        ld de,LINE2_ROW*256+BL2_TRUNC
        call scr_goto
        ld a,A_HI
        ld (scr_attr),a
        ld hl,txtbuf+BL2_TRUNC
        ld b,BL2_PAGE-BL2_TRUNC
        call scr_putsn
        ld a,A_NORM
        ld (scr_attr),a
        ld de,LINE2_ROW*256+BL2_PAGE
        call scr_goto
        ld hl,txtbuf+BL2_PAGE
        ld b,TEXT_W-BL2_PAGE
        jp scr_putsn

; br_draw_detail: row 23: the name of the selected entry; date, time and attributes once STAT has read them.
; Each part is drawn in one pass over the old one (no clearing first: no flicker)
br_draw_detail:
        call br_detail_name
        ; fall through

; br_detail_date: row 23, columns DET_DATE to TEXT_W - 1: "TTT  DD.MM.YYYY HH:MM  RHSA" when br_stat_ok (TTT: the
; MZ type of a program file from the first byte of its header, br_mzt), else spaces
; (nothing drawn when they are there already: br_date_on)
br_detail_date:
        ld de,DETAIL_ROW*256+DET_DATE
        call scr_goto
        ld a,(br_stat_ok)
        or a
        jr nz,bdd_date
        ld hl,br_date_on
        cp (hl)
        ret z                   ; blank already
        ld (hl),a
        ld hl,spc_empty
        jp bdd_draw
bdd_date:
        ld (br_date_on),a
        ld de,txtbuf            ; "TTT  DD.MM.YYYY HH:MM  RHSA"
        call bdd_type
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld hl,(stat_buf+4)      ; date: bits 15-9 year - 1980, 8-5 month, 4-0 day
        ld a,l
        and 1Fh
        call fmt_dec2
        ld a,'.'
        ld (de),a
        inc de
        ld a,l
        rlca
        rlca
        rlca
        and 07h
        ld c,a
        ld a,h
        and 01h
        rlca
        rlca
        rlca
        or c
        call fmt_dec2
        ld a,'.'
        ld (de),a
        inc de
        push de
        ld a,h
        srl a
        ld l,a
        ld h,0
        ld bc,1980
        add hl,bc
        pop de
        call fmt_dec16
        ld a,' '
        ld (de),a
        inc de
        ld hl,(stat_buf+6)      ; time: bits 15-11 hour, 10-5 minute
        ld a,h
        rrca
        rrca
        rrca
        and 1Fh
        call fmt_dec2
        ld a,':'
        ld (de),a
        inc de
        ld a,h
        and 07h
        rlca
        rlca
        rlca
        ld c,a
        ld a,l
        rlca
        rlca
        rlca
        and 07h
        or c
        call fmt_dec2
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,(stat_buf+8)       ; attributes: 01 read-only, 02 hidden, 04 system, 20 archive
        ld c,a
        ld hl,s_attr
        ld b,4
bdd_attr:
        ld a,(hl)
        inc hl
        and c
        ld a,(hl)
        inc hl
        jr nz,bdd_a1
        ld a,'-'
bdd_a1:
        ld (de),a
        inc de
        djnz bdd_attr
        xor a
        ld (de),a
        ld hl,txtbuf
bdd_draw:
        ld b,TEXT_W-DET_DATE
        jp scr_putsn

; br_detail_name: row 23, columns 1 to DET_DATE - 1: the name of the selected entry (or "(empty directory)"), drawn
; as long as the longer of it and the name shown before (br_name_len)
br_detail_name:
        ld de,DETAIL_ROW*256+1
        call scr_goto
        ld hl,s_empty
        ld de,(dir_count)
        ld a,d
        or e
        jr z,bdn_text
        ld hl,(br_cur)
        call dir_entry
        ld de,6
        add hl,de
bdn_text:
        call str_len
        ld a,b
        cp DET_DATE-1
        jr c,bdn_len
        ld a,DET_DATE-1
bdn_len:
        ld c,a                  ; C = the new length
        ld a,(br_name_len)
        cp c
        jr nc,bdn_draw
        ld a,c
bdn_draw:
        ld b,a
        ld a,c
        ld (br_name_len),a
        jp scr_putsn

s_attr:
        defb 01h, 'R', 02h, 'H', 04h, 'S', 20h, 'A'

; bdd_type: the MZ type br_mzt as 3 characters to (DE): OBJ, BTX ... (as the module mzfinfo), FET, else "nnh";
; spaces when there is none (0: not a program file). Keeps HL
bdd_type:
        push hl
        ld a,(br_mzt)
        ld hl,s_mzt_none
        or a
        jr z,bt_copy
        ld hl,s_mzt_fet
        cp 0FEh
        jr z,bt_copy
        cp 9
        jr nc,bt_hex
        ld l,a                  ; 1-8: the table
        add a,a
        add a,l
        ld l,a
        ld h,0
        push de
        ld de,s_mzt-3
        add hl,de
        pop de
bt_copy:
        ld bc,3
        ldir
        pop hl
        ret
bt_hex:
        call fmt_hex2
        ld a,'h'
        ld (de),a
        inc de
        pop hl
        ret

s_mzt:
        defb 'OBJBTXBSDBRDRB LIBSYSGR '
s_mzt_fet:
        defb 'FET'
s_mzt_none:
        defb '   '

; br_draw_path: row 24: "Path: ..." (the end of a long path)
br_draw_path:
        ld de,PATH_ROW*256
        call scr_goto
        ld hl,s_path
        call scr_puts
        ld hl,cur_path          ; columns 6-59 (the sort in 60-69)
        call str_len
        ld a,b
        cp TEXT_W-16
        jr c,bdp_short
        ld a,'~'
        call scr_putc
        ld a,b                  ; skip to the last TEXT_W - 18 characters
        sub TEXT_W-18
        ld e,a
        ld d,0
        add hl,de
        ld b,TEXT_W-17
        call scr_putsn
        jr bdp_sort
bdp_short:
        ld b,TEXT_W-16
        call scr_putsn
bdp_sort:                       ; "Sort: A-Z" (the S reversed: SHIFT+S) right aligned to the end of row 22's line
        ld de,PATH_ROW*256+TEXT_W-10 ; (column 69), not over the Sharp logo: A-Z, Z-A, AZaz, zaZA (case sensitive)
        call scr_goto
        ld a,(sort_flags)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,s_sorts
        add hl,de
        ld a,(hl)
        cp ' '
        jr nz,bds_s
        call scr_putc
        inc hl
bds_s:
        ld a,A_REV
        ld (scr_attr),a
        ld a,'S'
        call scr_putc
        ld a,A_NORM
        ld (scr_attr),a
        push hl
        ld hl,s_ort
        call scr_puts
        pop hl
        jp scr_puts
s_ort:
        defb 'ort: ', 0
s_sorts:
        defb ' A-Z', 0, 0, 0, 0
        defb ' Z-A', 0, 0, 0, 0
        defb 'AZaz', 0, 0, 0, 0
        defb 'zaZA', 0, 0, 0, 0

; ---- br_cmd: the command A (ALPHA+letter as 'A'-'Z', or a core item of a menu: its key): the core's
;      (R reboot, S the sort, 81h open = CR) or a module's key (V view, U mounts, I info, H help, also 04h: CTRL+D
;      diag). The viewers of the images are reached through V (the module view hands the file to them) ----
br_cmd:
        cp 81h
        jp z,br_enter
        cp 'R'
        jp z,br_reboot
        cp 'S'                  ; the sort: A-Z, Z-A, AZaz, zaZA by turns (the author 2026-11-15)
        jr z,br_sort
        call mod_find_key
        ret c
        jp mod_run

; br_sort: the next sort (sort_flags: bit 0 Z-A, bit 1 case sensitive), the list sorted again, the cursor on the
; same entry
br_sort:
        ld hl,sort_flags
        ld a,(hl)
        inc a
        and 3
        ld (hl),a
        ld hl,(dir_count)
        ld a,h
        or l
        jp z,br_redraw
        ld hl,(br_cur)
        call dir_entry
        push hl
        call dir_sort
        pop de
        ld hl,DIR_INDEX
        ld bc,0
bso_find:
        ld a,(hl)
        inc hl
        cp e
        jr nz,bso_next
        ld a,(hl)
        cp d
        jr z,bso_found
bso_next:
        inc hl
        inc bc
        jr bso_find
bso_found:
        ld (br_cur),bc
        call br_page_of_cur
        call sort_save
        jp br_redraw

; ---- sort_load / sort_save: sort_flags in /unicard/umgr/sort.cfg, one digit 0-3 (kept after power-off) ----
sort_save:
        ld hl,s_sortcfg
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call api_file_open
        ret c
        ld a,(sort_flags)
        add a,'0'
        ld (txtbuf),a
        ld hl,txtbuf
        ld bc,1
        call api_file_write
        push af
        call api_file_close
        pop bc                  ; the write's CF in C
        jr c,ss_err
        bit 0,c
        ret z
ss_err:                         ; (fw 0.34 reports a write the card could not do: the card full)
        ld hl,s_sort_err
        jp dlg_msg
s_sortcfg:
        defb '/unicard/umgr/sort.cfg', 0
s_sort_err:
        defb 'Cannot save /unicard/umgr/sort.cfg.', 0

; ---- br_key: a key on the browser (A, CF = special) ----
br_key:
        push af
        call fx_anim_stop       ; a key: an animation ends at once, the next one waits a minute
        pop af
        ld hl,0                 ; (keeps the flags)
        ld (fx_idle),hl
        jr c,bk_special
        cp '?'
        jr z,bk_char
        cp 21h                  ; a character of a name: find (a space only inside a start typed)
        jr nc,bk_find
        cp ' '
        jr nz,bk_char
        ld a,(find_len)
        or a
        ld a,' '
        jr z,bk_char
bk_find:
        cp 7Fh
        jp c,find_key
bk_char:
        cp 1Bh                  ; ESC / BREAK: the parent directory (the author 2026-11-15; DEL did it, it looked like
        jr nz,bk_other          ; a delete); a find typed: only its end
        ld a,(find_len)
        or a
        jp z,br_up
        jp find_end
bk_other:
        call find_end           ; another key ends the find (keeps AF)
        cp 0Dh
        jp z,br_enter
        cp 20h                  ; CTRL+letter (not BS, TAB): a module's key (CTRL+D diag, CTRL+F find)
        jr nc,bk_help
        cp 08h
        ret z
        cp 09h
        ret z
        jp br_cmd
bk_help:
        cp '?'                  ; help: the module help (ALPHA+H)
        ret nz
        ld a,'H'
        jp br_cmd
bk_special:
        call find_end
        cp K_ALT                ; ALPHA+letter: a command
        jr c,bk_nav
        cp K_ALT+26
        jr nc,bk_nav
        add a,'A'-K_ALT
        jp br_cmd
bk_nav:
        ld hl,(br_cur)
        cp K_UP
        jr z,bk_minus1
        cp K_DOWN
        jr z,bk_plus1
        ld de,LIST_ROWS
        cp K_LEFT
        jr z,bk_minus
        cp K_RIGHT
        jr z,bk_plus
        ld de,PAGE
        cp K_PGUP
        jr z,bk_minus
        cp K_PGDN
        jr z,bk_plus
        cp K_SCR                ; SHIFT+CR, INST: the context menu of the entry
        jr z,bk_ctx
        cp K_INS
        jr z,bk_ctx
        cp K_F1                 ; F1-F10: the menus F1, F2, F5, the modules' actions (SHIFT+F1-F5 = F6-F10)
        jr c,bk_nomenu
        cp K_F10+1
        jr nc,bk_nomenu
        sub K_F1
        jp bar_fkey
bk_ctx:
        ld a,MENUS
        jp menu_open
bk_nomenu:
        ld hl,0
        cp K_HOME
        jr z,br_move
        cp K_LHOME
        jr z,br_move
        cp K_LEND
        ret nz
        ld hl,(dir_count)
        dec hl
        jr br_move
bk_minus1:
        ld de,1
bk_minus:
        or a
        sbc hl,de
        jr nc,br_move
        ld hl,0
        jr br_move
bk_plus1:
        ld de,1
bk_plus:
        add hl,de
        ; fall through, clamped in br_move

; ---- br_move: cursor to entry HL (clamped to the list) ----
br_move:
        ex de,hl
        ld hl,(dir_count)
        ld a,h
        or l
        ret z
        dec hl                  ; last
        or a
        sbc hl,de
        jr nc,bm_in
        ld hl,(dir_count)       ; past the end: the last
        dec hl
        ex de,hl
bm_in:
        ld hl,(br_cur)
        or a
        sbc hl,de
        ret z                   ; no move
        ld hl,(br_cur)
        push hl                 ; old
        ld (br_cur),de
        ld hl,(br_first)
        push hl
        call br_page_of_cur
        pop de                  ; old first
        pop bc                  ; old cursor
        ld hl,(br_first)
        or a
        sbc hl,de
        jr z,bm_same_page
        call br_stat_later      ; another page: the list, the page number, the name; the date later
        call br_draw_list
        call br_draw_line2
        call br_draw_detail
        jp fx_sharp_fix
bm_same_page:
        ld a,(br_bar)           ; the bar off where it is, on at the cursor: no text drawn
        cp 0FFh
        call nz,br_invert
        call br_bar_cur
        call br_stat_later      ; the name now, the date when the cursor stops
        jp br_draw_detail

; ---- br_move_quiet: cursor to entry HL (clamped), its page, nothing drawn ----
br_move_quiet:
        ex de,hl
        ld hl,(dir_count)
        ld a,h
        or l
        ret z
        dec hl
        or a
        sbc hl,de
        jr nc,bmq_ok
        ld hl,(dir_count)
        dec hl
        ex de,hl
bmq_ok:
        ld (br_cur),de
        jp br_page_of_cur

; br_stat_later: forget the STAT data, read them when the cursor stops
br_stat_later:
        xor a
        ld (br_stat_ok),a
        ld a,INFO_DELAY
        ld (br_delay),a
        ret

; ---- br_idle: once per frame from the main loop: the end of a find by letters, the delayed STAT ----
br_idle:
        call bar_idle           ; SHIFT held alone: the menu line F6-F10
        call find_idle
        ld hl,(fx_idle)         ; 15 s without a key: the wave of the MZ-800 logo or the oars of the boat (fx.asm)
        inc hl
        ld (fx_idle),hl
        ld de,FX_AGAIN
        or a
        sbc hl,de
        jr c,bi_fx
        ld hl,0
        ld (fx_idle),hl
        call fx_anim_start
bi_fx:
        ld a,(br_delay)
        or a
        ret z
        dec a
        ld (br_delay),a
        ret nz
        ld hl,(dir_count)
        ld a,h
        or l
        ret z
        ld hl,(br_cur)
        call dir_entry
        bit DF_UP,(hl)
        ret nz
        ld de,6
        add hl,de
        call br_full_path       ; pathbuf = cur_path / name
        ret c
        ld hl,pathbuf           ; not on cloud: and ftp: (STAT of ftp: lists the directory in the card's background:
        call path_cloud         ; the next command would be BUSY); their entries have the listing's size
        ret z
        ld a,UC_STAT
        out (UC_CMD),a
        call uc_send_str
        call uc_status4
        and 82h
        cp 02h
        ret nz
        ld hl,stat_buf
        ld bc,55*256+UC_DATA
        inir
        ld a,1
        ld (br_stat_ok),a
        xor a                   ; a program file (MZF, MZT, M12): its MZ type, the first byte of the header
        ld (br_mzt),a
        ld hl,(br_cur)
        call dir_entry
        ld a,(hl)
        and 0F0h
        cp FT_RUN*16
        jp nz,br_detail_date
        ld hl,pathbuf
        ld a,FA_READ
        call api_file_open
        jp c,br_detail_date
        ld hl,br_mzt
        ld bc,1
        call api_file_read
        call api_file_close
        jp br_detail_date

; ---- br_full_path: pathbuf = cur_path + "/" + name HL. Out: CF = 1 when too long ----
br_full_path:
        push hl
        call str_len            ; a volume ("cloud:"): its root
        ld a,b
        or a
        jr z,bfp_dir
        ld e,b
        ld d,0
        add hl,de
        dec hl
        ld a,(hl)
        cp ':'
        jr nz,bfp_dir
        pop hl
        ld de,pathbuf
        call str_copy
        ld a,'/'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ret                     ; CF = 0 (XOR)
bfp_dir:
        ld hl,cur_path
        ld de,pathbuf
        call str_copy           ; DE on the 00h
        dec de                  ; "/" or "cloud:/": no second '/'
        ld a,(de)
        inc de
        cp '/'
        jr z,bfp_root
        ld a,'/'
        ld (de),a
        inc de
bfp_root:
        pop hl
        call str_len            ; B = length of the name
        push hl
        push de
        ex de,hl
        ld de,pathbuf
        or a
        sbc hl,de               ; L = length so far
        ld a,l
        add a,b
        pop de
        pop hl
        jr c,bfp_long
        cp PATH_MAX
        jr nc,bfp_long
        call str_copy
        or a
        ret
bfp_long:
        scf
        ret

; ---- br_enter: CR on the selected entry ----
br_enter:
        ld hl,(dir_count)
        ld a,h
        or l
        ret z
        ld hl,(br_cur)
        call dir_entry
        ld a,(hl)
        bit DF_UP,a
        jp nz,br_up
        bit DF_DIR,a
        jr z,be_file
        ld de,6
        add hl,de
        call br_full_path
        jr c,be_long
        ld hl,pathbuf
        ld de,cur_path
        call str_copy
        xor a
        ld (br_find),a
        call br_load
        jp br_redraw
be_long:
        ld hl,s_too_long
        jp dlg_msg
be_file:
        and 0F0h                ; type
        cp FT_RUN*16
        jr nz,be_other
        call mod_find_ext       ; an MZT (more records: a list to choose from): its module first (prog), else run
        jr c,be_run
        ld c,a
        ld a,(mod_ext+2)        ; (MZF, MZT, M12: only MZT ends with T)
        cp 'T'
        jr nz,be_run
        ld a,VA_OPEN
        ld (next_arg),a
        ld a,c
        jp mod_open_file
be_run:
        ld hl,(br_cur)
        call dir_entry
        jp run_file
be_other:
        ld c,a
        ld a,VA_OPEN            ; CR: open (the argument for a viewer)
        ld (next_arg),a
        ld a,c
        cp FT_DSK*16            ; images: the module mounts asks and mounts them (its file entry)
        jr c,be_none
        cp FT_SASI*16+1
        jr nc,be_none
        ld a,'U'
        call mod_find_key
        jp nc,mod_open_file
be_none:
        call mod_find_ext       ; a module opening files of this extension?
        jp nc,mod_open_file
        xor a
        ld (next_arg),a
        ld hl,s_not_yet
        jp dlg_msg

; ---- br_up: back to the parent directory, the cursor on the directory we leave ----
br_up:
        ld a,(cur_path+1)
        or a
        ret z                   ; root
        ld hl,cur_path          ; last '/'
        ld de,cur_path
bu_scan:
        ld a,(hl)
        or a
        jr z,bu_found
        cp '/'
        jr nz,bu_next
        ld d,h
        ld e,l
bu_next:
        inc hl
        jr bu_scan
bu_found:
        inc de                  ; a volume root ("cloud:/"): back to "/" on the volume
        ld a,(de)
        dec de
        or a
        jr nz,bu_name
        ld (de),a               ; "cloud:/" -> "cloud:"
        ld hl,cur_path
        ld de,br_find
        call str_copy
        ld hl,cur_path
        ld (hl),'/'
        inc hl
        ld (hl),0
        call br_load
        jp br_redraw
bu_name:
        push de                 ; DE = the last '/'
        inc de
        ex de,hl
        ld de,br_find
        call str_copy           ; the name we leave
        pop hl
        ld de,cur_path
        or a
        sbc hl,de
        add hl,de
        jr z,bu_keep            ; "/NAME" -> "/"
        dec hl
        ld a,(hl)
        inc hl
        cp ':'
        jr nz,bu_cut
bu_keep:
        inc hl                  ; "cloud:/NAME" -> "cloud:/"
bu_cut:
        ld (hl),0
        call br_load
        jp br_redraw

; ---- br_reboot: ALPHA+R: confirm, then the card resets the computer (BOOT) ----
br_reboot:
        ld hl,s_reboot
        call dlg_yesno
        ret c
        ld a,UC_BOOT
        out (UC_CMD),a
        di                      ; the card did not reset us (old card, emulator): restart the ROM IPL
        ld a,DMD_700
        out (P_DMD),a
        out (P_BANK4),a
        jp 0

; ---- str_eq: Z when the strings at HL and DE are equal ----
str_eq:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr str_eq

s_dirs:
        defb ' dirs, ', 0
s_files:
        defb ' files ', 0
s_trunc:
        defb ' too many files: first 800 shown ', 0
s_page:
        defb ' page ', 0
s_empty:
        defb '(empty directory)', 0
s_path:
        defb 'Path: ', 0
s_too_long:
        defb 'Path too long.', 0
s_not_yet:
        defb 'No module opens this kind of file.', 0
s_reboot:
        defb 'Reboot the computer?', 0
