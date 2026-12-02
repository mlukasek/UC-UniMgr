; INI files of the Unicard (/unicard/unicard.cfg, network.cfg) for the setting modules: read, find a key, change
; or add it, write back. The format is the one the firmware reads (..\unicard-mk3b\src\main.c, INI_filecfg):
;   - lines end with CR and/or LF; a line without an end is NOT read, so the file always ends with CR LF here;
;   - [SECTION] (letters, digits, '_'), KEY = value; '#' and ';' start a comment;
;   - keys in upper case compared exactly; values are not trimmed at their end (written without spaces).
; Lines before the first section belong to the default section of the file (MZ for unicard.cfg, NETWORK for
; network.cfg), so a key that is not in the file is added at its very beginning.
;
; Uses INI_BUF (the work area). The module sets ini_secs to the list of the sections it accepts: names ended by
; 00h, the list by another 00h.

INI_BUF     equ 6000h
INI_MAX     equ 1800h           ; the file must be smaller (6 KB)

; ---- ini_load: read the file HL into INI_BUF (a missing file is empty). Out: CF = 1 too big or not readable ----
ini_load:
        ld (ini_path),hl
        ld hl,0
        ld (ini_len),hl
        ld hl,(ini_path)
        ld a,FA_READ
        call API_FOPEN
        jr c,il_none            ; no file yet
        ld hl,ini_tmp
        call API_FSIZE
        ld hl,(ini_tmp+2)
        ld a,h
        or l
        jr nz,il_big
        ld hl,(ini_tmp)
        ld de,INI_MAX-256
        or a
        sbc hl,de
        jr nc,il_big
        ld bc,(ini_tmp)
        ld (ini_len),bc
        ld hl,INI_BUF
        call API_FREAD
        call API_FCLOSE
        or a
        ret
il_big:
        call API_FCLOSE
        scf
        ret
il_none:
        ld a,UC_STORNO          ; the error of the missing file away
        out (UC_CMD),a
        or a
        ret

; ---- ini_find: the key HL (upper case, 00h-ended) in an accepted section.
;      Out: CF = 0 found: ini_vs = start of its value, ini_ve = end (before a comment, CR or LF); CF = 1 not found
ini_find:
        ld (ini_key),hl
        ld a,1                  ; before the first section: accepted
        ld (ini_ok),a
        ld hl,INI_BUF
if_line:
        call ini_end_check
        scf
        ret z                   ; end of the buffer: not found
if_skip:
        ld a,(hl)               ; leading spaces (not the line end)
        cp 0Dh
        jp z,if_next
        cp 0Ah
        jr z,if_next
        cp ' '+1
        jr nc,if_text
        inc hl
        call ini_end_check
        scf
        ret z
        jr if_skip
if_text:
        cp '['
        jp z,if_section
        cp '#'
        jr z,if_next
        cp ';'
        jr z,if_next
        ex de,hl                ; DE = the tag
        ld hl,(ini_key)
if_tag:
        ld a,(hl)
        or a
        jr z,if_tag_end
        ld c,a
        ld a,(de)
        call ini_upper
        cp c
        jr nz,if_next_de
        inc hl
        inc de
        jr if_tag
if_tag_end:
        ld a,(de)               ; the tag must end here
        call ini_alnum
        jr c,if_next_de
        ex de,hl
if_eq:
        ld a,(hl)               ; spaces, '='
        cp '='
        jr z,if_value
        cp ' '+1
        jr nc,if_next
        cp 0Dh
        jr z,if_next
        cp 0Ah
        jr z,if_next
        inc hl
        jr if_eq
if_value:
        inc hl
if_vspace:
        ld a,(hl)
        cp ' '
        jr z,if_vsp1
        cp 09h
        jr nz,if_vstart
if_vsp1:
        inc hl
        jr if_vspace
if_vstart:
        ld (ini_vs),hl
if_vend:
        call ini_end_check
        jr z,if_found
        ld a,(hl)
        cp 0Dh
        jr z,if_found
        cp 0Ah
        jr z,if_found
        cp '#'
        jr z,if_found
        cp ';'
        jr z,if_found
        inc hl
        jr if_vend
if_found:
        ld (ini_ve),hl
        ld a,(ini_ok)
        or a
        jr z,if_next            ; not in an accepted section
        ret                     ; CF = 0 (OR)
if_next_de:
        ex de,hl
if_next:                        ; to the next line
        call ini_end_check
        scf
        ret z
        ld a,(hl)
        inc hl
        cp 0Ah
        jp z,if_line
        cp 0Dh
        jr nz,if_next
        call ini_end_check
        scf
        ret z
        ld a,(hl)
        cp 0Ah
        jp nz,if_line
        inc hl
        jp if_line
if_section:
        inc hl                  ; the name in upper case into ini_sec
        ld de,ini_sec
        ld b,15
ifs_char:
        ld a,(hl)
        call ini_alnum
        jr nc,ifs_end
        call ini_upper
        ld (de),a
        inc de
        inc hl
        djnz ifs_char
ifs_end:
        xor a
        ld (de),a
        ld (ini_ok),a
        push hl
        ld hl,(ini_secs)        ; accepted?
ifs_list:
        ld a,(hl)
        or a
        jr z,ifs_done
        push hl
        ld de,ini_sec
ifs_cmp:
        ld a,(de)
        cp (hl)
        jr nz,ifs_no
        or a
        jr z,ifs_yes
        inc hl
        inc de
        jr ifs_cmp
ifs_yes:
        pop hl
        ld a,1
        ld (ini_ok),a
        jr ifs_done
ifs_no:
        pop hl
ifs_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,ifs_skip
        jr ifs_list
ifs_done:
        pop hl
        jr if_next

; ini_end_check: Z when HL is at the end of the buffer. Keeps all but AF
ini_end_check:
        push hl
        push de
        ld de,(ini_len)
        push hl
        ld hl,INI_BUF
        add hl,de
        ex de,hl                ; DE = end
        pop hl
        or a
        sbc hl,de
        pop de
        pop hl
        ret

; ini_upper: A in upper case (letters a-z)
ini_upper:
        cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; ini_alnum: CF = 1 when A is a letter, a digit or '_'
ini_alnum:
        cp '_'
        scf
        ret z
        cp '0'
        ccf
        ret nc
        cp '9'+1
        ret c
        call ini_upper
        cp 'A'
        ccf
        ret nc
        cp 'Z'+1
        ret

; ---- ini_get: the value of the key HL to DE (at most B characters, trailing spaces dropped, 00h-ended).
;      Out: CF = 1 not found (DE gets "") ----
ini_get:
        ld (ini_dst),de
        ld a,b
        ld (ini_max),a
        call ini_find
        ld de,(ini_dst)
        jr c,ig_none
ig_trim:
        ld hl,(ini_ve)
        ld de,(ini_vs)
        or a
        sbc hl,de
        jr z,ig_copy            ; empty
        ld hl,(ini_ve)
        dec hl
        ld a,(hl)
        cp ' '+1
        jr nc,ig_copy
        ld (ini_ve),hl
        jr ig_trim
ig_copy:
        ld de,(ini_dst)
        ld hl,(ini_vs)
        ld a,(ini_max)
        ld b,a
igc_loop:
        push hl
        push de
        ld de,(ini_ve)
        or a
        sbc hl,de
        pop de
        pop hl
        jr z,igc_end
        ld a,b
        or a
        jr z,igc_end
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        dec b
        jr igc_loop
igc_end:
        xor a
        ld (de),a
        ret
ig_none:
        xor a
        ld (de),a
        scf
        ret

; ---- ini_set: the key HL gets the value DE (00h-ended): its value replaced, or "KEY=value" CR LF added at the
;      start of the file. Out: CF = 1 the buffer is full ----
ini_set:
        ld (ini_new),de
        push hl
        call ini_find
        pop hl
        jp c,is_add
is_trim:                        ; the old value without its trailing spaces (they and a comment stay)
        ld hl,(ini_ve)
        ld de,(ini_vs)
        or a
        sbc hl,de
        jr z,is_cmp
        ld hl,(ini_ve)
        dec hl
        ld a,(hl)
        cp ' '+1
        jr nc,is_cmp
        ld (ini_ve),hl
        jr is_trim
is_cmp:                         ; the same value: the file stays as it is
        ld hl,(ini_vs)
        ld de,(ini_new)
isc_loop:
        push hl
        push de
        ld de,(ini_ve)
        or a
        sbc hl,de
        pop de
        pop hl
        jr z,isc_end
        ld a,(de)
        or a
        jr z,is_replace
        cp (hl)
        jr nz,is_replace
        inc hl
        inc de
        jr isc_loop
isc_end:
        ld a,(de)
        or a
        ret z                   ; equal (CF = 0)
is_replace:
        ld hl,(ini_new)         ; replace [vs, ve) by the new value
        call ini_strlen         ; BC = its length
        ld hl,(ini_ve)
        ld de,(ini_vs)
        or a
        sbc hl,de               ; HL = old length
        ex de,hl                ; DE = old
        ld h,b
        ld l,c                  ; HL = new
        or a
        sbc hl,de               ; HL = new - old (signed)
        call ini_shift          ; the tail from ini_ve moves by HL
        ret c
        ld hl,(ini_new)
        ld de,(ini_vs)
        ld a,b
        or c
        ret z
        ldir
        or a
        ret
is_add:
        push hl                 ; "KEY=value" CR LF at the start
        call ini_strlen
        push bc
        ld hl,(ini_new)
        call ini_strlen
        pop hl
        add hl,bc
        ld bc,3
        add hl,bc               ; key + '=' + value + CR LF
        ld (ini_tmp),hl
        ld de,INI_BUF
        ld (ini_ve),de
        call ini_shift          ; everything from the start moves by that
        pop hl
        ret c
        ld de,INI_BUF
        call ini_cpy
        ld a,'='
        ld (de),a
        inc de
        ld hl,(ini_new)
        call ini_cpy
        ld a,0Dh
        ld (de),a
        inc de
        ld a,0Ah
        ld (de),a
        or a
        ret

; ini_shift: move the bytes from ini_ve to the end of the buffer by HL (signed), ini_len changed.
;            Out: CF = 1 when it does not fit. Keeps BC
ini_shift:
        push bc
        ld (ini_d),hl
        ld de,(ini_len)
        add hl,de               ; new length
        ld de,INI_MAX-2
        push hl
        or a
        sbc hl,de
        pop hl
        jr nc,ish_full
        push hl
        ld hl,(ini_len)         ; tail length = INI_BUF + old length - ini_ve
        ld de,INI_BUF
        add hl,de
        ld de,(ini_ve)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld (ini_len),hl
        ld a,b
        or c
        jr z,ish_ok
        ld a,(ini_d+1)
        bit 7,a
        jr nz,ish_left
        ld hl,(ini_ve)          ; to the right: from the last byte backwards
        add hl,bc
        dec hl
        push hl
        ld de,(ini_d)
        add hl,de
        ex de,hl
        pop hl
        lddr
        jr ish_ok
ish_left:
        ld hl,(ini_ve)
        push hl
        ld de,(ini_d)
        add hl,de
        ex de,hl
        pop hl
        ldir
ish_ok:
        pop bc
        or a
        ret
ish_full:
        pop bc
        scf
        ret

; ini_strlen: BC = length of the string HL. Keeps HL, DE
ini_strlen:
        push hl
        ld bc,0
isl_loop:
        ld a,(hl)
        or a
        jr z,isl_end
        inc hl
        inc bc
        jr isl_loop
isl_end:
        pop hl
        ret

; ini_cpy: HL -> DE without the 00h; DE past it
ini_cpy:
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        jr ini_cpy

; ---- ini_save: write the buffer to ini_path (ended by CR LF). Out: CF = 1 error ----
ini_save:
        ld hl,(ini_len)
        ld a,h
        or l
        jr z,isv_write
        ld de,INI_BUF-1
        add hl,de
        ld a,(hl)
        cp 0Ah
        jr z,isv_write
        cp 0Dh
        jr z,isv_lf
        inc hl
        ld (hl),0Dh
        call isv_inc
isv_lf:
        inc hl
        ld (hl),0Ah
        call isv_inc
isv_write:
        ld hl,(ini_path)        ; (with FA_READ: fw 0.26 loses writes past 4 KB without it, docs/api.md Q7)
        ld a,FA_READ+FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        ret c
        ld hl,INI_BUF
        ld bc,(ini_len)
        call API_FWRITE
        jp API_FCLOSE
isv_inc:
        push hl
        ld hl,(ini_len)
        inc hl
        ld (ini_len),hl
        pop hl
        ret

; ---- variables ----
ini_path:   defw 0
ini_len:    defw 0
ini_secs:   defw 0
ini_key:    defw 0
ini_new:    defw 0
ini_vs:     defw 0
ini_ve:     defw 0
ini_d:      defw 0
ini_tmp:    defs 4
ini_ok:     defb 0
ini_sec:    defs 16
ini_dst:    defw 0
ini_max:    defb 0
