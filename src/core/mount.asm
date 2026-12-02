; Mounted images (MOUNT 10h, docs/api.md): row 1 of the browser. CR on an image in the browser calls the module
; mounts (its file entry: the question, MOUNT, its panel of all units; out of the core since 2026-11-15).
;
; Units: 0-3 floppy A-D (DSK), 4 RAM disk (MZR), 5 Quick disk (MZQ), 6 EMM (MZE), 7 SASI (HDF, MZS).
; The card keeps the mounted path in /unicard/<unit>.cfg (the module mounts reads them, ejects).

MNT_UNITS   equ 8
MNT_ROW     equ 1               ; row 1 of the browser: the images in floppies A and B, the RAM disk, the QD
MNT_NAME    equ 8               ; characters of a name there (4 fields, 1 space apart: 44 columns, 19-62)
MNT_TMP     equ 40

; ---- mnt_read: the images in floppies A and B, the RAM disk and the QD (the author 2026-11-14) from the card to
;      mnt_a, mnt_b, mnt_r, mnt_q: MOUNTS 98h with the UC API rev 2 (lines "unit:path", units 1-4 R Q E S), else their cfg files.
;      At the start and after every module (mounting and ejecting go through the module mounts) ----
mnt_read:
        ld a,(uc_present)
        or a
        ret z
        ld a,(uc_caps)
        and CAP_REV2
        jr z,mnr_cfg
        ld a,UC_MOUNTS
        out (UC_CMD),a
        call uc_status4
        and 82h
        cp 02h
        ret nz                  ; busy (a copy, the cloud in the background): the names stay; never STORNO here
        call mnt_clear
        ld b,MNT_UNITS
mnr_line:
        push bc
        in a,(UC_DATA)          ; the unit (00h past the output)
        cp 20h
        jr c,mnr_end
        ld c,a
        in a,(UC_DATA)          ; ':'
        ld a,c
        call mnt_target
        call mnt_name
        pop bc
        djnz mnr_line
        ret
mnr_end:
        pop bc
        ret
mnr_cfg:                        ; fw 0.26: the cfg files
        call mnt_clear
        ld hl,s_cfg_fd0
        ld de,mnt_a
        call mnt_cfg
        ld hl,s_cfg_fd1
        ld de,mnt_b
        call mnt_cfg
        ld hl,s_cfg_ram
        ld de,mnt_r
        call mnt_cfg
        ld hl,s_cfg_qd
        ld de,mnt_q
        ; fall through

; mnt_cfg: the name of the image in the cfg file HL to DE (no file: nothing)
mnt_cfg:
        push de
        ld a,UC_OPEN
        out (UC_CMD),a
        ld a,FA_READ
        out (UC_DATA),a
        call uc_send_str
        call uc_status4
        pop de
        and 88h                 ; open for reading, no error
        cp 08h
        jr nz,mnc_none
        call mnt_name           ; (past the end of the file the card reads 00h)
        ld a,UC_CLOSE
        out (UC_CMD),a
        jp uc_status4
mnc_none:
        ld a,UC_STORNO          ; the error of the missing file cleared
        out (UC_CMD),a
        ret

mnt_clear:
        xor a
        ld (mnt_a),a
        ld (mnt_b),a
        ld (mnt_r),a
        ld (mnt_q),a
        ret

; mnt_target: DE = the name of unit A ('1' floppy A, '2' B, 'R' RAM disk, 'Q' QD) or 0 (not shown)
mnt_target:
        ld de,mnt_a
        cp '1'
        ret z
        ld de,mnt_b
        cp '2'
        ret z
        ld de,mnt_r
        cp 'R'
        ret z
        ld de,mnt_q
        cp 'Q'
        ret z
        ld de,0
        ret

; mnt_name: a path from the data port (up to a character below 20h) -> DE (0: read and dropped): its last part
; without the extension, at most MNT_NAME characters
mnt_name:
        ld hl,mnt_tmp
        ld b,MNT_TMP
mnn_char:
        in a,(UC_DATA)
        cp 20h
        jr c,mnn_end
        cp '/'
        jr z,mnt_name           ; a folder: the part after it
        inc b
        dec b
        jr z,mnn_char           ; longer: the rest dropped
        ld (hl),a
        inc hl
        dec b
        jr mnn_char
mnn_end:
        ld (hl),0
        ld a,d
        or e
        ret z
        ld hl,mnt_tmp           ; the last '.' (not the first character) ends it
        ld a,(hl)
        or a
        jr z,mnn_copy
        ld bc,0
mnn_dot:
        inc hl
        ld a,(hl)
        or a
        jr z,mnn_cut
        cp '.'
        jr nz,mnn_dot
        ld b,h
        ld c,l
        jr mnn_dot
mnn_cut:
        ld a,b
        or c
        jr z,mnn_copy
        xor a
        ld (bc),a
mnn_copy:
        ld hl,mnt_tmp
        ld b,MNT_NAME
mnn_cp:
        ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        djnz mnn_cp
        xor a
        ld (de),a
        ret

; ---- mnt_draw: row 1 "R:name Q:name A:name B:name" (R the RAM disk, Q the QD as their keys in the panel of the
;      module mounts; the author 2026-11-15: not reverse, it looked like keys; R and Q first, they are mostly full; no
;      card: empty; MZPico: no RAM disk) ----
mnt_draw:
        xor a                   ; A_NORM
        ld (scr_attr),a
        ld de,MNT_ROW*256+TITLE_COL+2
        call scr_goto
        ld a,(uc_present)
        or a
        jr z,mnd_rest
        ld a,(uc_caps)
        and CAP_MZPICO
        jr nz,mnd_qd
        ld hl,s_mnt_r
        ld bc,mnt_r
        call mnd_field
mnd_qd:
        ld hl,s_mnt_q
        ld bc,mnt_q
        call mnd_field
        ld hl,s_mnt_a
        ld bc,mnt_a
        call mnd_field
        ld hl,s_mnt_b
        ld bc,mnt_b
        call mnd_field
mnd_rest:                       ; the rest of the row cleared
        ld a,(scr_col)
        cpl
        add a,COLS+1            ; COLS - column
        ld b,a
        jp scr_spaces

; mnd_field: at the cursor the label HL, the name BC ("-" empty) padded to MNT_NAME and 1 space
mnd_field:
        push bc
        call str_len
        call scr_putsn
        pop hl
        ld a,(hl)
        or a
        jr nz,mndf_name
        ld hl,s_mnt_none
mndf_name:
        ld b,MNT_NAME+1
        jp scr_putsn

s_mnt_a:    defb 'A:', 0
s_mnt_b:    defb 'B:', 0
s_mnt_r:    defb 'R:', 0
s_mnt_q:    defb 'Q:', 0
s_mnt_none: defb '-', 0
s_cfg_fd0:  defb '/unicard/fd0.cfg', 0
s_cfg_fd1:  defb '/unicard/fd1.cfg', 0
s_cfg_ram:  defb '/unicard/ramdisc.cfg', 0
s_cfg_qd:   defb '/unicard/qd.cfg', 0
