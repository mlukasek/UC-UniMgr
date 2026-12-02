; CP/M directories for the image viewers (dskview: floppies; mzrview: RAM disks): the entries checked and joined into
; the files (FTAB: 16 bytes each, user, name 11, records 3, attributes; HTAB: a hash byte each; at most FTAB_MAX,
; the module defines the three),
; listed three to a row ("uu:NAME.EXT  12345K RS") through imgview.inc. From dskview since 2026-11-15.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

; cpm_rows: the lines of the files of FTAB (nftab), three to a row
cpm_rows:
        ld ix,FTAB
        ld bc,(nftab)
cp_row:
        push bc
        call ln_new
        pop bc
        ld a,0
        ld (col),a
cp_cell:
        ld a,b
        or c
        jr z,cp_rowend
        push bc
        ld a,(col)
        call ln_col
        call cell
        ld bc,16                ; (DE is the line)
        add ix,bc
        ld a,(col)
        add a,26
        ld (col),a
        pop bc
        dec bc
        cp 78
        jr c,cp_cell
cp_rowend:
        push bc
        call ln_end
        pop bc
        ld a,b
        or c
        jr nz,cp_row
        ret

; cell: "uu:NAME.EXT  12345K RS" of the file IX
cell:
        ld a,(ix+0)             ; user (not 0)
        or a
        jr z,ce_name
        ld l,a
        ld h,0
        call API_DEC16
        ld a,':'
        ld (de),a
        inc de
ce_name:
        push ix
        pop hl
        inc hl
        ld b,8
        call ce_part
        ld a,(ix+9)             ; an extension
        and 7Fh
        cp ' '
        jr z,ce_size
        ld a,'.'
        ld (de),a
        inc de
        push ix
        pop hl
        ld bc,9
        add hl,bc
        ld b,3
        call ce_part
ce_size:
        ld a,(col)
        add a,15
        call ln_col
        dec de                  ; a name up to the size's column ("13:RSETSIMH.COM"): a space after it
        ld a,(de)
        inc de
        cp ' '
        jr z,ce_size1
        ld a,' '
        ld (de),a
        inc de
ce_size1:
        ld l,(ix+12)            ; records -> KB, up
        ld h,(ix+13)
        ld a,(ix+14)
        ld bc,7
        add hl,bc
        adc a,0
        ld b,3                  ; / 8
ce_div:
        srl a
        rr h
        rr l
        djnz ce_div
        call API_DEC16
        ld a,'K'
        ld (de),a
        inc de
        ld a,(ix+15)            ; " R", " S", " RS"
        or a
        ret z
        ld a,' '
        ld (de),a
        inc de
        bit 0,(ix+15)
        jr z,ce_nro
        ld a,'R'
        ld (de),a
        inc de
ce_nro:
        bit 1,(ix+15)
        ret z
        ld a,'S'
        ld (de),a
        inc de
        ret

; ce_part: B characters of a name from HL (attribute bits off, trailing spaces left out) to DE
ce_part:
        push hl
        push bc
        ld a,b
        ld bc,0                 ; B = the position, C = the length up to the last non-space
cpp_scan:
        push af
        ld a,(hl)
        and 7Fh
        inc b
        cp ' '
        jr z,cpp_sp
        ld c,b
cpp_sp:
        inc hl
        pop af
        dec a
        jr nz,cpp_scan
        ld a,c
        pop bc
        pop hl
        or a
        ret z
        ld b,a
cpp_copy:
        ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz cpp_copy
        ret

; total_kb: HL = the sum of the files in KB. Keeps DE
total_kb:
        push de
        call tk_sum
        pop de
        ret
tk_sum:
        ld ix,FTAB
        ld bc,(nftab)
        ld hl,0
tk_loop:
        ld a,b
        or c
        ret z
        push bc
        push hl
        ld l,(ix+12)
        ld h,(ix+13)
        ld a,(ix+14)
        ld bc,7
        add hl,bc
        adc a,0
        ld b,3
tk_div:
        srl a
        rr h
        rr l
        djnz tk_div
        ex de,hl
        pop hl
        add hl,de
        ld de,16
        add ix,de
        pop bc
        dec bc
        jr tk_loop

; cpm_dir_check: the B entries at HL are only CP/M entries and E5 (a directory sector)? CF = 1 no
cpm_dir_check:
        ld a,b
        or a
        scf
        ret z
ds_entry:
        ld a,(hl)
        cp 0E5h
        jr z,ds_ok
        cp 22h                  ; user 0-15, CP/M 3 labels and stamps up to 21h
        ccf
        ret c
        cp 10h
        jr nc,ds_ok             ; (no name check for those)
        push hl
        push bc
        inc hl
        ld b,11
ds_name:
        ld a,(hl)
        and 7Fh
        cp 20h
        jr c,ds_bad
        cp 7Fh
        jr nc,ds_bad
        inc hl
        djnz ds_name
        ld a,(hl)               ; EX
        cp 32
        jr nc,ds_bad
        inc hl
        inc hl
        ld a,(hl)               ; S2
        cp 64
        jr nc,ds_bad
        inc hl
        ld a,(hl)               ; RC
        cp 81h
        jr nc,ds_bad
        pop bc
        pop hl
ds_ok:
        ld de,32
        add hl,de
        djnz ds_entry
        or a
        ret
ds_bad:
        pop bc
        pop hl
        scf
        ret

; cpm_dir_add: the B entries at HL into FTAB (a file once, the size of its largest extent)
cpm_dir_add:
da_entry:
        push bc
        push hl
        ld a,(hl)
        cp 16                   ; files of users 0-15 only
        jr nc,da_next
        call ft_find            ; DE = the record of the file, CF = 1 FTAB full
        jr c,da_next
        pop hl
        push hl
        call ent_records        ; rec = its records
        ld hl,14                ; the larger stays
        add hl,de
        ld a,(rec+2)
        cp (hl)
        jr c,da_next
        jr nz,da_set
        dec hl
        ld a,(rec+1)
        cp (hl)
        jr c,da_next
        jr nz,da_set
        dec hl
        ld a,(rec)
        cp (hl)
        jr c,da_next
da_set:
        ld hl,12
        add hl,de
        ld a,(rec)
        ld (hl),a
        inc hl
        ld a,(rec+1)
        ld (hl),a
        inc hl
        ld a,(rec+2)
        ld (hl),a
da_next:
        pop hl
        ld de,32
        add hl,de
        pop bc
        djnz da_entry
        ret

; ent_records: rec (24 bits) = (S2 * 32 + EX) * 128 + RC of the entry HL. Keeps DE
ent_records:
        push de
        ld de,12
        add hl,de
        ld a,(hl)               ; EX
        and 1Fh
        ld e,a
        inc hl
        inc hl
        ld a,(hl)               ; S2
        and 3Fh
        inc hl
        ld c,(hl)               ; RC
        ld l,a                  ; HL = S2 * 32 + EX
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,0
        add hl,de
        xor a                   ; H:L:A = HL * 128
        srl h
        rr l
        rra
        add a,c                 ; + RC
        ld (rec),a
        ld a,l
        adc a,0
        ld (rec+1),a
        ld a,h
        adc a,0
        ld (rec+2),a
        pop de
        ret

; ft_find: the file of the entry HL (user, name 11) in FTAB: DE = its record; a new one gets user, name,
; records 0 and the attributes (R/O: t1 bit 7, SYS: t2 bit 7). CF = 1 FTAB full. The records are found by a hash of
; user and name in HTAB (a byte a record): CPIR finds an equal one at about 21 T a record, only then the whole compare
; (2026-11-15: comparing every record took 5 s for 250 files)
ft_find:
        ld (fent),hl
        ld b,12                 ; the hash: h = (h rotated left) xor the byte (attribute bits off)
        xor a
fh_byte:
        rlca
        ld c,a
        ld a,(hl)
        and 7Fh
        xor c
        inc hl
        djnz fh_byte
        ld (fhash),a
        ld hl,HTAB
        ld bc,(nftab)
ff_scan:
        ld a,b
        or c
        jr z,ff_end
        ld a,(fhash)
        cpir
        jr nz,ff_end            ; no equal hash
        push bc
        push hl
        dec hl                  ; its record: FTAB + 16 * (HL - HTAB)
        ld de,HTAB
        or a
        sbc hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FTAB
        add hl,de
        ex de,hl
        push de
        ld hl,(fent)
        ld b,12
ff_cmp:
        ld a,(hl)
        and 7Fh
        ld c,a
        ld a,(de)
        cp c
        jr nz,ff_ne
        inc hl
        inc de
        djnz ff_cmp
        pop de                  ; the record found
        pop hl
        pop bc
        or a
        ret
ff_ne:
        pop de
        pop hl
        pop bc
        jr ff_scan
ff_end:
        ld hl,(nftab)           ; DE = past the last record
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FTAB
        add hl,de
        ex de,hl
ff_new:
        ld hl,(nftab)
        ld bc,FTAB_MAX
        or a
        sbc hl,bc
        jr c,ff_room
        ld a,1
        ld (ftfull),a
        scf
        ret
ff_room:
        ld hl,(nftab)
        push hl
        ld bc,HTAB              ; its hash
        add hl,bc
        ld a,(fhash)
        ld (hl),a
        pop hl
        inc hl
        ld (nftab),hl
        push de
        ld hl,(fent)
        ld b,12
ff_copy:
        ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz ff_copy
        xor a
        ld (de),a               ; records 0
        inc de
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld hl,(fent)            ; attributes
        ld bc,9
        add hl,bc
        ld a,(hl)
        rlca
        and 1                   ; R/O
        ld c,a
        inc hl
        ld a,(hl)
        rlca
        and 1
        add a,a                 ; SYS
        or c
        ld (de),a
        pop de
        or a
        ret

nftab:      defw 0              ; the files in FTAB
ftfull:     defb 0              ; 1: more files than FTAB_MAX
rec:        defs 3
fent:       defw 0
fhash:      defb 0
col:        defb 0
