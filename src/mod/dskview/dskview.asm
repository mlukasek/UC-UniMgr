; Module DSKVIEW: the contents of a DSK image of a floppy (K in the browser, Disk menu), Extended or standard CPC
; DSK as the Unicard and mz800emu use:
;   - Sharp Disk BASIC (MZ-800, sectors of 256 bytes on track 0): IPL name, volume, used and all sectors (DINFO),
;     the files (type, name, size, load, exec, start sector);
;   - CP/M (Lamac's CP/M and others with 512-byte sectors): IPL name, the directory found from the 3rd track on
;     (the first sector of only CP/M entries and E5), the files with their extents joined (user, name, size in
;     KB, R/O and SYS), three to a row.
; The data of a Sharp disk are inverted (the MZ-800 FDC bus), CP/M disks of Lamac's CP/M keep them as they are.
; Sharp logical track T is DSK track T xor 1 (the IPL is on side 1 of cylinder 0). See docs/moduly.md.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

DSKI          equ 7A00h           ; Disk-Info (256 bytes)
TRKI          equ 7B00h           ; Track-Info of the track read (256 bytes)
SECT        equ 7C00h           ; its sectors: id, pointer (3 bytes, 29 at most)
TRK         equ 8000h           ; the data of the track read (16 KB at most)
TRK_MAX     equ 4000h
SAVE        equ 0A000h          ; Disk BASIC: the directory (2 KB) kept while track 1 is read
FTAB        equ 0B000h          ; CP/M: the files (16 bytes: user, name 11, records 3, attributes; cpmdir.inc)
FTAB_MAX    equ 256
HTAB        equ 7D00h           ; CP/M: a hash byte a file (cpmdir.inc)
IV_LINES    equ 6000h           ; imgview.inc: the lines (00h-ended) up to IV_LINES_END,
IV_LINES_END equ 7700h
IV_IDX      equ 7700h           ; their starts (IV_MAX words), IV_SCRATCH 256 bytes
IV_MAX      equ 320
IV_SCRATCH  equ 7F00h

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_DIRAREA+MF_VIEW, MENU_NONE, 0, 0     ; (a viewer: V, F3)
        defw mod_end-MOD_BASE
        defw dk_run, dk_run
        defw 0
        defb 'Disk image contents'
        defs MOD_BASE+MH_EXTS-$
        defb 'DSK', 0, 0, 0, 0, 0, 0, 0, 0, 0
        defs MOD_BASE+MH_LEN-$

; ---- dk_run: HL = full path, A = type, B = flags ----
dk_run:
        bit 0,b
        jr z,dk_file
        ld hl,s_nofile
        jp API_MSG
dk_file:
        ld (path),hl
        call iv_lines_init
        ld hl,(path)
        call iv_open
        ld hl,s_err
        jp c,API_MSG
        ld hl,DSKI
        ld bc,256
        call iv_read
        xor a
        ld (ext),a
        ld hl,DSKI                ; "EXTENDED CPC DSK" or "MV - CPC"
        ld de,s_ext
        ld b,8
        call memeq
        jr nz,dk_std
        ld a,1
        ld (ext),a
        jr dk_ok
dk_std:
        ld hl,DSKI
        ld de,s_std
        ld b,8
        call memeq
        jr z,dk_ok
        call API_FCLOSE
        ld hl,s_notdsk
        jp API_MSG
dk_ok:
        ld a,(DSKI+30h)
        ld (tracks),a
        ld a,(DSKI+31h)
        ld (sides),a
        xor a                   ; the first track decides
        call read_track
        jp c,dk_bad
        ld a,(nsect)
        cp 16
        jr nz,dk_cpm
        ld a,(TRKI+18h+3)         ; 256-byte sectors: Sharp Disk BASIC
        cp 1
        jp z,basic
dk_cpm:
        jp cpm
dk_bad:
        call API_FCLOSE
        ld hl,s_baddsk
        jp API_MSG

; ---- the end: close, the title, the pager ----
dk_show:
        call API_FCLOSE
        ld de,title             ; "Disk image PATH"
        ld hl,s_title
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 60
        jr c,dk_tpath
        ld c,a
        ld b,0
        add hl,bc
dk_tpath:
        call API_STRCPY
        ld hl,title
        jp pg_show

; ---- Sharp Disk BASIC ----
basic:
        ld b,8                  ; logical 16-23 = DSK track 0 sectors 1-8: kept at SAVE
        ld c,1
        ld de,SAVE
bs_save:
        push bc
        push de
        ld a,c
        call find_sector
        pop de
        pop bc
        jr c,bs_none
        push bc
        ld bc,256
        ldir
        pop bc
        jr bs_next
bs_none:
        push bc                 ; a missing sector: empty entries (inverted 00h)
        ld h,d
        ld l,e
        ld (hl),0FFh
        inc de
        ld bc,255
        ldir
        pop bc
bs_next:
        inc c
        djnz bs_save
        ld a,(sides)            ; the IPL and DINFO on track 1 (cylinder 0, side 1)
        cp 2
        jr c,bs_noti
        ld a,1
        call read_track
        jr c,bs_noti
        ld a,1                  ; IPL: 03h "IPLPRO" name
        call find_sector
        jr c,bs_noipl
        ld de,ipl
        ld b,18
bs_ipl:
        ld a,(hl)
        cpl
        ld (de),a
        inc hl
        inc de
        djnz bs_ipl
bs_noipl:
        ld a,16                 ; DINFO: volume, used, all
        call find_sector
        jr c,bs_noti
        ld de,dinfo
        ld b,6
bs_dinfo:
        ld a,(hl)
        cpl
        ld (de),a
        inc hl
        inc de
        djnz bs_dinfo
        ld a,1
        ld (dinfo_ok),a
bs_noti:
        call ln_new             ; "Sharp Disk BASIC, IPL NAME"
        ld hl,s_basic
        call API_STRCPY
        call ipl_name
        call ln_end
        ld a,(dinfo_ok)
        or a
        jr z,bs_list
        call ln_new             ; "Volume 106, 440 of 1119 sectors used, 169 KB free"
        ld hl,s_volume
        call API_STRCPY
        ld a,(dinfo)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_comma
        call API_STRCPY
        ld hl,(dinfo+2)
        call API_DEC16
        ld hl,s_of
        call API_STRCPY
        ld hl,(dinfo+4)
        call API_DEC16
        ld hl,s_used
        call API_STRCPY
        ld hl,(dinfo+4)         ; free: (all - used) / 4 KB
        ld bc,(dinfo+2)
        or a
        sbc hl,bc
        jr nc,bs_free
        ld hl,0
bs_free:
        srl h
        rr l
        srl h
        rr l
        call API_DEC16
        ld hl,s_kfree
        call API_STRCPY
        call ln_end
bs_list:
        call ln_new
        call ln_end
        ld hl,s_bhead
        call ln_text
        xor a
        ld (nfiles),a
        ld ix,SAVE
        ld b,64
bs_entry:
        push bc
        ld a,(ix+0)             ; mode (inverted): 0 free, 80h and more the volume
        cpl
        or a
        jr z,bs_skip
        cp 80h
        jr nc,bs_skip
        call bs_line
bs_skip:
        ld de,32
        add ix,de
        pop bc
        djnz bs_entry
        ld a,(nfiles)
        or a
        jr nz,bs_end
        ld hl,s_nofiles
        call ln_text
bs_end:
        jp dk_show

; bs_line: the file IX (32 bytes, inverted): "  1 OBJ  NAME              12345   1200  1200    224"
bs_line:
        push ix                 ; the entry not inverted to ENT
        pop hl
        ld de,ent
        ld b,32
bl_inv:
        ld a,(hl)
        cpl
        ld (de),a
        inc hl
        inc de
        djnz bl_inv
        call ln_new
        ld hl,nfiles
        inc (hl)
        ld l,(hl)
        ld h,0
        call ln_num3
        ld a,4
        call ln_col
        ld a,(ent)
        call ln_type
        ld a,9
        call ln_col
        ld hl,ent+1
        ld b,17
        call ln_sharp
        ld a,27
        call ln_col
        ld hl,(ent+20)
        call API_DEC16
        ld a,35
        call ln_col
        ld hl,(ent+22)
        call ln_hex4
        ld a,41
        call ln_col
        ld hl,(ent+24)
        call ln_hex4
        ld a,47
        call ln_col
        ld hl,(ent+30)
        call API_DEC16
        ld a,(ent+18)           ; protected
        or a
        jr z,bl_end
        ld a,55
        call ln_col
        ld hl,s_prot
        call API_STRCPY
bl_end:
        jp ln_end

; ipl_name: " , IPL NAME" when ipl holds 03h "IPLPRO" (Sharp ASCII up to 0Dh)
ipl_name:
        ld hl,ipl+1
        push de
        ld de,s_iplpro
        ld b,6
        call memeq
        pop de
        ret nz
        ld hl,s_ipl
        call API_STRCPY
        ld hl,ipl+7
        ld b,11
        jp ln_sharp

; ---- CP/M ----
cpm:
        ld a,(sides)            ; the IPL of the boot (cylinder 0, side 1: 256-byte sectors, inverted)
        cp 2
        jr c,cp_scan
        ld a,1
        call read_track
        jr c,cp_scan
        ld a,1
        call find_sector
        jr c,cp_scan
        ld de,ipl
        ld b,18
cp_ipl:
        ld a,(hl)
        cpl
        ld (de),a
        inc hl
        inc de
        djnz cp_ipl
cp_scan:
        ld a,(sides)            ; the tracks in the image
        ld b,a
        ld a,(tracks)
        call mul8
        ld (ntrk),a
        ld a,2                  ; the directory: the first track from the 3rd on whose first sector holds only
cp_track:                       ; CP/M entries and E5
        ld (dirtrk),a
        ld c,a
        ld a,(ntrk)
        cp c
        jp c,cp_nodir
        jp z,cp_nodir
        ld a,c
        call read_track
        jr c,cp_next
        call low_id             ; A = the lowest sector ID of the track
        ld (secid),a
        call find_sector
        jr c,cp_next
        call dir_sector         ; CF = 1: not a directory sector
        jr nc,cp_found
cp_next:
        ld a,(dirtrk)
        inc a
        cp 7
        jr c,cp_track
cp_nodir:
        call ln_new
        ld hl,s_cpm
        call API_STRCPY
        call ipl_name
        call ln_end
        ld hl,s_nodir
        call ln_text
        jp dk_show
cp_found:
        ld hl,0
        ld (nftab),hl
cp_sector:
        ld a,(secid)            ; the sectors of the directory in ID order while they are directory sectors
        call find_sector
        jr c,cp_list
        push hl
        call dir_sector
        pop hl
        jr c,cp_list
        call dir_add            ; its entries into FTAB
        ld hl,secid
        inc (hl)
        jr cp_sector
cp_list:
        call ln_new             ; "CP/M, IPL NAME"
        ld hl,s_cpm
        call API_STRCPY
        call ipl_name
        call ln_end
        call ln_new             ; "Directory on track 4, 12 files, 345 KB"
        ld hl,s_dirtrk
        call API_STRCPY
        ld a,(dirtrk)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_comma
        call API_STRCPY
        ld hl,(nftab)
        call API_DEC16
        ld hl,s_files2
        call API_STRCPY
        call total_kb
        call API_DEC16
        ld hl,s_kb
        call API_STRCPY
        ld a,(ftfull)
        or a
        jr z,cp_hl
        ld hl,s_more
        call API_STRCPY
cp_hl:
        call ln_end
        call ln_new
        call ln_end
        ld hl,(nftab)           ; three files to a row
        ld a,h
        or l
        jr nz,cp_rows
        ld hl,s_nofiles
        call ln_text
        jp dk_show
cp_rows:
        call cpm_rows
        jp dk_show

; the CP/M directory: cpmdir.inc (FTAB, FTAB_MAX above); dir_sector, dir_add with the entries of a sector
dir_sector:
        call sec_entries
        jp cpm_dir_check
dir_add:
        call sec_entries
        jp cpm_dir_add

; sec_entries: B = the entries of a sector (seclen / 32). Keeps HL, DE
sec_entries:
        ld a,(seclen+1)
        ld c,a
        ld a,(seclen)
        ld b,5
se_sh:
        srl c
        rra
        djnz se_sh
        ld b,a
        ret

        include "cpmdir.inc"

; ---- the tracks ----
; read_track: the track A (DSK order) into TRK and SECT. Out: CF = 1 no such track or an error
read_track:
        ld (trkno),a
        ld hl,256               ; its offset: 256 + the sizes of the tracks before it
        ld (iv_tgt),hl
        ld hl,0
        ld (iv_tgt+2),hl
        ld c,0
rt_sum:
        ld a,(trkno)
        cp c
        jr z,rt_at
        push bc
        ld a,c
        call trk_size
        ex de,hl
        call iv_add_tgt
        pop bc
        inc c
        jr rt_sum
rt_at:
        ld a,(trkno)
        call trk_size
        ld a,h
        or l
        scf
        ret z                   ; not formatted
        ld (trklen),hl
        call iv_goto
        ret c
        ld hl,TRKI
        ld bc,256
        call iv_read
        ld hl,TRKI
        ld de,s_tinfo
        ld b,10
        call memeq
        scf
        ret nz
        ld a,(TRKI+15h)           ; the sectors
        cp 30
        jr c,rt_n
        ld a,29
rt_n:
        ld (nsect),a
        ld ix,TRKI+18h
        ld iy,SECT
        ld hl,TRK
        ld b,a
        ld de,0                 ; the bytes of the data
        ld a,b
        or a
        jr z,rt_read
rt_sec:
        push bc
        ld a,(ix+2)             ; id
        ld (iy+0),a
        ld (iy+1),l
        ld (iy+2),h
        ld c,(ix+6)             ; its length: Extended: the actual, else 128 << N
        ld b,(ix+7)
        ld a,(ext)
        or a
        jr nz,rt_len
        ld bc,128
        ld a,(ix+3)
        and 7
rt_shl:
        or a
        jr z,rt_len
        sla c
        rl b
        dec a
        jr rt_shl
rt_len:
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,8
        add ix,bc
        ld bc,3
        add iy,bc
        pop bc
        djnz rt_sec
rt_read:
        ld a,d                  ; at most TRK_MAX bytes of data
        cp high TRK_MAX
        jr c,rt_rd
        ld de,TRK_MAX
rt_rd:
        ld b,d
        ld c,e
        ld hl,TRK
        call iv_read
        ld a,(TRKI+18h+3)         ; the sector length of the first one (for dir_sector)
        and 7
        ld hl,128
rt_sl:
        or a
        jr z,rt_sle
        add hl,hl
        dec a
        jr rt_sl
rt_sle:
        ld (seclen),hl
        or a
        ret

; trk_size: HL = the size of the track A in the DSK file. Keeps BC? no: keeps nothing but IX, IY
trk_size:
        ld e,a
        ld a,(ext)
        or a
        jr z,ts_std
        ld d,0
        ld hl,DSKI+34h
        add hl,de
        ld h,(hl)
        ld l,0
        ret
ts_std:
        ld hl,(DSKI+32h)
        ret

; find_sector: HL = the data of the sector with the ID A of the track read. CF = 1 none
find_sector:
        ld c,a
        ld hl,SECT
        ld a,(nsect)
        or a
        scf
        ret z
        ld b,a
fs_loop:
        ld a,(hl)
        cp c
        jr z,fs_found
        inc hl
        inc hl
        inc hl
        djnz fs_loop
        scf
        ret
fs_found:
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or a
        ret

; low_id: A = the lowest sector ID of the track read
low_id:
        ld hl,SECT
        ld a,(nsect)
        ld b,a
        ld c,0FFh
li_loop:
        ld a,(hl)
        cp c
        jr nc,li_next
        ld c,a
li_next:
        inc hl
        inc hl
        inc hl
        djnz li_loop
        ld a,c
        ret

; mul8: A = A * B (small numbers)
mul8:
        ld c,a
        xor a
        inc b
        dec b
        ret z
m8_loop:
        add a,c
        djnz m8_loop
        ret

; memeq: Z = the B bytes at HL and DE are equal
memeq:
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz memeq
        ret

        include "imgview.inc"
        include "viewer.inc"

s_ext:
        defb 'EXTENDED'
s_std:
        defb 'MV - CPC'
s_tinfo:
        defb 'Track-Info'
s_iplpro:
        defb 'IPLPRO'
s_title:
        defb 'Disk image ', 0
s_basic:
        defb 'Sharp Disk BASIC (MZ-800)', 0
s_cpm:
        defb 'CP/M', 0
s_ipl:
        defb ', IPL ', 0
s_volume:
        defb 'Volume ', 0
s_comma:
        defb ', ', 0
s_of:
        defb ' of ', 0
s_used:
        defb ' sectors used, ', 0
s_kfree:
        defb ' KB free', 0
s_bhead:
        defb '  # Type Name              Size    Load  Exec  Sector', 0
s_prot:
        defb 'protected', 0
s_nofiles:
        defb 'No files.', 0
s_dirtrk:
        defb 'Directory on track ', 0
s_files2:
        defb ' files, ', 0
s_kb:
        defb ' KB', 0
s_more:
        defb ' (more not listed)', 0
s_nodir:
        defb 'No CP/M directory found on tracks 2-6.', 0
s_nofile:
        defb 'Select a DSK file.', 0
s_err:
        defb 'Cannot read the file.', 0
s_notdsk:
        defb 'Not a DSK image (no EXTENDED CPC DSK or MV - CPC).', 0
s_baddsk:
        defb 'The DSK image is damaged (track 0).', 0

path:       defw 0
ext:        defb 0
tracks:     defb 0
sides:      defb 0
trkno:      defb 0
trklen:     defw 0
nsect:      defb 0
seclen:     defw 0
secid:      defb 0
dirtrk:     defb 0
nfiles:     defb 0
ntrk:       defb 0
dinfo_ok:   defb 0
dinfo:      defs 6
ipl:        defs 18
ent:        defs 32
title:      defs 80

mod_end:
