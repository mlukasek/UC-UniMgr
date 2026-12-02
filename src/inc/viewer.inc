; viewer.inc - the viewers of Unicard Manager 3.0 hand a file to each other (docs/moduly.md, CI_NEXT): the module
; view (V, F3) finds the special viewer of the file's extension (a module with MF_VIEW) and hands the file to it, TAB
; in a special viewer hands it to view as text. Handing on: the module writes CI_NEXT and returns; the core then
; loads the other module and calls its file entry with the same path (pathbuf), the browser only after the last one.
; Include it after the module's code.

; vw_arg: A = the argument of this call (VA_BEST, VA_TEXT, VA_HEX, VA_OPEN: CR in the browser)
vw_arg:
        call vw_next_ptr
        inc hl
        ld a,(hl)
        ret

; vw_next_ptr: HL = CI_NEXT (2 bytes: the module + 1, the argument)
vw_next_ptr:
        call API_INFO
        ld de,CI_NEXT
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; vw_hand: after this module returns, the core calls the file entry of the module A (its number) with the argument C
; (the same path). Out: CF = 0
vw_hand:
        push af
        push bc
        call vw_next_ptr
        pop bc
        pop af
        inc a
        ld (hl),a
        inc hl
        ld (hl),c
        or a
        ret

; vw_text: the file to the module view as text (TAB in a special viewer). Out: CF = 1 no view (nothing handed)
vw_text:
        ld c,'V'
        call vw_find_key
        ret c
        ld c,VA_TEXT
        jr vw_hand

; vw_mods: HL = the first record of the module table, B = the modules
vw_mods:
        call API_INFO
        push hl
        ld de,CI_MODCNT
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,(hl)
        pop hl
        ld de,CI_MODTAB
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; vw_find_key: A = the number of the module with the key C. CF = 1 none
vw_find_key:
        call vw_mods
        ld e,0
vfk_loop:
        ld a,b
        or a
        scf
        ret z
        push hl
        push de
        ld de,MR_KEY
        add hl,de
        ld a,(hl)
        pop de
        pop hl
        cp c
        ld a,e
        ret z                   ; (CF = 0 after an equal compare)
        push de
        ld de,MR_SIZE
        add hl,de
        pop de
        inc e
        dec b
        jr vfk_loop

; vw_special: A = the number of the special viewer (MF_VIEW) of the extension of the path HL. CF = 1 none
vw_special:
        call vw_ext
        ret c
        call vw_mods
        ld c,0
vsp_loop:
        ld a,b
        or a
        scf
        ret z
        push bc
        push hl
        call vw_rec_view
        pop hl
        pop bc
        ld a,c
        ret z                   ; (CF = 0)
        ld de,MR_SIZE
        add hl,de
        inc c
        dec b
        jr vsp_loop

; vw_rec_view: Z when the module record HL has MF_VIEW and the extension vw_extb among its four (CF = 0)
vw_rec_view:
        ld de,MR_FLAGS
        add hl,de
        ld a,(hl)
        and MF_VIEW
        jr nz,vrv_ext
        or 1
        ret
vrv_ext:
        ld de,MR_EXTS-MR_FLAGS
        add hl,de
        ld b,4
vrv_one:
        ld de,vw_extb
        push hl
        ld a,(de)
        cp (hl)
        jr nz,vrv_next
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,vrv_next
        inc hl
        inc de
        ld a,(de)
        cp (hl)
vrv_next:
        pop hl
        ret z
        inc hl
        inc hl
        inc hl
        djnz vrv_one
        or 1
        ret

; vw_ext: vw_extb = the extension of the path HL (2 or 3 characters after the last '.' of the name), upper case,
; 3 bytes ('MD', 0). CF = 1 none
vw_ext:
        ld de,0                 ; DE = the last '.' of the name
vx_loop:
        ld a,(hl)
        or a
        jr z,vx_end
        cp '/'
        jr nz,vx_dot
        ld de,0
vx_dot:
        cp '.'
        jr nz,vx_next
        ld d,h
        ld e,l
vx_next:
        inc hl
        jr vx_loop
vx_end:
        ld a,d
        or e
        scf
        ret z
        or a
        sbc hl,de               ; the extension's length + 1
        ld a,l
        sub 3
        cp 2
        ccf
        ret c                   ; not 2 or 3 characters
        add a,2
        ld c,a
        ex de,hl
        inc hl
        ld de,vw_extb
        ld b,3
vx_up:
        xor a
        dec c
        jp m,vx_put             ; after the extension: 00h
        ld a,(hl)
        inc hl
        cp 'a'
        jr c,vx_put
        cp 'z'+1
        jr nc,vx_put
        sub 20h
vx_put:
        ld (de),a
        inc de
        djnz vx_up
        or a
        ret

vw_extb:
        defs 3
