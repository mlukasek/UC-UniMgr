; Text rows of a module drawn only as far as needed: rw_len holds how many cells of each screen row may show
; something (the text drawn last, an inverted cell). A new row is drawn as long as the longer of the old and the new
; text; the spaces after both stay. A page of short lines draws in a fraction of the time of 80 cells a row.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; RW_FIRST, RW_LAST: the rows of the HW scroll area (rw_scroll keeps the lengths with the rows)

; rw_reset: all rows blank (after API_CLS)
rw_reset:
        ld hl,rw_len
        ld b,25
rr_loop:
        ld (hl),0
        inc hl
        djnz rr_loop
        ret

; rw_put: row D shows the text HL (00h-ended, at most 80 characters; trailing spaces do not count)
rw_put:
        push hl
        ld b,0                  ; B = the length up to the last character that is not a space
        ld c,0
rp_len:
        ld a,(hl)
        or a
        jr z,rp_lenok
        inc hl
        inc c
        cp ' '
        jr z,rp_len
        ld b,c
        ld a,c
        cp 80
        jr c,rp_len
rp_lenok:
        ld a,d                  ; draw max(new, old), keep new
        call rw_slot
        ld a,(hl)
        ld (hl),b
        cp b
        jr c,rp_draw
        ld b,a
rp_draw:
        pop hl
        ld a,b
        or a
        ret z
        ld e,0
        call API_GOTO
        jp API_PUTSN

; rw_mark: row D, column E shows something (an inverted cell): its length covers it
rw_mark:
        ld a,d
        call rw_slot
        ld a,e
        inc a
        cp (hl)
        ret c
        ld (hl),a
        ret

; rw_slot: HL = rw_len + A. Keeps BC, DE
rw_slot:
        push de
        ld e,a
        ld d,0
        ld hl,rw_len
        add hl,de
        pop de
        ret

; rw_scroll: after API_SCROLL A (1: the rows up, FFh: down): the lengths move with the rows (the row moved in at
; the other end shows what scrolled out)
rw_scroll:
        push bc
        push de
        push hl
        dec a
        jr nz,rs_down
        ld hl,rw_len+RW_FIRST   ; up: len[first .. last - 1] = len[first + 1 .. last], len[last] = old len[first]
        ld a,(hl)
        ld de,rw_len+RW_FIRST
        inc hl
        ld bc,RW_LAST-RW_FIRST
        ldir
        ld (de),a
        jr rs_end
rs_down:
        ld hl,rw_len+RW_LAST    ; down: len[first + 1 .. last] = len[first .. last - 1], len[first] = old len[last]
        ld a,(hl)
        ld de,rw_len+RW_LAST
        dec hl
        ld bc,RW_LAST-RW_FIRST
        lddr
        ld (de),a
rs_end:
        pop hl
        pop de
        pop bc
        ret

rw_len:     defs 25
