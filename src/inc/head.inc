; The header row 0 of a module (viewer, editor) in A_REV, drawn only where it changed since the last time: a key
; that changes a number in it draws a few cells, not 80. The clock (columns 72-79) is drawn again only when the
; changed part reached it.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

HD_CLOCK    equ 72              ; the clock's first column

; hd_reset: after a cleared screen: the next hd_draw draws the whole row
hd_reset:
        ld hl,hd_prev
        ld (hl),0FFh
        ld de,hd_prev+1
        ld bc,79
        ldir
        ret

; hd_draw: the header text HL (00h-ended, at most 80 characters, padded with spaces) at row 0 in A_REV
hd_draw:
        ld de,hd_new
        ld b,80
hd_copy:
        ld a,(hl)
        or a
        jr z,hd_pad
        inc hl
        ld (de),a
        inc de
        djnz hd_copy
        jr hd_cmp
hd_pad:
        ld a,' '
hd_pad1:
        ld (de),a
        inc de
        djnz hd_pad1
hd_cmp:
        ld hl,hd_new            ; the first column that differs
        ld de,hd_prev
        ld c,0
hd_first:
        ld a,(de)
        cp (hl)
        jr nz,hd_last
        inc hl
        inc de
        inc c
        ld a,c
        cp 80
        jr c,hd_first
        ret                     ; nothing changed
hd_last:
        ld a,c
        ld (hd_i),a
        ld hl,hd_new+79         ; the last column that differs (there is one)
        ld de,hd_prev+79
        ld c,79
hd_back:
        ld a,(de)
        cp (hl)
        jr nz,hd_span
        dec hl
        dec de
        dec c
        jr hd_back
hd_span:
        ld a,c
        ld (hd_j),a
        ld a,(hd_i)
        ld e,a
        ld d,0
        call API_GOTO
        ld hl,hd_new
        add hl,de
        ld a,(hd_j)
        sub e
        inc a
        ld b,a
        ld a,A_REV
        call API_ATTR
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        ld hl,hd_new
        ld de,hd_prev
        ld bc,80
        ldir
        ld a,(hd_j)
        cp HD_CLOCK
        ret c
        jp API_CLOCK            ; the changed part covered the clock

hd_i:       defb 0
hd_j:       defb 0
hd_prev:    defs 80
hd_new:     defs 80
