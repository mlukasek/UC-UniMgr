; Screen driver of the MZ-800 640x200 mode: 80 x 25 cells of 8x8 pixels (docs/vyvoj.md, Obrazovka).
;
; CPU view of the VRAM in the 640 mode: 80 bytes per pixel line, a cell (row r, column c) is the 8 bytes at
; 8000h + r*640 + c + line*80; bit 0 = leftmost pixel (the CG-ROM glyphs are stored the same way).
; Text is drawn into plane I. With the VRAM extension (MZ-1R25) the mode is 640x200 in 4 colours and plane III
; adds the colour: palette code = plane III * 2 + plane I.
;
; The VRAM is mapped only while drawing (vram_on / vram_off); texts are copied to linebuf first, so a caller may
; pass a string from anywhere, also from 8000h-BFFFh.

COLS        equ 80
ROWS        equ 25
ROW_BYTES   equ 640             ; 8 pixel lines of 80 bytes

; attributes (scr_attr)
A_NORM      equ 0               ; text: colour 1 (white) on 0
A_BAR       equ 1               ; selection bar: inverse (as V2.11b)
A_HI        equ 2               ; highlighted text: colour 3 (yellow) on 0 (mono: as A_NORM)
A_REV       equ 3               ; reverse (clock, hotkeys): inverse
A_RED       equ 4               ; warning: colour 2 (red) on 0 (mono: as A_NORM)
A_EDIT      equ 5               ; a field being edited: colour 0 on 3 (black on yellow; mono: as A_NORM)
A_XRED      equ 6               ; red over what is there (a cross over a pictogram; plane I under it cleared; mono: OR)
A_XCLR      equ 7               ; clears what is under the set pixels (the edge of the cross)

PL_I        equ 01h             ; WF / RF plane bits
PL_III      equ 04h

; palette (IGRB) as Unicard Manager V2.11b: black, white, red (the logos), yellow (logo over text, highlight)
PAL_C0      equ 00h
PAL_C1      equ 0Fh
PAL_C2      equ 02h
PAL_C3      equ 06h
PAL_M0      equ 00h
PAL_M1      equ 0Fh

; ---- vram_on / vram_off: map the VRAM at 8000h (the CG-ROM stays off) / unmap it. Keep all but AF ----
vram_on:
        in a,(P_BANK0)          ; CG-ROM at 1000h and VRAM at 8000h ...
        out (P_BANK0),a         ; ... RAM at 1000h again, the VRAM stays
        ret

vram_off:
        in a,(P_BANK1)
        ret

scroll_regs:                    ; value, register
        defb 0, SR_SOF1, 0, SR_SOF2, 7Dh, SR_SW, 0, SR_SSA, 7Dh, SR_SEA

; ---- HW scroll (sm800 4-2-5) ----
; The GDG converts the VRAM addresses of the display and of the CPU alike: the drawing routines need no change,
; a row address is always that row on the screen. A scroll moves the rows of the area by one, the row moved in
; at the other end shows old data until the caller draws it.
; Registers: SSA, SEA, SW step 5 = one row (8 pixel lines); SOF step 5 = one pixel line, 40 = one row.

; ---- scr_noscroll: no scroll: SOF 0 first (must be 0 before the area changes), then the whole screen. Keeps DE ----
scr_noscroll:
        ld hl,scroll_regs
        ld b,5
sn_loop:
        push bc
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld c,P_SCROLL
        out (c),a
        pop bc
        djnz sn_loop
        ld hl,0
        ld (scr_sof),hl
        ld (scr_sofmax),hl
        ret

; ---- scr_scroll_area: rows D..E (E > D) become the scroll area, offset 0. Keeps BC, DE, HL ----
; With an offset set before, the rows of the old area jump back: the caller redraws them.
scr_scroll_area:
        push bc
        push de
        push hl
        call scr_noscroll
        ld a,d
        ld (scr_srow),a
        ld a,e
        sub d
        inc a                   ; rows
        ld l,a
        ld h,0
        add hl,hl               ; sofmax = rows * 40
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        ld (scr_sofmax),hl
        ld a,e
        sub d
        inc a
        call mul5
        ld h,a                  ; SW
        ld a,d
        call mul5
        ld l,a                  ; SSA
        ld a,e
        inc a
        call mul5               ; SEA
        ld c,P_SCROLL
        ld b,SR_SW
        out (c),h
        ld b,SR_SSA
        out (c),l
        ld b,SR_SEA
        out (c),a
        pop hl
        pop de
        pop bc
        ret

; mul5: A = A * 5. Uses B
mul5:   ld b,a
        add a,a
        add a,a
        add a,b
        ret

; ---- scr_scroll: A = 1: the rows of the area one up (the first goes to the last), A = FFh: one down. Waits for
; the vertical blanking, sets the offset. Nothing without an area. Keeps BC, DE, HL ----
scr_scroll:
        push bc
        push de
        push hl
        ld e,a
        ld hl,(scr_sofmax)
        ld a,h
        or l
        jr z,ssc_end
        ex de,hl                ; DE = sofmax, L = direction
        ld a,l
        ld hl,(scr_sof)
        ld bc,40
        or a
        jp m,ssc_down
        add hl,bc               ; up: + 40, from sofmax on - sofmax
        or a
        sbc hl,de
        jr nc,ssc_set
        add hl,de
        jr ssc_set
ssc_down:
        or a                    ; down: - 40, below 0 + sofmax
        sbc hl,bc
        jr nc,ssc_set
        add hl,de
ssc_set:
        ld (scr_sof),hl
        in a,(P_DMD)            ; the offset in the blanking (no torn frame): at once while it still runs (a key read
        bit VBLN_BIT,a          ; at its start), else at the next one
        call nz,frame_wait
        ld hl,(scr_sof)
        ld c,P_SCROLL
        ld b,SR_SOF1
        out (c),l
        ld b,SR_SOF2
        out (c),h
ssc_end:
        pop hl
        pop de
        pop bc
        ret

; ---- scr_cls: clear the whole screen (both planes), no scroll, cursor home ----
scr_cls:
        call scr_noscroll
        call vram_on
        ld a,WF_REPLACE+PL_I+PL_III
        out (P_WF),a
        ld hl,VRAM
        ld de,VRAM+1
        ld bc,ROWS*ROW_BYTES-1
        ld (hl),0
        ldir
        call vram_off
        xor a
        ld (scr_row),a
        ld (scr_col),a
        ret

; ---- scr_clear_rows: rows D..E (E >= D) cleared in both planes (a block fill of the VRAM). The cursor stays ----
scr_clear_rows:
        ld a,e
        sub d
        inc a
        ld c,a                  ; C = rows
        ld hl,(scr_col)
        push hl
        ld e,0
        ld (scr_col),de
        call scr_cell_addr      ; HL = the first cell of row D
        pop de
        ld (scr_col),de
        push hl
        ld l,0                  ; BC = rows * 640 - 1 = rows * 512 + rows * 128 - 1
        ld h,c
        add hl,hl
        ld a,c
        rrca
        ld b,a
        and 80h
        add a,l
        ld l,a
        ld a,b
        and 7Fh
        adc a,h
        ld h,a
        dec hl
        ld b,h
        ld c,l
        pop hl
        call vram_on
        ld a,WF_REPLACE+PL_I+PL_III
        out (P_WF),a
        ld (hl),0
        ld d,h
        ld e,l
        inc de
        ldir
        jp vram_off

; ---- scr_goto: cursor to row D, column E. Keeps all ----
scr_goto:
        ld (scr_col),de         ; scr_col, scr_row
        ret

; ---- scr_cell_addr: HL = VRAM address of the cell at the cursor. Keeps BC, DE ----
scr_cell_addr:
        push de
        ld de,(scr_col)         ; E = column, D = row
        ld h,d                  ; HL = row * 640 = row * 512 + row * 128
        ld l,0
        add hl,hl
        ld a,d
        rrca                    ; row * 128 = row << 7: low byte = row bit 0 into bit 7
        ld e,a
        and 80h
        ld l,a                  ; l was 0
        ld a,e
        and 7Fh
        add a,h
        ld h,a
        ld a,(scr_col)
        add a,l
        ld l,a
        jr nc,sca_1
        inc h
sca_1:
        ld a,h
        add a,high VRAM
        ld h,a
        pop de
        ret

; ---- scr_putc: draw character A at the cursor with scr_attr, cursor right. Keeps BC, DE, HL ----
scr_putc:
        push hl
        push de
        push bc
        ld (linebuf),a
        ld hl,linebuf
        ld b,1
        call scr_draw
        pop bc
        pop de
        pop hl
        ret

; ---- scr_puts: draw the string at HL (ends with 00h) at the cursor, at most to the end of the row.
;      Out: HL past the 00h (or past the last drawn character when the row ended). Keeps BC, DE ----
scr_puts:
        push de
        push bc
        ld de,linebuf
        ld a,(scr_col)
        cpl
        add a,COLS+1            ; room in the row = COLS - col
        ld c,a
        ld b,0
        or a
        jr z,sp_go              ; cursor past the row end: nothing to draw
sp_copy:
        ld a,(hl)
        inc hl
        or a
        jr z,sp_go
        ld (de),a
        inc de
        inc b
        dec c
        jr nz,sp_copy
sp_go:
        push hl
        ld hl,linebuf
        call scr_draw
        pop hl
        pop bc
        pop de
        ret

; ---- scr_putsn: draw B characters from HL (00h ends early) and pad with spaces to B. Keeps BC, DE, HL ----
scr_putsn:
        ld a,b
        or a
        ret z
        push hl
        push de
        push bc
        ld de,linebuf
        ld c,b
spn_copy:
        ld a,(hl)
        or a
        jr z,spn_pad
        inc hl
        ld (de),a
        inc de
        djnz spn_copy
        jr spn_go
spn_pad:
        ld a,' '
spn_pad1:
        ld (de),a
        inc de
        djnz spn_pad1
spn_go:
        ld b,c
        ld hl,linebuf
        call scr_draw
        pop bc
        pop de
        pop hl
        ret

; ---- scr_spaces: B spaces at the cursor. Keeps BC, DE, HL ----
scr_spaces:
        push hl
        ld hl,spc_empty
        call scr_putsn
        pop hl
        ret
spc_empty:
        defb 0

; ---- scr_draw: draw B (1-80) characters from linebuf (HL) at the cursor with scr_attr, cursor right.
;      The row is clipped at the right edge. ----
scr_draw:
        ld a,b
        or a
        ret z
        ld a,(scr_col)          ; clip: B = min(B, COLS - col)
        cp COLS
        ret nc
        cpl
        add a,COLS+1
        cp b
        jr nc,sd_noclip
        ld b,a
sd_noclip:
        push hl
        call scr_cell_addr      ; HL = VRAM cell
        ex de,hl                ; DE = VRAM cell
        pop hl                  ; HL = text
        ld a,(scr_col)
        add a,b
        ld (scr_col),a
        call vram_on
        ld a,(scr_attr)         ; attribute -> WF and the XOR of the glyph bytes
        add a,a
        ld c,a
        ld a,(scr_color)
        or a
        ld a,c
        jr z,sd_mono
        add a,2*8               ; colour table
sd_mono:
        push hl
        ld hl,attr_tab
        add a,l
        ld l,a
        jr nc,sd_tab
        inc h
sd_tab:
        ld a,(hl)
        out (P_WF),a
        inc hl
        ld c,(hl)
        pop hl
        call sd_pass
        jp vram_off

attr_tab:                       ; WF, XOR: mono A_NORM .. A_XCLR, then colour
        defb WF_REPLACE+PL_I, 0, WF_REPLACE+PL_I, 0FFh, WF_REPLACE+PL_I, 0, WF_REPLACE+PL_I, 0FFh
        defb WF_REPLACE+PL_I, 0, WF_REPLACE+PL_I, 0, WF_OR+PL_I, 0, WF_RESET+PL_I, 0
        defb WF_REPLACE+PL_I, 0, WF_REPLACE+PL_I, 0FFh, WF_REPLACE+PL_I+PL_III, 0, WF_REPLACE+PL_I, 0FFh
        defb WF_REPLACE+PL_III, 0, WF_REPLACE+PL_I+PL_III, 0FFh, WF_PSET+PL_III, 0, WF_RESET+PL_I+PL_III, 0

; sd_pass: B (1-80) characters from HL into the cells from DE; C = 0: the glyphs, else inverted. The font is
; line-major (FONT + line * 256 + code, font.asm): each of the 8 pixel lines is one run over the text through an
; 8 times unrolled loop, entered at the block for B mod 8. The page of each line comes from the table scr_fontp
; (API_FONT: a module's bold, italic, underlined font; 0 = font_std). The operands marked SMC are set here (the code
; is in RAM). About 40 cycles a byte (glyph-major with a loop per character: 75). Uses AF, BC, DE, HL
sd_pass:
        ld (sdp_text+1),hl      ; SMC: the text
        ld a,l
        add a,b
        ld (sdp_end+1),a        ; SMC: low byte of the text end (B < 256: no false match in between)
        ld (sdpi_end+1),a
        ld a,COLS
        sub b
        ld (sdp_step+1),a       ; SMC: from the end of a pixel line to the start of the next
        ld a,b                  ; blocks skipped at the entry: (8 - B mod 8) mod 8
        neg
        and 7
        ld l,a
        ld h,0
        ld a,c
        or a
        jr nz,sdp_einv
        ld b,h                  ; normal: sdp_norm + skip * 6
        ld c,l
        add hl,hl
        add hl,bc
        add hl,hl
        ld bc,sdp_norm
        jr sdp_eset
sdp_einv:
        ld b,h                  ; inverse: sdp_inv + skip * 7
        ld c,l
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,bc
        ld bc,sdp_inv
sdp_eset:
        add hl,bc
        ld (sdp_jump+1),hl      ; SMC: the entry
        ld hl,(scr_fontp)       ; the pages of the 8 pixel lines (0: the core's font)
        ld a,h
        or a
        jr nz,sdp_font
        ld hl,font_std
sdp_font:
        ld (sdp_page+1),hl      ; SMC: the page of the first line
        ld a,l
        add a,8
        ld (sdp_last+1),a       ; SMC: the low byte past the table
sdp_line:
sdp_page:
        ld a,(0)                ; SMC: the page of this line
        ld h,a                  ; H = font page, L = character code
sdp_text:
        ld bc,0                 ; SMC: the text
sdp_jump:
        jp 0                    ; SMC: into the unrolled loop
sdp_norm:
        rept 8
        ld a,(bc)
        ld l,a
        ld a,(hl)
        ld (de),a
        inc bc
        inc de
        endm
        ld a,c
sdp_end:
        cp 0                    ; SMC: the text end
        jp nz,sdp_norm
sdp_next:
        ld a,e                  ; DE to the next pixel line
sdp_step:
        add a,0                 ; SMC: 80 - B
        ld e,a
        jr nc,sdp_n1
        inc d
sdp_n1:
        ld hl,(sdp_page+1)      ; the next line's page
        inc hl
        ld (sdp_page+1),hl
        ld a,l
sdp_last:
        cp 0                    ; SMC: past line 7
        jr nz,sdp_line
        ret
font_std:                       ; the pages of the core's font
        defb FONT/256, FONT/256+1, FONT/256+2, FONT/256+3, FONT/256+4, FONT/256+5, FONT/256+6, FONT/256+7
sdp_inv:
        rept 8
        ld a,(bc)
        ld l,a
        ld a,(hl)
        cpl
        ld (de),a
        inc bc
        inc de
        endm
        ld a,c
sdpi_end:
        cp 0                    ; SMC: the text end
        jp nz,sdp_inv
        jp sdp_next

; ---- scr_invert: B cells (1-80) from row D, column E inverted in place (plane I XOR FFh): a selection bar on or
;      off without drawing the text again (the inverse of A_NORM is A_BAR; plane III stays). The cursor stays.
;      13 cycles a byte (an unrolled run entered for B): a slot of 40 cells in about 1.3 ms. Keeps BC, DE, HL ----
scr_invert:
        push hl
        push de
        push bc
        ld hl,(scr_col)
        push hl
        ld (scr_col),de
        call scr_cell_addr      ; HL = the first cell
        pop de
        ld (scr_col),de         ; the cursor back
        push hl
        ld a,COLS               ; SMC: the entry skips COLS - B pairs of the run
        sub b
        ld l,a
        ld h,0
        add hl,hl
        ld de,si_run
        add hl,de
        ld (si_jump+1),hl
        ld a,COLS
        sub b
        ld e,a
        ld d,0                  ; DE = from the end of a pixel line to the next
        pop hl
        call vram_on
        ld a,WF_XOR+PL_I
        out (P_WF),a
        ld c,8
        ld a,0FFh
si_line:
si_jump:
        jp 0                    ; SMC
si_run:
        rept COLS
        ld (hl),a
        inc hl
        endm
        add hl,de
        dec c
        jp nz,si_line
        call vram_off
        pop bc
        pop de
        pop hl
        ret

; ---- scr_pbar: a progress bar of B cells (8-80) at the cursor (the author 2026-11-16): A percent (0-100, more is
;      100) in its middle (" 42 % "), the done part inverse to the pixel (B * 8 * A / 100 pixels), the rest the
;      dots of B0h. The cursor moves past it, the attribute stays. Keeps IX ----
scr_pbar:
        cp 101
        jr c,pb_val
        ld a,100
pb_val:
        ld (pb_pct),a
        ld a,b
        ld (pb_w),a
        ld hl,(scr_col)
        ld (pb_pos),hl          ; the first cell
        ld hl,linebuf           ; the dots
pb_dots:
        ld (hl),0B0h
        inc hl
        djnz pb_dots
        ld de,pb_txt            ; " 42 % " in the middle
        ld a,' '
        ld (de),a
        inc de
        ld a,(pb_pct)
        ld l,a
        ld h,0
        call fmt_dec16
        ld hl,s_pb_pct
        call str_copy
        ld hl,pb_txt
        call str_len            ; B = its length
        ld a,(pb_w)
        sub b
        srl a
        ld e,a
        ld d,0
        ld c,b
        ld b,d
        ld hl,linebuf
        add hl,de
        ex de,hl
        ld hl,pb_txt
        ldir
        ld a,(pb_w)             ; the pixels done: B * A * 8 / 100
        ld e,a
        ld d,0
        ld hl,0
        ld a,(pb_pct)
        or a
        jr z,pb_px
        ld b,a
pb_mul:
        add hl,de
        djnz pb_mul
        add hl,hl
        add hl,hl
        add hl,hl
        ld c,100
        call div8
pb_px:
        ld a,l
        and 7
        ld (pb_part),a          ; the pixels in the cell after the full ones
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (pb_full),a          ; the full cells
        ld b,a                  ; the dots there (and in the part cell) become spaces
        ld a,(pb_part)
        or a
        jr z,pb_sp0
        inc b
pb_sp0:
        ld hl,linebuf
        inc b
        jr pb_sp_next
pb_sp:
        ld a,(hl)
        cp 0B0h
        jr nz,pb_sp1
        ld (hl),' '
pb_sp1:
        inc hl
pb_sp_next:
        djnz pb_sp
        ld a,(scr_attr)
        push af
        ld a,A_BAR              ; the full cells inverse
        ld (scr_attr),a
        ld hl,linebuf
        ld a,(pb_full)
        ld b,a
        call scr_draw
        xor a                   ; A_NORM: the rest
        ld (scr_attr),a
        ld a,(pb_full)
        ld e,a
        ld d,0
        ld hl,linebuf
        add hl,de
        ld a,(pb_w)
        sub e
        ld b,a
        call scr_draw
        pop af
        ld (scr_attr),a
        ld a,(pb_part)          ; the part cell: its left pixels inverted (bit 0 = the leftmost)
        or a
        ret z
        ld b,a
        xor a
pb_mask:
        scf
        rla
        djnz pb_mask
        ld c,a
        ld hl,(scr_col)         ; the cursor stays past the bar
        push hl
        ld hl,(pb_pos)
        ld a,(pb_full)
        add a,l
        ld l,a
        ld (scr_col),hl
        call scr_cell_addr
        pop de
        ld (scr_col),de
        ld de,COLS
        ld b,8
        call vram_on
        ld a,WF_XOR+PL_I
        out (P_WF),a
pb_xor:
        ld (hl),c
        add hl,de
        djnz pb_xor
        jp vram_off

s_pb_pct:
        defb ' % ', 0

; ---- scr_fill_rows: clear rows D .. D+B-1 (whole width) with scr_attr spaces ----
scr_fill_rows:
        ld e,0
sfr_row:
        push bc
        push de
        call scr_goto
        ld b,COLS
        call scr_spaces
        pop de
        pop bc
        inc d
        djnz sfr_row
        ret
