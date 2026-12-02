; Directory: reading through FILELIST, entries in DIR_AREA (8000h-BFFFh, the VRAM must be unmapped), index of
; pointers at DIR_INDEX, sorting.
;
; Entry: +0 flags (DF_*, bits 4-7 type FT_*), +1 size (4 bytes), +5 length of the name, +6 name ended by 00h.
; FILELIST (docs/api.md) gives "name[/]" 0Dh "size" 0Dh per entry; the names are the long ones (CP852), an
; empty name ends the list. "." and ".." from the card are skipped; ".." of a subdirectory is added here.

DF_DIR      equ 0               ; flag bits
DF_UP       equ 1
DF_VOL      equ 2               ; a volume ("cloud:" in the root): sorted right after ".."
DFM_DIRUP   equ 3               ; mask of DF_DIR and DF_UP
FT_OTHER    equ 0               ; types (flags bits 4-7)
FT_RUN      equ 1               ; MZF, MZT, M12
FT_DSK      equ 2
FT_QD       equ 3               ; MZQ
FT_RAM      equ 4               ; MZR
FT_EMM      equ 5               ; MZE
FT_SASI     equ 6               ; HDF, MZS
FT_WAV      equ 7
FT_TEXT     equ 8               ; TXT, CFG, INI, MD
NAME_MAX    equ 64              ; longer names are cut (mk3b names have at most 32 characters)
DIR_AREA_END equ 0C000h-NAME_MAX-8

; ---- uc_send_str: send the string at HL (00h-ended) and 0Dh to the data port. Out: HL past the 00h ----
uc_send_str:
        ld a,(hl)
        inc hl
        or a
        jr z,uss_end
        out (UC_DATA),a
        jr uc_send_str
uss_end:
        ld a,0Dh
        out (UC_DATA),a
        ret

; ---- dir_load: read the directory cur_path, sort it. Out: CF = 1 when the card reported an error ----
dir_load:
        ld hl,0
        ld (dir_count),hl
        ld (dir_ndirs),hl
        ld (dir_nfiles),hl
        xor a
        ld (dir_trunc),a
        ld hl,DIR_AREA
        ld (dir_end),hl
        ld a,(cur_path+1)       ; not the root: ".." first
        or a
        jr z,dl_root
        ld hl,DIR_AREA
        ld (hl),DFM_DIRUP
        inc hl
        xor a
        ld b,4
dl_up_size:
        ld (hl),a
        inc hl
        djnz dl_up_size
        ld (hl),2
        inc hl
        ld (hl),'.'
        inc hl
        ld (hl),'.'
        inc hl
        ld (hl),a
        inc hl
        ld (dir_end),hl
        ld hl,DIR_AREA
        ld (DIR_INDEX),hl
        ld hl,1
        ld (dir_count),hl
        jp dl_list
dl_root:                        ; the root: the volumes first ("cloud:", "ftp:" when LISTVOL lists it)
        ld a,(uc_caps)
        and CAP_CLOUD
        ld hl,s_cloud_vol
        call nz,dl_addvol
        ld a,(uc_caps)
        and CAP_FTP
        call nz,dl_ftpvol
        jr dl_list

; dl_ftpvol: LISTVOL (90h): "ftp:" among the volumes (ftp.cfg has a server, the network is up): its entry
dl_ftpvol:
        ld a,UC_LISTVOL
        out (UC_CMD),a
        call uc_status4
        and 82h
        cp 02h
        ret nz
        ld a,(uc_sts+2)         ; the bytes ("sd:" 0Dh "cloud:" 0Dh "ftp:" 0Dh)
        cp 40
        ret nc
        or a
        ret z
        ld b,a
        ld hl,txtbuf
        ld c,UC_DATA
        inir
        ld (hl),0
        ld hl,txtbuf
dfv_find:
        ld a,(hl)
        or a
        ret z
        ld de,s_ftp_vol         ; "ftp:" at HL?
        push hl
dfv_cmp:
        ld a,(de)
        or a
        jr z,dfv_hit
        cp (hl)
        jr nz,dfv_no
        inc hl
        inc de
        jr dfv_cmp
dfv_no:
        pop hl
        inc hl
        jr dfv_find
dfv_hit:
        pop hl
        ld hl,s_ftp_vol
; dl_addvol: the volume HL (its name, 00h) as an entry at dir_end, pointed to by DIR_INDEX[dir_count]
dl_addvol:
        push hl
        ld hl,(dir_count)
        add hl,hl
        ld de,DIR_INDEX
        add hl,de
        ld de,(dir_end)
        ld (hl),e
        inc hl
        ld (hl),d
        ex de,hl
        ld (hl),1 << DF_DIR | 1 << DF_VOL
        inc hl
        xor a
        ld b,4
dl_vol_size:
        ld (hl),a
        inc hl
        djnz dl_vol_size
        ex (sp),hl              ; the name; (sp) = its length's place
        call str_len            ; B = its length
        ex (sp),hl
        ld (hl),b
        inc hl
        ex de,hl
        pop hl
        call str_copy           ; DE on the 00h
        inc de
        ld (dir_end),de
        ld hl,(dir_count)
        inc hl
        ld (dir_count),hl
        ret
dl_list:
        ld a,UC_FILELIST
        out (UC_CMD),a
        ld hl,cur_path
        call uc_send_str
        call uc_status4
        bit UCS_BUSY,a          ; the cloud, ftp: the card lists in the background
        jr z,dl_now
        ld hl,cur_path
        call bg_volume
        ld hl,s_bg_list
        ld de,cur_path
        call bg_wait
        ret c                   ; ESC
dl_now:
        rlca                    ; bit 7: error
        ret c
        ld a,1
        ld (uc_stream),a
dl_next:
        call kbd_latch          ; a key pressed while a long directory loads is kept
        ld hl,(dir_count)       ; room for one more?
        ld de,DIR_MAX
        or a
        sbc hl,de
        jp nc,dl_full
        ld hl,(dir_end)
        ld de,DIR_AREA_END
        or a
        sbc hl,de
        jp nc,dl_full
        call uc_status4
        bit UCS_DIR,a           ; the card closes the directory after its last entry
        jp z,dl_end
        ld hl,(dir_end)         ; name to the entry + 6
        ld de,6
        add hl,de
        ld b,0
dl_name:
        in a,(UC_DATA)
        cp 20h
        jr c,dl_name_end
        ld c,a
        ld a,b
        cp NAME_MAX
        jr nc,dl_name           ; too long: the rest is dropped
        ld (hl),c
        inc hl
        inc b
        jr dl_name
dl_name_end:
        ld a,b
        or a
        jp z,dl_end             ; empty record: end of the list
        ld (hl),0
        push hl
        push bc
        call dl_read_size
        pop bc
        pop hl
        ld c,0                  ; flags
        dec hl
        ld a,(hl)
        cp '/'
        jr nz,dl_file
        ld (hl),0               ; "name/": a directory
        dec b
        set DF_DIR,c
        ld a,b
        or a
        jr z,dl_next            ; "/" alone: skip
dl_file:
        ld hl,(dir_end)         ; skip "." and ".."
        ld de,6
        add hl,de
        ld a,(hl)
        cp '.'
        jr nz,dl_keep
        ld a,b
        cp 3
        jr nc,dl_keep
        inc hl
        ld a,(hl)
        or a
        jr z,dl_next            ; "."
        cp '.'
        jr nz,dl_keep
        inc hl
        ld a,(hl)
        or a
        jr z,dl_next            ; ".."
dl_keep:
        bit DF_DIR,c
        jr nz,dl_store
        push bc
        call dl_type            ; A = type from the extension of the name (length B)
        pop bc
        rlca
        rlca
        rlca
        rlca
        or c
        ld c,a
dl_store:
        ld hl,(dir_end)
        ld (hl),c               ; flags
        inc hl
        push bc
        ld de,dl_size
        ex de,hl
        ld bc,4
        ldir                    ; size
        pop bc
        ex de,hl
        ld (hl),b               ; length
        ld hl,(dir_count)       ; index[count] = entry
        add hl,hl
        ld de,DIR_INDEX
        add hl,de
        ld de,(dir_end)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(dir_count)
        inc hl
        ld (dir_count),hl
        ld hl,dir_nfiles
        bit DF_DIR,c
        jr z,dl_cnt
        ld hl,dir_ndirs
dl_cnt:
        inc (hl)
        jr nz,dl_cnt1
        inc hl
        inc (hl)
dl_cnt1:
        ld hl,(dir_end)         ; next entry: + 6 + length + 1
        ld a,b
        add a,7
        ld e,a
        ld d,0
        add hl,de
        ld (dir_end),hl
        jp dl_next
dl_full:
        ld a,1
        ld (dir_trunc),a
        xor a                   ; RESET closes the directory still open on the card
        out (UC_CMD),a
dl_end:
        xor a
        ld (uc_stream),a
        call dir_sort
        or a
        ret

; dl_read_size: decimal digits from the data port up to a byte < 20h -> dl_size
dl_read_size:
        ld hl,0
        ld de,0
drs_digit:
        in a,(UC_DATA)
        cp 20h
        jr c,drs_end
        sub '0'
        cp 10
        jr nc,drs_digit         ; not a digit: ignored
        call mul10_add
        jr drs_digit
drs_end:
        ld (dl_size),hl
        ld (dl_size+2),de
        ret

; ---- mul10_add: DEHL = DEHL * 10 + A ----
mul10_add:
        push af
        add hl,hl               ; x2
        rl e
        rl d
        push de
        push hl
        add hl,hl               ; x4
        rl e
        rl d
        add hl,hl               ; x8
        rl e
        rl d
        pop bc                  ; + x2
        add hl,bc
        ex de,hl
        pop bc
        adc hl,bc
        ex de,hl
        pop af
        ld c,a
        ld b,0
        add hl,bc
        ret nc
        inc de
        ret

; ---- ext_find: the extension of the name HL (length B): 2 or 3 characters after a '.' ("x.MD", "x.TXT"). Out:
;      CF = 0, HL = its first character, C = its length; CF = 1 none ----
ext_find:
        ld a,b
        cp 4
        ret c                   ; "x.MD" at least
        ld e,b
        ld d,0
        add hl,de               ; past the name
        dec hl
        dec hl
        dec hl                  ; the 3rd character from the end
        ld c,2
        ld a,(hl)
        cp '.'
        jr z,ef_found
        ld a,b
        cp 5
        ret c
        dec hl
        inc c
        ld a,(hl)
        cp '.'
        scf
        ret nz
ef_found:
        inc hl
        or a
        ret

; ---- ext_up: C characters (2 or 3) from HL to DE in upper case, 3 bytes with a 00h after 2 (as the modules'
;      extensions: 'MD', 0) ----
ext_up:
        ld b,3
eu_loop:
        xor a
        dec c
        jp m,eu_put             ; after the extension: 00h
        ld a,(hl)
        inc hl
        cp 'a'
        jr c,eu_put
        cp 'z'+1
        jr nc,eu_put
        sub 20h
eu_put:
        ld (de),a
        inc de
        djnz eu_loop
        ret

; dl_type: type of the file whose name (length B) is at (dir_end) + 6. Out: A = FT_*
dl_type:
        ld hl,(dir_end)
        ld de,6
        add hl,de
        call ext_find
        jr c,dt_other
        ld de,txtbuf            ; the extension in upper case
        call ext_up
        ld hl,ext_tab
dt_cmp:
        ld a,(hl)
        or a
        jr z,dt_other
        ld de,txtbuf
        ld b,3
dt_cmp1:
        ld a,(de)
        cp (hl)
        jr nz,dt_skip
        inc hl
        inc de
        djnz dt_cmp1
        ld a,(hl)
        ret
dt_skip:
        inc hl
        djnz dt_skip
        inc hl                  ; past the type
        jr dt_cmp
dt_other:
        xor a                   ; FT_OTHER
        ret

ext_tab:
        defb 'MZF', FT_RUN, 'MZT', FT_RUN, 'M12', FT_RUN
        defb 'DSK', FT_DSK, 'MZQ', FT_QD, 'MZR', FT_RAM, 'MZE', FT_EMM
        defb 'HDF', FT_SASI, 'MZS', FT_SASI, 'WAV', FT_WAV
        defb 'TXT', FT_TEXT, 'CFG', FT_TEXT, 'INI', FT_TEXT, 'MD', 0, FT_TEXT
        defb 0

; ---- dir_entry: HL = entry number -> HL = pointer to the entry. Keeps BC ----
dir_entry:
        add hl,hl
        ld de,DIR_INDEX
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret

; ---- dir_sort: Shell sort of the index (gaps 1, 4, 13, 40, 121, 364): ".." first, directories, then the names
;      through the collation table (case does not matter, accented letters after their base letter) ----
dir_sort:
        ld hl,(dir_count)
        ld a,h
        or a
        jr nz,ds_big
        ld a,l
        cp 2
        ret c
ds_big:
        ld hl,1                 ; largest gap below the count
ds_gap_up:
        ld (sort_gap),hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        inc hl                  ; 3 * gap + 1
        ex de,hl
        ld hl,(dir_count)
        or a
        sbc hl,de
        ex de,hl
        jr z,ds_gap
        jr nc,ds_gap_up
ds_gap:
        ld hl,(sort_gap)
        ld (sort_i),hl
ds_i:
        ld hl,(sort_i)          ; i < count?
        ld de,(dir_count)
        or a
        sbc hl,de
        jr nc,ds_next_gap
        ld hl,(sort_i)
        add hl,hl
        ld de,DIR_INDEX
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (sort_tmp),de        ; tmp = index[i]
        ld hl,(sort_i)
        ld (sort_j),hl
ds_j:
        ld hl,(sort_j)          ; j >= gap?
        ld de,(sort_gap)
        or a
        sbc hl,de
        jr c,ds_place
        add hl,hl               ; HL = j - gap -> its slot
        ld de,DIR_INDEX
        add hl,de
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DE = index[j - gap]
        ld hl,(sort_tmp)
        ex de,hl                ; HL = index[j-gap], DE = tmp
        push hl
        call dir_gt             ; index[j-gap] > tmp?
        pop de                  ; DE = index[j-gap]
        pop bc                  ; BC = slot of j - gap
        jr nc,ds_place
        ld hl,(sort_j)          ; index[j] = index[j-gap]
        add hl,hl
        push de
        ld de,DIR_INDEX
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(sort_j)          ; j -= gap
        ld de,(sort_gap)
        or a
        sbc hl,de
        ld (sort_j),hl
        jp ds_j
ds_place:
        ld hl,(sort_j)          ; index[j] = tmp
        add hl,hl
        ld de,DIR_INDEX
        add hl,de
        ld de,(sort_tmp)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(sort_i)
        inc hl
        ld (sort_i),hl
        jp ds_i
ds_next_gap:
        ld hl,(sort_gap)        ; gap = (gap - 1) / 3
        dec hl
        ld a,h
        or l
        ret z
        ld c,3
        call div16_8
        ld (sort_gap),hl
        jp ds_gap

; ---- dir_gt: entry HL after entry DE? Out: CF = 1 when HL must come after DE ----
dir_gt:
        ld a,(de)
        ld c,a                  ; flags of DE
        ld a,(hl)               ; flags of HL
        bit DF_UP,a
        jr nz,dg_no             ; ".." never after anything
        bit DF_UP,c
        jr nz,dg_yes
        bit DF_VOL,a            ; a volume right after ".."
        jr nz,dg_no
        bit DF_VOL,c
        jr nz,dg_yes
        xor c
        bit DF_DIR,a
        jr z,dg_names           ; both directories or both files
        bit DF_DIR,c            ; a directory before a file
        jr nz,dg_yes
dg_no:
        or a
        ret
dg_yes:
        scf
        ret
dg_names:
        ld bc,6
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld a,(sort_flags)       ; Z-A: the names compared the other way round
        rrca
        jr nc,dg_char
        ex de,hl
dg_char:
        ld a,(de)               ; character of DE
        or a
        jr z,dg_b_end
        call dg_w
        ld c,a                  ; C = its weight
        ld a,(hl)               ; character of HL
        or a
        jr z,dg_no              ; HL ended first: the shorter name first
        call dg_w
        cp c
        jr nz,dg_diff
        inc hl
        inc de
        jr dg_char
dg_diff:
        ccf                     ; CF = weight(HL) > weight(DE)
        ret
dg_b_end:
        ld a,(hl)               ; DE ended: HL after it when HL goes on
        or a
        ret z                   ; equal (CF = 0 after OR)
        scf
        ret

; dg_w: A = the weight of the character A: coll_tab, or the code itself when sorting case sensitively (the byte
; order, as ls without a locale: capitals first). Keeps BC, DE, HL
dg_w:
        push hl
        ld hl,sort_flags
        bit 1,(hl)
        jr nz,dgw_raw
        ld hl,coll_tab
        add a,l
        ld l,a
        jr nc,dgw_nc
        inc h
dgw_nc:
        ld a,(hl)
dgw_raw:
        pop hl
        ret

; ---- div16_8: HL = HL / C, A = remainder. Keeps DE ----
div16_8:
        xor a
        ld b,16
d168_loop:
        add hl,hl
        rla
        cp c
        jr c,d168_next
        sub c
        inc l
d168_next:
        djnz d168_loop
        ret

        include "colltab.inc"
