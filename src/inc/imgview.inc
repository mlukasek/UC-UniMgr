; Shared part of the image viewers (dskview, mzqview, mzrview): the image file read forwards (a jump forwards by
; SEEK with the UC API rev 2, else by reading), the result as text lines and a pager showing them on the whole
; screen (UP, DOWN; SHIFT+UP and DOWN or LEFT and RIGHT a page; SHIFT+LEFT start, SHIFT+RIGHT end; ESC or CR back).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; Memory, the module defines it before the include: IV_LINES up to IV_LINES_END the lines (00h-ended), IV_IDX their
; starts (IV_MAX words), IV_SCRATCH 256 bytes (dskview, mzqview: the work area 6000h-7FFFh; mzrview: the lines in
; 8000h-BFFFh, MF_DIRAREA).

; ---- iv_open: open the file HL for reading (the position 0). Out: CF = 1 error ----
iv_open:
        push hl
        call API_INFO           ; SEEK with the UC API rev 2
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ld (iv_seekok),a
        ld hl,0
        ld (iv_pos),hl
        ld (iv_pos+2),hl
        pop hl
        ld a,FA_READ
        jp API_FOPEN

; ---- iv_read: BC bytes to HL (past the end: 00h), the position moves. Out: HL past them ----
iv_read:
        push bc
        call API_FREAD
        pop bc
        push hl
        ld hl,(iv_pos)
        add hl,bc
        ld (iv_pos),hl
        jr nc,ivr_end
        ld hl,(iv_pos+2)
        inc hl
        ld (iv_pos+2),hl
ivr_end:
        pop hl
        ret

; ---- iv_goto: to the position iv_tgt (32 bits, not before the current one). Out: CF = 1 error ----
iv_goto:
        ld a,(iv_seekok)
        or a
        jr z,ivg_read
        ld a,UC_SEEK            ; SEEK from the start
        out (UC_CMD),a
        xor a
        out (UC_DATA),a
        ld hl,iv_tgt
        ld bc,4*256+UC_DATA
        otir
        ld hl,(iv_tgt)
        ld (iv_pos),hl
        ld hl,(iv_tgt+2)
        ld (iv_pos+2),hl
        call API_UC_STATUS
        rlca                    ; CF = ERROR
        ret
ivg_read:
        ld hl,(iv_tgt)          ; the rest = target - position
        ld de,(iv_pos)
        or a
        sbc hl,de
        ld c,l
        ld b,h
        ld hl,(iv_tgt+2)
        ld de,(iv_pos+2)
        sbc hl,de
        ret c                   ; backwards: not possible (CF = 1)
ivg_skip:
        ld a,h                  ; HLBC bytes still to skip
        or l
        jr nz,ivg_256
        ld a,b
        or a
        jr nz,ivg_256
        ld a,c
        or a
        ret z                   ; CF = 0 (OR)
        push hl
        ld b,0
        ld hl,IV_SCRATCH
        call iv_read
        pop hl
        or a
        ret
ivg_256:
        push hl
        push bc
        ld bc,256
        ld hl,IV_SCRATCH
        call iv_read
        pop bc
        pop hl
        dec b                   ; HLBC - 256
        ld a,b
        inc a
        jr nz,ivg_skip
        ld a,h
        or l
        jr z,ivg_skip           ; (can not borrow: 256 was there)
        dec hl
        jr ivg_skip

; ---- iv_add_tgt: iv_tgt += DE. Keeps DE ----
iv_add_tgt:
        ld hl,(iv_tgt)
        add hl,de
        ld (iv_tgt),hl
        ret nc
        ld hl,(iv_tgt+2)
        inc hl
        ld (iv_tgt+2),hl
        ret

; ---- the lines ----
; iv_lines_init: no lines yet
iv_lines_init:
        ld hl,IV_LINES
        ld (iv_wp),hl
        ld hl,0
        ld (iv_n),hl
        ret

; ln_new: DE = a new line (at the end of the lines; CF = 1 when they are full: the line goes to a scratch place)
ln_new:
        ld de,(iv_wp)
        ld hl,IV_LINES_END-100
        or a
        sbc hl,de
        jr c,lnn_full
        ld hl,(iv_n)
        push de
        ld de,IV_MAX
        or a
        sbc hl,de
        pop de
        jr nc,lnn_full
        ld (iv_ls),de
        or a
        ret
lnn_full:
        ld de,IV_SCRATCH        ; (written, never shown)
        ld (iv_ls),de
        scf
        ret

; ln_end: the line DE ends (00h), into the index
ln_end:
        xor a
        ld (de),a
        inc de
        ld hl,(iv_ls)
        ld bc,IV_SCRATCH
        or a
        sbc hl,bc
        ret z                   ; the lines were full
        ld (iv_wp),de
        ld hl,(iv_n)
        push hl
        inc hl
        ld (iv_n),hl
        pop hl
        add hl,hl
        ld bc,IV_IDX
        add hl,bc
        ld bc,(iv_ls)
        ld (hl),c
        inc hl
        ld (hl),b
        ret

; ln_text: a whole line HL (00h)
ln_text:
        push hl
        call ln_new
        pop hl
        call API_STRCPY
        jr ln_end

; ln_col: spaces in the line DE up to the column A. Keeps BC, HL
ln_col:
        push hl
        push bc
        ld c,a
lc_loop:
        ld hl,(iv_ls)
        ex de,hl                ; HL = the write pointer, DE = the line start
        push hl
        or a
        sbc hl,de               ; the length so far
        ld a,l
        pop hl
        ex de,hl
        cp c
        jr nc,lc_end
        ld a,' '
        ld (de),a
        inc de
        jr lc_loop
lc_end:
        pop bc
        pop hl
        ret

; ln_num3: HL (< 1000) right-aligned in 3 characters to DE
ln_num3:
        ld a,h
        or a
        jr nz,ln3_put
        ld a,l
        cp 100
        jr nc,ln3_put
        ld a,' '
        ld (de),a
        inc de
        ld a,l
        cp 10
        jr nc,ln3_put
        ld a,' '
        ld (de),a
        inc de
ln3_put:
        jp API_DEC16

; ln_hex4: HL as 4 hex digits to DE
ln_hex4:
        ld a,h
        call API_HEX2
        ld a,l
        jp API_HEX2

; ln_sharp: B characters from HL (Sharp ASCII, to 0Dh or 00h) to DE as ASCII
ln_sharp:
        ld a,(hl)
        cp 0Dh
        ret z
        or a
        ret z
        call iv_sharp
        ld (de),a
        inc de
        inc hl
        djnz ln_sharp
        ret

; iv_sharp: Sharp ASCII A as ASCII (the small letters 90h-C0h; others than 20h-5Dh: a space)
iv_sharp:
        cp 20h
        jr c,ivs_none
        cp 5Eh
        ret c
        cp 80h
        jr nz,ivs_tab
        ld a,'}'
        ret
ivs_tab:
        cp 90h
        jr c,ivs_none
        cp 0C1h
        jr nc,ivs_none
        push hl
        push bc
        sub 90h
        ld c,a
        ld b,0
        ld hl,iv_sharp_tab
        add hl,bc
        ld a,(hl)
        pop bc
        pop hl
        ret
ivs_none:
        ld a,' '
        ret

iv_sharp_tab:
        defb '_ e ~ tgh bxdrpcqazwsui  kfv   jn  m   ol    y{ |'     ; 90h-C0h

; ln_type: the MZ file type A as 3 characters (OBJ ... GR, else the hex value and a space) to DE
ln_type:
        dec a
        cp 8
        jr nc,lt_hex
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        ld hl,iv_types
        add hl,bc
        ld bc,3
        ldir
        ret
lt_hex:
        inc a
        call API_HEX2
        ld a,' '
        ld (de),a
        inc de
        ret
iv_types:
        defb 'OBJBTXBSDBRDRB LIBSYSGR '

; ---- pg_show: the lines on the whole screen, the title HL at the top. ESC back, TAB the file as text (the module
;      view, viewer.inc: the module includes it too). With pg_cr set (before the call) a bar on the lines pg_sfirst
;      to pg_slast: UP, DOWN, pages move it, CR calls pg_cr with HL = its line (the module prog: run the record),
;      another key pg_mkey (0: none) with A = the key, HL = the line (prog: V, the record's information); pg_keys: the
;      module's keys on the bottom line (0: the pager's) ----
pg_show:
        ld (pg_title),hl
        ld hl,(pg_sfirst)
        ld (pg_sel),hl
        call API_SIZE           ; D rows, E columns
        ld a,d
        sub 2
        ld (pg_rows),a
        ld a,e
        ld (pg_cols),a
        ld hl,0
        ld (pg_top),hl
        ld hl,pg_paint          ; the repaint of the screen below windows
        call API_BASE
        call API_CLS
        call pg_paint
pg_key:
        call API_GETKEY
        jr c,pg_special
        cp 09h                  ; TAB: the file as text (view), then hex, then here again
        jr z,pg_tab
        cp 1Bh                  ; ESC back
        jr z,pg_end
        ld hl,(pg_cr)           ; CR: the module's action on the bar's line (pg_cr), else nothing (does not close)
        cp 0Dh
        jr z,pg_call
        ld hl,(pg_mkey)         ; another key: the module's (pg_mkey), else nothing
pg_call:
        ld c,a
        ld a,h
        or l
        jr z,pg_key
        ld de,pg_key
        push de                 ; (back to the keys)
        push hl
        ld hl,(pg_sel)
        ld a,c
        ret
pg_tab:
        call vw_text
pg_end:
        ld hl,0
        jp API_BASE
pg_special:
        cp K_STAB               ; SHIFT+TAB: as TAB
        jp z,pg_tab
        ld c,a
        ld hl,(pg_cr)
        ld a,h
        or l
        ld a,c
        jr nz,pg_selkey
        ld hl,(pg_top)
        cp K_DOWN
        jr z,pg_down
        cp K_UP
        jr z,pg_up
        cp K_PGDN
        jr z,pg_pgdn
        cp K_RIGHT
        jr z,pg_pgdn
        cp K_PGUP
        jr z,pg_pgup
        cp K_LEFT
        jr z,pg_pgup
        cp K_HOME
        jr z,pg_home
        cp K_LHOME
        jr z,pg_home
        cp K_LEND
        jr z,pg_endk
        jr pg_key
pg_down:
        inc hl
        jr pg_set
pg_up:
        ld a,h
        or l
        jr z,pg_key
        dec hl
        jr pg_set
pg_pgdn:
        ld a,(pg_rows)
        ld e,a
        ld d,0
        add hl,de
        jr pg_set
pg_pgup:
        ld a,(pg_rows)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jr nc,pg_set
pg_home:
        ld hl,0
        jr pg_set
pg_endk:
        ld hl,0FFFFh
pg_set:
        call pg_clamp
        ld de,(pg_top)
        or a
        push hl
        sbc hl,de
        pop hl
        jp z,pg_key             ; no change
        ld (pg_top),hl
        call pg_paint
        jp pg_key

; pg_selkey: the special key A moves the bar (pg_cr set)
pg_selkey:
        ld hl,(pg_sel)
        cp K_DOWN
        jr z,psk_down
        cp K_UP
        jr z,psk_up
        cp K_PGDN
        jr z,psk_pgdn
        cp K_RIGHT
        jr z,psk_pgdn
        cp K_PGUP
        jr z,psk_pgup
        cp K_LEFT
        jr z,psk_pgup
        cp K_HOME
        jr z,psk_first
        cp K_LHOME
        jr z,psk_first
        cp K_LEND
        jp nz,pg_key
        ld hl,(pg_slast)
        jr psk_set
psk_down:
        inc hl
        jr psk_set
psk_up:
        ld a,h
        or l
        jp z,pg_key
        dec hl
        jr psk_set
psk_pgdn:
        ld a,(pg_rows)
        ld e,a
        ld d,0
        add hl,de
        jr psk_set
psk_pgup:
        ld a,(pg_rows)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jr nc,psk_set
psk_first:
        ld hl,(pg_sfirst)
psk_set:                        ; HL into pg_sfirst..pg_slast
        ld de,(pg_sfirst)
        or a
        sbc hl,de
        add hl,de
        jr nc,psk_lo
        ex de,hl
psk_lo:
        ld de,(pg_slast)
        or a
        sbc hl,de
        add hl,de
        jr c,psk_hi
        ex de,hl
psk_hi:
        ld de,(pg_sel)
        or a
        sbc hl,de
        add hl,de
        jp z,pg_key             ; no change
        push hl
        call pg_bar             ; the old bar off
        pop hl
        ld (pg_sel),hl
        ld de,(pg_top)          ; above the screen: the top on it (on the first one: from line 0, the heads)
        or a
        sbc hl,de
        jr nc,psk_below
        ld hl,(pg_sel)
        ld de,(pg_sfirst)
        or a
        sbc hl,de
        add hl,de
        jr nz,psk_top
        ld hl,0
        jr psk_top
psk_below:                      ; below the screen: the bar on its last row
        ld a,(pg_rows)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jr c,psk_bar            ; on the screen
        ld hl,(pg_sel)
        inc hl
        or a
        sbc hl,de
psk_top:
        call pg_clamp
        ld (pg_top),hl
        call pg_paint
        jp pg_key
psk_bar:
        call pg_bar
        jp pg_key

; pg_bar: the bar on the line pg_sel inverted (on or off) when it is on the screen (pg_cr set)
pg_bar:
        ld hl,(pg_cr)
        ld a,h
        or l
        ret z
        ld hl,(pg_sel)
        ld de,(pg_top)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,(pg_rows)
        dec a
        cp l
        ret c
        ld d,l
        inc d
        ld e,0
        ld a,(pg_cols)
        ld b,a
        jp API_INVERT

; pg_clamp: HL = the top line, at most lines - rows (0 when all fit; HL "negative" = 0)
pg_clamp:
        bit 7,h
        jr z,pgc_pos
        ld a,h                  ; FFFFh (END) stays big
        and l
        inc a
        jr z,pgc_pos
        ld hl,0
pgc_pos:
        push hl
        ld hl,(iv_n)
        ld a,(pg_rows)
        ld e,a
        ld d,0
        or a
        sbc hl,de               ; HL = the last top
        jr nc,pgc_max
        ld hl,0
pgc_max:
        ex de,hl
        pop hl
        or a
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; pg_paint: the title, the visible lines, the bottom line
pg_paint:
        ld a,A_BAR
        call API_ATTR
        ld de,0
        call API_GOTO
        ld hl,(pg_title)
        ld a,(pg_cols)
        ld b,a
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        ld hl,(pg_top)
        ld c,1                  ; the row
pp_row:
        push hl
        push bc
        ld de,(iv_n)
        or a
        sbc hl,de
        ld hl,s_iv_empty
        jr nc,pp_put            ; past the last line
        pop bc
        pop hl
        push hl
        push bc
        add hl,hl
        ld de,IV_IDX
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
pp_put:
        pop bc
        push bc
        ld d,c
        ld e,0
        call API_GOTO
        ld a,(pg_cols)
        ld b,a
        call API_PUTSN
        pop bc
        pop hl
        inc hl
        inc c
        ld a,(pg_rows)
        cp c
        jr nc,pp_row
        ld a,A_BAR              ; "Lines a-b of n" and the keys
        call API_ATTR
        ld de,IV_SCRATCH
        ld hl,s_iv_lines
        call API_STRCPY
        ld hl,(pg_top)
        inc hl
        call API_DEC16
        ld a,'-'
        ld (de),a
        inc de
        ld hl,(pg_top)
        ld a,(pg_rows)
        ld c,a
        ld b,0
        add hl,bc
        push de
        ld de,(iv_n)
        or a
        sbc hl,de
        add hl,de
        pop de
        jr c,pp_last
        ld hl,(iv_n)
pp_last:
        call API_DEC16
        ld hl,s_iv_of
        call API_STRCPY
        ld hl,(iv_n)
        call API_DEC16
        ld hl,(pg_keys)         ; the module's keys or the pager's
        ld a,h
        or l
        jr nz,pp_keys
        ld hl,s_iv_keys
pp_keys:
        call API_STRCPY
        ld a,(pg_rows)
        inc a
        ld d,a
        ld e,0
        call API_GOTO
        ld hl,IV_SCRATCH
        ld a,(pg_cols)
        ld b,a
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        jp pg_bar               ; (the bar again, pg_cr set)

s_iv_empty:
        defb 0
s_iv_lines:
        defb ' Lines ', 0
s_iv_of:
        defb ' of ', 0
s_iv_keys:
        defb '    arrows, SHIFT+arrows: page, start, end    TAB text    ESC back', 0

iv_seekok:  defb 0
iv_pos:     defs 4
iv_tgt:     defs 4
iv_wp:      defw 0
iv_ls:      defw 0
iv_n:       defw 0
pg_title:   defw 0
pg_top:     defw 0
pg_rows:    defb 0
pg_cols:    defb 0
pg_cr:      defw 0              ; the module's CR on the bar's line (HL = the line), 0 = no bar
pg_mkey:    defw 0              ; the module's other keys (A = the key, HL = the bar's line), 0 = none
pg_sel:     defw 0              ; the bar's line
pg_sfirst:  defw 0              ; the lines the bar may be on
pg_slast:   defw 0
pg_keys:    defw 0              ; the module's keys on the bottom line (0: the pager's)
