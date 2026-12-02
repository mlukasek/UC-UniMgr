; Find by letters in the browser (docs/ovladani-navrh.md, the author's decision 2026-11-13): a character of a name
; moves the cursor to the next name starting with it, from the entry after the cursor and around; the same letter
; again goes on to the next one. Characters typed within FIND_TIME frames make a start of a name ("MU" -> MUSIC);
; one that no name starts so is dropped. Case and diacritics do not count (fold_tab: C finds C, c, C with caron).
; The start typed shows on the path row while it counts; any other key or the time ends it.

FIND_MAX    equ 16
FIND_TIME   equ 50              ; frames (1 s)

; ---- find_key: A = a character of a name ----
find_key:
        call fold
        ld c,a
        ld hl,(frame_cnt)       ; frames since the last character
        ld de,(find_t)
        ld (find_t),hl
        or a
        sbc hl,de
        ld a,h
        or a
        jr nz,fk_single
        ld a,l
        cp FIND_TIME
        jr nc,fk_single
        ld a,(find_len)
        or a
        jr z,fk_single
        dec a                   ; one letter so far and the same again: the next name with it
        jr nz,fk_grow
        ld a,(find_buf)
        cp c
        jr z,fk_single
fk_grow:
        ld a,(find_len)
        cp FIND_MAX
        ret nc
        ld e,a
        ld d,0
        ld hl,find_buf
        add hl,de
        ld (hl),c
        inc a
        ld b,a
        ld hl,(br_cur)          ; the current name may start so too
        call find_from
        ret c                   ; no name starts so: dropped
        ld a,b
        ld (find_len),a
        jr fk_move
fk_single:
        ld a,c                  ; one letter: the next name with it (from the one after the cursor, around)
        ld (find_buf),a
        ld b,1
        ld hl,(br_cur)
        inc hl
        call find_from
        jp c,find_end
        ld a,1
        ld (find_len),a
fk_move:
        push hl
        call find_show
        pop hl
        jp br_move

; ---- find_from: the first entry from the index HL on (around) whose name starts with the B characters of
;      find_buf (folded); ".." left out. Out: HL = its index, CF = 0; CF = 1 none. Keeps B ----
find_from:
        ld de,(dir_count)
        ld a,d
        or e
        scf
        ret z
        ld (find_left),de
ffr_loop:
        push hl
        ld de,(dir_count)
        or a
        sbc hl,de
        pop hl
        jr c,ffr_in
        ld hl,0
ffr_in:
        push hl
        push bc
        call dir_entry          ; HL = the entry (keeps BC)
        bit DF_UP,(hl)
        jr nz,ffr_no
        ld de,6
        add hl,de
        ld de,find_buf
ffr_cmp:
        ld a,(hl)
        or a
        jr z,ffr_no             ; the name is shorter
        call fold
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,ffr_no
        inc hl
        inc de
        djnz ffr_cmp
        pop bc
        pop hl
        or a
        ret
ffr_no:
        pop bc
        pop hl
        inc hl
        push hl
        ld hl,(find_left)
        dec hl
        ld (find_left),hl
        ld a,h
        or l
        pop hl
        jr nz,ffr_loop
        scf
        ret

; ---- fold: A = the character A without case and diacritics (fold_tab). Keeps BC, DE, HL ----
fold:
        push hl
        ld hl,fold_tab
        add a,l
        ld l,a
        jr nc,fo_nc
        inc h
fo_nc:
        ld a,(hl)
        pop hl
        ret

; ---- find_show: "Find: START" on the path row ----
find_show:
        ld de,txtbuf
        ld hl,s_find
        call str_copy
        ld hl,find_buf
        ld a,(find_len)
        ld c,a
        ld b,0
        ldir
        xor a
        ld (de),a
        ld de,PATH_ROW*256
        call scr_goto
        ld hl,txtbuf
        ld b,TEXT_W
        jp scr_putsn

; ---- find_end: the find over: the path row back. Keeps AF ----
find_end:
        push af
        ld a,(find_len)
        or a
        jr z,fe_none
        xor a
        ld (find_len),a
        push bc
        push de
        push hl
        call br_draw_path
        pop hl
        pop de
        pop bc
fe_none:
        pop af
        ret

; ---- find_idle: once per frame: the time over ends the find ----
find_idle:
        ld a,(find_len)
        or a
        ret z
        ld hl,(frame_cnt)
        ld de,(find_t)
        or a
        sbc hl,de
        ld a,h
        or a
        jr nz,find_end
        ld a,l
        cp FIND_TIME
        ret c
        jr find_end

s_find:
        defb 'Find: ', 0
