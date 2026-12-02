; Module EDIT: text editor (E in the browser, File menu). Files up to MAXTEXT bytes; CR LF, LF or CR line ends are
; kept (CR alone: the card's cfg files like mzfloader.cfg; a file with CR LF anywhere is saved with CR LF, else one
; with a lone CR with CR, else with LF).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; Gap buffer in 6000h-BFFFh (MF_DIRAREA): the text before the cursor at BUF .. gs, the text after it at ge .. BUFEND.
; Logical positions 0 .. len of the text (without the gap). Lines end with LF inside (CR of CR LF dropped and a lone
; CR made LF on load, back on save). Keys: cursor keys, SHIFT+UP / DOWN page, SHIFT+LEFT / RIGHT line start / end, SHIFT+DEL
; start of the text, characters, CR new line, DEL backspace, SHIFT+INST delete, TAB, CTRL+S save, ESC quit;
; CTRL+F or ALPHA+F finds a text (any case of a-z) from the cursor, CTRL+N or ALPHA+N the next one (2026-11-25).
; Rows 1-23 are the HW scroll area: a cursor move that shifts the view by one line scrolls and draws one row.

        include "umx.inc"

BUF         equ 6000h
BUFEND      equ 0C000h
MAXTEXT     equ BUFEND-BUF-1024 ; room for typing
ROWS_E      equ 23
COLS_E      equ 80

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA, MENU_NONE, 'E', 0
        defw mod_end-MOD_BASE
        defw ed_run, 0
        defw 0
        defb 'Edit text'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 4, 'Edit', 0       ; F4
        defs MOD_BASE+MH_LEN-$

; ---- ed_run: HL = full path, B = flags ----
ed_run:
        bit 0,b
        jr z,ed_file
        ld hl,s_nofile
        jp API_MSG
ed_file:
        ld (path),hl
        call ed_load
        ret c
        ld hl,ed_repaint
        call API_BASE
        call ed_repaint
        call API_INFO           ; text is typed: SHIFT + letter a capital (the core clears it afterwards)
        ld de,CI_KBDTEXT
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (hl),1
ed_loop:
        call API_GETKEY
        push af
        call ed_mark
        pop af
        jp c,ed_special
        cp 1Bh
        jp z,ed_quit
        cp 13h                  ; CTRL+S
        jp z,ed_save_key
        cp 06h                  ; CTRL+F
        jp z,ed_find
        cp 0Eh                  ; CTRL+N
        jp z,ed_next
        cp 0Dh
        jr z,ed_newline
        cp 08h
        jp z,ed_bs
        cp 09h
        jr z,ed_char
        cp ' '
        jr c,ed_loop
ed_char:
        call ins_char
        ld a,1                  ; the lines stay (only this one changes)
        ld (same),a
        jr ed_changed
ed_newline:
        ld a,0Ah
        call ins_char
ed_changed:
        ld a,1
        ld (modified),a
ed_redraw:
        call ed_update
        jp ed_loop

ed_special:
        cp K_STAB               ; SHIFT+TAB: a TAB too
        jr nz,eds_key
        ld a,09h
        jp ed_char
eds_key:
        cp K_ALT+'S'-'A'        ; ALPHA+S (and CTRL+S) save
        jp z,ed_save_key
        cp K_ALT+'F'-'A'        ; ALPHA+F (and CTRL+F) find
        jp z,ed_find
        cp K_ALT+'N'-'A'        ; ALPHA+N (and CTRL+N) the next one
        jp z,ed_next
        cp K_LEFT
        jr z,ek_left
        cp K_RIGHT
        jr z,ek_right
        cp K_UP
        jr z,ek_up
        cp K_DOWN
        jp z,ek_down
        cp K_PGUP
        jr z,ek_pgup
        cp K_PGDN
        jr z,ek_pgdn
        cp K_LHOME
        jr z,ek_lhome
        cp K_LEND
        jr z,ek_lend
        cp K_HOME
        jr z,ek_home
        cp K_DEL
        jp z,ek_del
        jp ed_loop
ek_left:
        ld hl,(cur)
        ld a,h
        or l
        jp z,ed_loop
        dec hl
        jr ek_go
ek_right:
        ld hl,(cur)
        ld de,(len)
        or a
        sbc hl,de
        jp z,ed_loop
        ld hl,(cur)
        inc hl
ek_go:
        call gap_to
        ld a,1                  ; a cursor move: the lines stay, the text too
        ld (same),a
        ld (curonly),a
        jp ed_redraw
ek_lhome:
        ld hl,(cur)
        call line_start
        jr ek_go
ek_lend:
        ld hl,(cur)
        call line_end
        jr ek_go
ek_home:
        ld hl,0
        jr ek_go
ek_up:
        ld b,1
        jr ek_vert_up
ek_pgup:
        ld b,ROWS_E
ek_vert_up:
        ld hl,(cur)             ; the column, then lines up
        push hl
        call line_start
        pop de
        ex de,hl
        or a
        sbc hl,de
        ld (col),hl             ; column (characters)
        ex de,hl                ; HL = line start
eu_line:
        ld a,h
        or l
        jr z,eu_done
        dec hl                  ; the previous line
        call line_start
        djnz eu_line
eu_done:
        call to_col
        jr ek_go
ek_down:
        ld b,1
        jr ek_vert_down
ek_pgdn:
        ld b,ROWS_E
ek_vert_down:
        ld hl,(cur)
        push hl
        call line_start
        pop de
        ex de,hl
        or a
        sbc hl,de
        ld (col),hl
        ex de,hl
ed_line:
        push hl
        call line_end
        ld de,(len)
        or a
        sbc hl,de
        add hl,de
        pop de
        jr z,ed_down_last       ; the last line
        inc hl
        djnz ed_line
        call to_col
        jp ek_go
ed_down_last:
        ex de,hl
        call to_col
        jp ek_go
ek_del:
        ld hl,(cur)
        ld de,(len)
        or a
        sbc hl,de
        jp z,ed_loop
        ld hl,(cur)             ; deleting a LF joins lines: the whole screen again
        call ch_at
        cp 0Ah
        jr z,ek_del1
        ld a,1
        ld (same),a
ek_del1:
        ld hl,(gap_e)           ; the byte after the gap goes
        inc hl
        ld (gap_e),hl
        ld hl,(len)
        dec hl
        ld (len),hl
        jp ed_changed
ed_bs:
        ld hl,(cur)
        ld a,h
        or l
        jp z,ed_loop
        dec hl
        push hl                 ; deleting a LF joins lines: the whole screen again
        call ch_at
        pop hl
        cp 0Ah
        jr z,ed_bs1
        ld a,1
        ld (same),a
ed_bs1:
        ld (cur),hl
        ld hl,(gap_s)
        dec hl
        ld (gap_s),hl
        ld hl,(len)
        dec hl
        ld (len),hl
        jp ed_changed

; to_col: HL = position col characters into the line starting at HL (at most its end)
to_col:
        ld bc,(col)
tc_loop:
        ld a,b
        or c
        ret z
        push hl
        push bc
        call ch_at
        pop bc
        pop hl
        jr c,tc_end
        cp 0Ah
        ret z
        inc hl
        dec bc
        jr tc_loop
tc_end:
        ret

; ins_char: A into the text at the cursor (the cursor after it)
ins_char:
        ld hl,(len)
        ld de,MAXTEXT
        or a
        sbc hl,de
        jr nc,ic_full
        ld hl,(gap_s)
        ld (hl),a
        inc hl
        ld (gap_s),hl
        ld hl,(cur)
        inc hl
        ld (cur),hl
        ld hl,(len)
        inc hl
        ld (len),hl
        ret
ic_full:
        ld hl,s_full
        jp API_MSG

; ---- the gap ----
; gap_to: the gap (and the cursor) to position HL
gap_to:
        ld de,(cur)
        or a
        sbc hl,de
        add hl,de
        ret z
        jr c,gt_left
        push hl                 ; right: HL - cur bytes from ge to gs
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,(gap_e)
        ld de,(gap_s)
        ldir
        ld (gap_e),hl
        ld (gap_s),de
        pop hl
        ld (cur),hl
        ret
gt_left:
        push hl                 ; left: cur - HL bytes before gs to the end of the gap
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,(gap_s)
        dec hl
        ld de,(gap_e)
        dec de
        lddr
        inc hl
        inc de
        ld (gap_s),hl
        ld (gap_e),de
        pop hl
        ld (cur),hl
        ret

; ch_at: A = character at position HL. CF = 1 at or past the end. Keeps BC, DE
ch_at:
        push de
        ld de,(len)
        or a
        sbc hl,de
        add hl,de
        ccf
        jr c,ca_end
        ld de,(cur)
        or a
        sbc hl,de
        add hl,de
        jr c,ca_before
        push hl                 ; after the cursor: + the gap size
        ld hl,(gap_e)
        ld de,(gap_s)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        add hl,de
ca_before:
        ld de,BUF
        add hl,de
        ld a,(hl)
        or a                    ; CF = 0
ca_end:
        pop de
        ret

; ---- CTRL+F, ALPHA+F: find a text from the cursor; CTRL+N, ALPHA+N: the next one (after the cursor) ----
ed_find:
        call find_ask
        jp c,ed_loop
        ld hl,(cur)
        jr ef_go
ed_next:
        ld a,(patlen)
        or a
        jr z,ed_find
        ld hl,(cur)
        inc hl
ef_go:
        ld (ef_start),hl
        call find_text
        jr nc,ef_found
        ld hl,(ef_start)        ; not found: from the start?
        ld a,h
        or l
        jr z,ef_none
        ld hl,s_nfq
        call nf_text
        call API_YESNO
        jp c,ed_loop
        ld hl,0
        jr ef_go
ef_none:
        ld hl,s_nf
        call nf_text
        call API_MSG
        jp ed_loop
ef_found:
        call gap_to
        ld a,1                  ; a cursor move
        ld (same),a
        ld (curonly),a
        jp ed_redraw

; find_text: the text patu from the position (ef_start) on. CF = 0 found: HL = its position; CF = 1 not found
find_text:
        ld hl,(ef_start)
        ld (ef_pos),hl
ftx_loop:
        ld hl,(ef_pos)          ; pos + length > len: not found
        ld a,(patlen)
        ld e,a
        ld d,0
        add hl,de
        ld de,(len)
        or a
        sbc hl,de
        jr z,ftx_try
        jr nc,ftx_none
ftx_try:
        ld hl,(ef_pos)
        ld de,patu
        ld a,(patlen)
        ld b,a
ftx_cmp:
        push hl
        call ch_at
        pop hl
        call upper
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,ftx_next
        inc hl
        inc de
        djnz ftx_cmp
        ld hl,(ef_pos)
        or a
        ret
ftx_next:
        ld hl,(ef_pos)
        inc hl
        ld (ef_pos),hl
        jr ftx_loop
ftx_none:
        scf
        ret

; find_ask: the text to find (pat, its upper case patu, patlen). CF = 1 ESC or empty
find_ask:
        ld ix,fwin
        call API_WIN_OPEN
        ld a,(ix+W_ROW)
        add a,3
        ld d,a
        ld a,(ix+W_COL)
        add a,3
        ld e,a
        ld hl,pat
        ld b,PATMAX
        ld c,FW_W-6
        call API_INPUT
        push af
        call API_WIN_CLOSE
        pop af
        ret c
        ld hl,pat
        ld de,patu
        ld b,0
fak_upper:
        ld a,(hl)
        or a
        jr z,fak_end
        call upper
        ld (de),a
        inc hl
        inc de
        inc b
        jr fak_upper
fak_end:
        ld a,b
        ld (patlen),a
        or a
        ret nz                  ; (CF = 0)
        scf
        ret

; nf_text: qbuf = "TEXT" + the string HL. HL = qbuf
nf_text:
        push hl
        ld de,qbuf
        ld a,'"'
        ld (de),a
        inc de
        ld hl,pat
        call API_STRCPY
        ld a,'"'
        ld (de),a
        inc de
        pop hl
        call API_STRCPY
        ld hl,qbuf
        ret

upper:
        cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

PATMAX      equ 31
FW_W        equ 60
fwin:
        defb 9, 0+(80-FW_W)/2, 6, FW_W
        defw s_ftitle, fw_draw
fw_draw:
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_fask
        jp API_PUTS

; line_start: HL = start of the line holding position HL. CPDR backwards over the text after the gap, then over
; the text before it (21 cycles a byte; by ch_at about 100). Keeps BC, DE
line_start:
        push bc
        push de
        call ls_find
        pop de
        pop bc
        ret
ls_find:
        ld a,h
        or l
        ret z
        ld de,(cur)
        or a
        sbc hl,de
        add hl,de
        jr c,ls_before          ; pos <= cur: the characters before it lie before the gap
        jr z,ls_before
        push hl                 ; pos > cur: pos - 1 down to cur after the gap (pos - cur bytes)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        dec hl
        ld de,(gap_e)
        add hl,de
        ld a,0Ah
        cpdr
        pop de
        jr nz,ls_gap
        inc hl                  ; the LF at HL + 1: the line starts after it
        inc hl
        ld de,(gap_e)
        or a
        sbc hl,de
        ld de,(cur)
        add hl,de
        ret
ls_gap:
        ld hl,(cur)             ; none after the gap: on before it from cur
ls_before:
        ld a,h                  ; pos - 1 down to 0 (pos bytes)
        or l
        ret z
        ld b,h
        ld c,l
        ld de,BUF-1
        add hl,de
        ld a,0Ah
        cpdr
        jr nz,ls_zero
        inc hl
        inc hl
        ld de,BUF
        or a
        sbc hl,de
        ret
ls_zero:
        ld hl,0
        ret

; line_end: HL = position of the LF ending the line at HL (or the end of the text). CPIR over the text before the
; gap, then after it. Keeps BC, DE
line_end:
        push bc
        push de
        call le_find
        pop de
        pop bc
        ret
le_find:
        ld de,(cur)
        or a
        sbc hl,de
        add hl,de
        jr nc,le_after
        push hl                 ; pos < cur: pos .. cur - 1 before the gap
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld de,BUF
        add hl,de
        ld a,0Ah
        cpir
        jr nz,le_gap
        dec hl                  ; the LF at HL - 1
        ld de,BUF
        or a
        sbc hl,de
        ret
le_gap:
        ld hl,(cur)
le_after:
        push hl                 ; pos >= cur: pos .. len - 1 after the gap
        ex de,hl
        ld hl,(len)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        jr c,le_end             ; past the end: len
        ld a,b
        or c
        ret z                   ; the end of the text
        ld de,(cur)
        or a
        sbc hl,de
        ld de,(gap_e)
        add hl,de
        ld a,0Ah
        cpir
        jr nz,le_end
        dec hl
        ld de,(gap_e)
        or a
        sbc hl,de
        ld de,(cur)
        add hl,de
        ret
le_end:
        ld hl,(len)
        ret

; ---- the view: top line and horizontal scroll so that the cursor is seen ----
ed_view:
        ld hl,(cur)             ; the cursor above the top: its line on top
        call line_start
        ld de,(top)
        or a
        sbc hl,de
        add hl,de
        jr nc,ev_below
        ld (top),hl
        jr ev_hscroll
ev_below:                       ; at most ROWS_E - 1 lines between the top and the cursor's line
        ld (curline),hl
        ld hl,(top)
        ld b,0
ev_c1:
        ld de,(curline)
        or a
        sbc hl,de
        add hl,de
        jr z,ev_hscroll         ; the cursor's line is on the screen
        call line_end
        inc hl
        inc b
        ld a,b
        cp ROWS_E
        jr c,ev_c1
        ld hl,(curline)         ; further: the cursor's line to the last row, the top ROWS_E - 1 lines above it
        ld b,ROWS_E-1
ev_back:
        ld a,h
        or l
        jr z,ev_top
        dec hl
        call line_start
        djnz ev_back
ev_top:
        ld (top),hl
ev_hscroll:
        call cur_dcol           ; display column of the cursor
        ld de,(hscroll)
        or a
        sbc hl,de
        add hl,de
        jr c,ev_left
        push hl
        ld de,COLS_E-1
        ld hl,(hscroll)
        add hl,de
        pop de
        or a
        sbc hl,de               ; hscroll + 79 - dcol < 0: right
        ret nc
        ex de,hl
        jr ev_set
ev_left:
ev_set:
        ld de,40                ; the cursor in the middle (or column 0)
        or a
        sbc hl,de
        jr nc,ev_set1
        ld hl,0
ev_set1:
        ld a,l                  ; a multiple of 8
        and 0F8h
        ld l,a
        ld (hscroll),hl
        ret

; cur_dcol: HL = display column of the cursor (TABs to multiples of 8)
cur_dcol:
        ld hl,(cur)
        call line_start
        ld de,0
cd_loop:
        push de
        ld de,(cur)
        or a
        sbc hl,de
        add hl,de
        pop de
        jr z,cd_end
        push hl
        call ch_at
        pop hl
        inc hl
        inc de
        cp 09h
        jr nz,cd_loop
        ld a,e
        add a,7
        and 0F8h
        ld e,a
        jr nc,cd_loop
        inc d
        jr cd_loop
cd_end:
        ex de,hl
        ret

; ---- drawing ----
ed_repaint:
        call API_CLS            ; (no scroll)
        ld de,1*256+ROWS_E      ; the text rows scroll
        call API_SCROLL_AREA
        call hd_reset
        call rw_reset
        call ed_view
        call ed_draw
        ld de,24*256
        call API_GOTO
        ld a,A_REV
        call API_ATTR
        ld hl,s_keys
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

ed_draw:
        call ed_head
        ld hl,(top)
        ld b,1
edr_row:
        push bc
        call draw_row           ; row B from the line at HL; HL = the next line
        pop bc
        inc b
        ld a,b
        cp ROWS_E+1
        jr c,edr_row
        jp draw_cursor

; draw_row: row B shows the line starting at HL (only as far as the old or the new text reaches, rw_put).
; Out: HL = start of the next line
draw_row:
        push bc
        call fmt_line
        pop bc
        push hl
        ld d,b
        ld hl,lbuf
        call rw_put
        pop hl
        ret

; cursor_row: B = screen row of the cursor's line, HL = its start (the cursor must be on the screen)
cursor_row:
        ld hl,(cur)
        call line_start
        ld de,(top)
        ld b,1
cr_loop:
        or a
        sbc hl,de
        add hl,de
        ret z
        push hl
        ex de,hl
        call line_end
        inc hl
        ex de,hl
        pop hl
        inc b
        jr cr_loop

; draw_cursor: the cell under the cursor inverted (the row must show it plain)
draw_cursor:
        call cursor_row
        push bc
        call cur_dcol
        ld de,(hscroll)
        or a
        sbc hl,de
        pop bc
        ld d,b
        ld e,l
        call rw_mark            ; a later redraw of the row covers the cell
        ld b,1
        jp API_INVERT

; ed_mark: before a key: the view, the cursor's row, line and column; same = curonly = 0
ed_mark:
        xor a
        ld (same),a
        ld (curonly),a
        ld hl,(top)
        ld (old_top),hl
        ld hl,(hscroll)
        ld (old_hs),hl
        call cursor_row
        ld (old_ls),hl
        ld a,b
        ld (old_row),a
        call cur_dcol
        ld de,(hscroll)
        or a
        sbc hl,de
        ld a,l
        ld (old_col),a
        ret

; ed_update: after a key: the whole screen, or only the old and the new row of the cursor when the view and the
; lines stayed (typing must be quick: a key pressed during a long drawing would be lost). A view moved by one line
; (cursor up or down past the edge) scrolls the rows by the HW scroll and draws the new row only
ed_update:
        call ed_view
        ld a,(same)
        or a
        jp z,eu_full
        ld hl,(hscroll)
        ld de,(old_hs)
        or a
        sbc hl,de
        jp nz,eu_full
        ld hl,(top)
        ld de,(old_top)
        or a
        sbc hl,de
        jr z,eu_rows
        jr c,eu_back            ; the top went up
        ld hl,(old_top)         ; one line down: the top is the line after the old top
        call line_end
        inc hl
        ld de,(top)
        or a
        sbc hl,de
        jp nz,eu_full
        ld a,1                  ; the rows one up, the last row is new
        call API_SCROLL
        ld a,1
        call rw_scroll
        ld hl,old_row
        dec (hl)
        ld hl,(top)             ; the line at the last row: ROWS_E - 1 lines below the top
        ld b,ROWS_E-1
eu_skip:
        push bc
        call line_end
        inc hl
        pop bc
        djnz eu_skip
        ld b,ROWS_E
        call draw_row
        jr eu_rows
eu_back:
        ld hl,(top)             ; one line up: the old top is the line after the top
        call line_end
        inc hl
        ld de,(old_top)
        or a
        sbc hl,de
        jr nz,eu_full
        ld a,0FFh               ; the rows one down, the first row is new
        call API_SCROLL
        ld a,0FFh
        call rw_scroll
        ld hl,old_row
        inc (hl)
        ld hl,(top)
        ld b,1
        call draw_row
eu_rows:
        call ed_head
        ld a,(curonly)
        or a
        jr z,eu_text
        ld a,(old_row)          ; only the cursor moved: its old cell back (when still on the screen), the new
        or a                    ; one inverted; no row drawn
        jr z,eu_cur
        cp ROWS_E+1
        jr nc,eu_cur
        ld d,a
        ld a,(old_col)
        ld e,a
        ld b,1
        call API_INVERT
eu_cur:
        jp draw_cursor
eu_text:
        ld a,(old_row)          ; the text changed: the old cursor row (when still on the screen and another one)
        or a
        jr z,eu_new
        cp ROWS_E+1
        jr nc,eu_new
        ld (eu_old),a
        call cursor_row
        ld a,(eu_old)
        cp b
        jr z,eu_new
        ld b,a
        ld hl,(old_ls)
        call draw_row
eu_new:
        call cursor_row
        call draw_row
        jp draw_cursor
eu_full:
        jp ed_draw

; fmt_line: the display of the line at HL (TABs expanded, from column hscroll, 80 characters) into lbuf.
;           Out: HL = start of the next line (len + 1 past the end).
;           Without a horizontal scroll (the usual case) it reads the gap buffer directly: about 60 cycles a
;           character, then CPIR to the LF past column 79 (by ch_at and fl_store about 250)
fmt_line:
        push hl
        ld hl,(hscroll)
        ld a,h
        or l
        pop hl
        jp nz,fmt_slow
        push hl                 ; spaces first
        ld hl,lbuf
        ld (hl),' '
        ld de,lbuf+1
        ld bc,COLS_E-1
        ldir
        xor a
        ld (de),a
        ld (ff_seg),a
        pop hl
        push hl                 ; past the end (len + 1, the rows under a short text): an empty row. Else the
        ex de,hl                ; count len - pos would be FFFFh and the row would show the memory past the text
        ld hl,(len)
        or a
        sbc hl,de
        pop hl
        ret c
        ld de,(cur)             ; the part before the gap: pos .. cur - 1 at BUF + pos
        or a
        sbc hl,de
        add hl,de
        jr nc,ff_after
        push hl
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld de,BUF
        add hl,de
        jr ff_go
ff_after:
        call ff_seg1
ff_go:
        ld de,lbuf
ff_loop:
        ld a,b
        or c
        jr z,ff_next
        ld a,(hl)
        inc hl
        dec bc
        cp 0Ah
        jr z,ff_lf
        cp 09h
        jr z,ff_tab
        cp 20h
        jr nc,ff_put
        ld a,'.'
ff_put:
        ld (de),a
        inc de
ff_col:
        ld a,e
        sub low lbuf
        cp COLS_E
        jr c,ff_loop
        ld a,b                  ; past column 79: the LF by CPIR
        or c
        jr z,ff_next2
        ld a,0Ah
        cpir
        jr z,ff_lf
ff_next2:
        ld a,(ff_seg)
        or a
        jr nz,ff_end
        call ff_seg1_cur
        jr ff_col
ff_tab:
        ld a,e                  ; spaces (already there) to the next multiple of 8: DE = lbuf + that column
        sub low lbuf
        or 7
        inc a
        push hl
        ld e,a
        ld d,0
        ld hl,lbuf
        add hl,de
        ex de,hl
        pop hl
        jr ff_col
ff_next:
        ld a,(ff_seg)           ; the end of the part before the gap: on after it; of the text: the end
        or a
        jr nz,ff_end
        call ff_seg1_cur
        jr ff_loop
ff_end:
        ld hl,(len)
        inc hl
        ret
ff_lf:
        ld a,(ff_seg)           ; HL past the LF: the logical position
        or a
        jr nz,ff_lf1
        ld de,BUF
        or a
        sbc hl,de
        ret
ff_lf1:
        ld de,(gap_e)
        or a
        sbc hl,de
        ld de,(cur)
        add hl,de
        ret
; ff_seg1_cur / ff_seg1: the part after the gap from cur / from position HL (>= cur): HL = its address,
; BC = the bytes to the end of the text. Keeps DE (ff_seg1_cur)
ff_seg1_cur:
        ld hl,(cur)
ff_seg1:
        push de
        ld a,1
        ld (ff_seg),a
        push hl
        ex de,hl
        ld hl,(len)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld de,(cur)
        or a
        sbc hl,de
        ld de,(gap_e)
        add hl,de
        pop de
        ret

; fmt_slow: fmt_line with a horizontal scroll (by ch_at, the columns before hscroll skipped)
fmt_slow:
        ld de,lbuf              ; spaces first
        ld b,COLS_E
        ld a,' '
fl_clear:
        ld (de),a
        inc de
        djnz fl_clear
        xor a
        ld (de),a
        ld bc,0                 ; display column
fl_char:
        push hl
        call ch_at
        pop hl
        jr c,fl_end
        inc hl
        cp 0Ah
        ret z
        cp 09h
        jr z,fl_tab
        cp 20h
        jr nc,fl_put
        ld a,'.'
fl_put:
        call fl_store
        inc bc
        jr fl_char
fl_tab:
        ld a,' '
        call fl_store
        inc bc
        ld a,c
        and 7
        jr nz,fl_tab
        jr fl_char
fl_end:
        inc hl
        ret
; fl_store: A at display column BC (if it is in the shown part)
fl_store:
        push hl
        push de
        push af
        ld h,b
        ld l,c
        ld de,(hscroll)
        or a
        sbc hl,de
        jr c,fs_out
        ld a,h
        or a
        jr nz,fs_out
        ld a,l
        cp COLS_E
        jr nc,fs_out
        ld de,lbuf
        add hl,de
        pop af
        ld (hl),a
        pop de
        pop hl
        ret
fs_out:
        pop af
        pop de
        pop hl
        ret

ed_head:
        ld de,lbuf
        ld hl,s_edit
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 39                  ; the text ends left of the clock (columns 72-79)
        jr c,eh_path
        ld c,a
        ld b,0
        add hl,bc
eh_path:
        call API_STRCPY
        ld hl,s_len
        call API_STRCPY
        ld hl,(len)
        call API_DEC16
        ld hl,s_bytes
        call API_STRCPY
        ld a,(modified)
        or a
        jr z,eh_end
        ld hl,s_mod
        call API_STRCPY
eh_end:
        xor a
        ld (de),a
        ld hl,lbuf
        jp hd_draw              ; only where it changed

; ---- file ----
; ed_load: the file into the buffer (CR of CR LF dropped). Out: CF = 1 not loaded (message shown)
ed_load:
        ld hl,(path)
        ld a,FA_READ
        call API_FOPEN
        jp c,el_err
        ld hl,size
        call API_FSIZE
        ld hl,(size+2)
        ld a,h
        or l
        jr nz,el_big
        ld hl,(size)
        ld de,MAXTEXT
        or a
        sbc hl,de
        jr nc,el_big
        ld bc,(size)
        ld hl,BUF
        call API_FREAD
        call API_FCLOSE
        ld hl,BUF               ; CR LF -> LF
        ld de,BUF
        ld bc,(size)
        xor a
        ld (crlf),a
el_conv:
        ld a,b
        or c
        jr z,el_done
        ld a,(hl)
        inc hl
        dec bc
        cp 0Dh
        jr nz,el_store
        ld a,b                  ; CR followed by LF: drop the CR
        or c
        jr z,el_cr
        ld a,(hl)
        cp 0Ah
        jr nz,el_cr
        ld a,(crlf)             ; CR LF seen: the CR dropped, the LF follows
        or 1
        ld (crlf),a
        jr el_conv
el_cr:
        ld a,(crlf)             ; a lone CR seen: a line end
        or 2
        ld (crlf),a
        ld a,0Ah
el_store:
        ld (de),a
        inc de
        jr el_conv
el_done:
        ld (gap_s),de
        ex de,hl
        ld de,BUF
        or a
        sbc hl,de
        ld (len),hl
        ld (cur),hl             ; the cursor at the end first, then to the start
        ld hl,BUFEND
        ld (gap_e),hl
        ld hl,0
        ld (top),hl
        ld (hscroll),hl
        xor a
        ld (modified),a
        ld hl,0
        call gap_to
        or a
        ret
el_big:
        call API_FCLOSE
        ld hl,s_big
        call API_MSG
        scf
        ret
el_err:
        ld hl,s_err
        call API_MSG
        scf
        ret

; ed_save: write the text (LF -> CR LF when the file had it). Out: CF = 1 error (message shown)
ed_save:
        ld hl,(path)
        ld a,FA_READ+FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        jr c,es_err
        ld hl,0
es_char:
        push hl
        call ch_at
        pop hl
        jr c,es_end
        inc hl
        cp 0Ah
        jr nz,es_put
        ld a,(crlf)
        rrca                    ; bit 0: CR LF
        jr c,es_crlf
        rrca                    ; bit 1: CR
        ld a,0Ah
        jr nc,es_put
        ld a,0Dh
        jr es_put
es_crlf:
        ld a,0Dh
        out (UC_DATA),a
        ld a,0Ah
es_put:
        out (UC_DATA),a
        jr es_char
es_end:
        call API_FCLOSE
        jr c,es_err
        xor a
        ld (modified),a
        ret
es_err:
        ld hl,s_werr
        call API_MSG
        scf
        ret

ed_save_key:
        call ed_save
        jp ed_redraw

ed_quit:
        ld a,(modified)
        or a
        ret z
        ld hl,s_ask
        ld de,s_ask_keys
        call API_DLG_OPEN
        call API_CHOOSE         ; (Yes marked: CR saves; the arrows, a joystick)
        cp 1Bh
        jr z,eq_back
        cp 'N'
        jr z,eq_discard
        call API_WIN_CLOSE
        call ed_save
        jp c,ed_loop
        ret
eq_discard:
        jp API_WIN_CLOSE
eq_back:
        call API_WIN_CLOSE
        jp ed_loop

s_nofile:
        defb 'Select a file to edit.', 0
s_big:
        defb 'The file is too big to edit (23 KB at most).', 0
s_err:
        defb 'Cannot read the file.', 0
s_werr:
        defb 'Cannot write the file.', 0
s_full:
        defb 'The text is full.', 0
        include "head.inc"
RW_FIRST    equ 1
RW_LAST     equ ROWS_E
        include "rows.inc"

s_edit:
        defb ' EDIT ', 0
s_len:
        defb '   ', 0
s_bytes:
        defb ' bytes', 0
s_mod:
        defb '  *modified*', 0
s_keys:
        defb 'ESC quit  ALPHA+S save  ALPHA+F find, N next  DEL backspace  SHIFT+INST delete', 0
s_ftitle:
        defb 'Find', 0
s_fask:
        defb 'Find the text (any case):', 0
s_nf:
        defb ' not found.', 0
s_nfq:
        defb ' not found to the end.', 0Dh
        defb 'Search from the start?', 0
s_ask:
        defb 'The text has changed. Save it?', 0
s_ask_keys:
        defb '[Y]es   [N]o   ESC = back', 0

path:       defw 0
pat:        defs PATMAX+1       ; the search: the text, its upper case, its length
patu:       defs PATMAX+1
patlen:     defb 0
ef_start:   defw 0
ef_pos:     defw 0
qbuf:       defs PATMAX+48
size:       defs 4
len:        defw 0
cur:        defw 0
gap_s:         defw 0
gap_e:         defw 0
top:        defw 0
hscroll:    defw 0
col:        defw 0
curline:    defw 0
modified:   defb 0
same:       defb 0
old_top:    defw 0
old_hs:     defw 0
old_ls:     defw 0
old_row:    defb 0
old_col:    defb 0              ; the cursor's screen column before the key
curonly:    defb 0              ; 1 = the key only moved the cursor (the text is the same)
eu_old:     defb 0
ff_seg:     defb 0              ; fmt_line: 0 = before the gap, 1 = after it
crlf:       defb 0              ; line ends of the file: bit 0 CR LF, bit 1 a lone CR (none: LF)
lbuf:       defs COLS_E+2

mod_end:
