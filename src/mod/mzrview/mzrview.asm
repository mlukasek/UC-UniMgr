; Module MZRVIEW: an MZR (or IMG) image of the RAM disk (M in the browser, Disk menu): its size, the boot header the
; Unicard firmware checks (A5h first, byte 8 = the number of 1 bits in bytes 0-7: the card boots from the image),
; then the files of the RAM file of MZ-800 BASIC (its device RAM:, since 2026-11-15, measured with BASIC 1Z-016A in
; the emulator, tools/emu/basic_ramdisk.py): at 0 the capacity (C000h), the first free byte and 08h-0Fh in bytes
; 8-15; from 10h the files one after another: the length of the rest (2 bytes), the state (00: closed), the header
; block (00, 40h 00h, 64 bytes as a QD header: type, name 17, size at +20, load +22, exec +24), the data blocks (05,
; length, data); and the files of its CP/M directories (cpmdir.inc, since 2026-11-15):
;   - at 0: Lamac's CP/M RAM disk (its E:; entry 0 is its mark: user 1Fh, bytes 8-15 = 08h-0Fh; the directory is
;     block 0, 4 KB, 128 entries; 4 KB blocks, measured in the emulator), or another CP/M directory there (a RomWBW
;     RAM floppy, 512 entries at most);
;   - at 16 KB: RomWBW hd1k slice 0 (2 reserved tracks of 16 x 512 B, 1024 entries, 4 KB blocks: ucrd16.img);
;   - at 8 MB + 16 KB: slice 1, only with SEEK (the UC API rev 2: else 8 MB would be read first, a minute).
; Without a CP/M directory: a map of the blocks holding data ("#") and the empty ones (".": only 00h or only FFh)
; of its first 1 MB at most (blocks of 256 B to 1 KB; the original RAM disk had 64 KB). The map reads the data port
; itself and compares on the fly; a window shows the KB read, ESC stops the map there.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

FTAB        equ 6000h           ; CP/M: the files of one directory (16 bytes each, cpmdir.inc),
FTAB_MAX    equ 360
HTAB        equ 7680h           ; a hash byte each (up to 77E7h)
SECT        equ 7800h           ; a sector of 512 bytes read (16 directory entries)
BLK         equ 6000h           ; the map: one block read (1 KB at most here: bigger blocks go in 1 KB parts; no
                                ; CP/M directory then: FTAB unused)
IV_LINES    equ 8000h           ; imgview.inc: the lines in the directory area (MF_DIRAREA), 16 KB,
IV_LINES_END equ 0C000h
IV_IDX      equ 7A00h           ; their starts (IV_MAX words), IV_SCRATCH 256 bytes
IV_MAX      equ 640
IV_SCRATCH  equ 7F00h
SLICE1      equ 80h             ; RomWBW hd1k slice 1 at 8 MB (its byte 2 of the offset) + 16 KB
BLK_PART    equ 400h
MAP_W       equ 64              ; blocks a row
MAP_MAX     equ 1024            ; blocks at most
BLK_MAX     equ 4               ; their size at most 4 x 256 B: the map covers 1 MB at most
PR_EVERY    equ 32              ; blocks between two looks at the progress and ESC

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_DIRAREA+MF_VIEW, MENU_NONE, 0, 0       ; (MF_DIRAREA: the lines in 8000h-BFFFh; a viewer: V, F3)
        defw mod_end-MOD_BASE
        defw mr_run, mr_run     ; (the file entry: CR on an IMG; CR on an MZR mounts it, the core)
        defw 0
        defb 'RAM disk contents'
        defs MOD_BASE+MH_EXTS-$
        defb 'MZR', 'IMG', 0, 0, 0, 0, 0, 0     ; (IMG: RomWBW's ucrd16.img)
        defs MOD_BASE+MH_LEN-$

; ---- mr_run: HL = full path, A = type, B = flags ----
mr_run:
        bit 0,b
        jr z,mr_file
        ld hl,s_nofile
        jp API_MSG
mr_file:
        ld (path),hl
        call iv_lines_init
        ld hl,(path)
        call iv_open
        ld hl,s_err
        jp c,API_MSG
        ld hl,size
        call API_FSIZE
        ld hl,(size)            ; empty
        ld a,h
        or l
        ld hl,(size+2)
        or h
        or l
        jr nz,mr_some
        call API_FCLOSE
        ld hl,s_empty
        jp API_MSG
mr_some:
        call ln_new             ; "Size 65536 bytes (64 KB)"
        ld hl,s_size
        call API_STRCPY
        ld hl,size
        call API_DEC32
        ld hl,s_bytes
        call API_STRCPY
        call size_kb
        call API_DEC16
        ld hl,s_kb
        call API_STRCPY
        call ln_end
        ld ix,dr_win            ; the window: the directory being read and its files so far
        call API_WIN_OPEN
        call sec_read           ; the first sector: the boot header, a CP/M directory at 0
        ld hl,SECT
        ld de,head
        ld bc,9
        ldir
        call boot_line
        xor a
        ld (ndirs),a
        ld (slice0),a
        call basic_mark         ; at 0: the RAM file of MZ-800 BASIC
        jr nz,mr_cpm0
        call basic_list
        jr mr_slice0
mr_cpm0:
        call lamac_mark         ; at 0: Lamac's CP/M RAM disk (its mark, the directory 4 KB) or another CP/M
        ld hl,s_lamac
        ld b,8
        jr z,mr_at0
        ld hl,s_at0
        ld b,32
mr_at0:
        call dir_here
mr_slice0:
        ld hl,4000h             ; 16 KB: RomWBW hd1k slice 0
        ld (iv_tgt),hl
        ld hl,0
        ld (iv_tgt+2),hl
        ld hl,s_slice0
        call dir_at
        ld (slice0),a
        ld hl,4000h             ; 8 MB + 16 KB: slice 1 (with SEEK only)
        ld (iv_tgt),hl
        ld hl,SLICE1
        ld (iv_tgt+2),hl
        call fits
        jr c,mr_dirs
        ld a,(iv_seekok)
        or a
        jr z,mr_noseek
        ld hl,s_slice1
        call dir_at
        jr mr_dirs
mr_noseek:
        ld a,(slice0)           ; an hd1k image on fw 0.26: slice 1 not read
        or a
        jr z,mr_dirs
        call ln_new
        call ln_end
        ld hl,s_noslice1
        call ln_text
mr_dirs:
        call API_WIN_CLOSE
        ld a,(ndirs)
        or a
        jr z,mr_map0
        call API_FCLOSE
        jp mr_title
mr_map0:                        ; no CP/M directory: the map of the blocks, from the start again
        call API_FCLOSE
        ld hl,(path)
        call iv_open
        ld hl,s_err
        jp c,API_MSG
        call blk_size           ; the block: 256 B, or bigger so that the map has at most MAP_MAX blocks
        ld hl,BLK
        call read_block
        ld (used0),a
        call ln_new
        call ln_end
        call ln_new             ; "Map: one character = 256 bytes, # data, . empty"
        ld hl,s_map1
        call API_STRCPY
        ld hl,(bsize)
        call API_DEC16
        ld hl,s_map2
        call API_STRCPY
        call ln_end
        jp mr_maprun

; boot_line: "Boot header A5 00 ...: the Unicard boots from this image" (head: the first 9 bytes) or none
boot_line:
        call ln_new
        ld a,(head)
        cp 0A5h
        jr nz,mr_noboot
        ld hl,head              ; the 1 bits of bytes 0-7
        ld b,8
        ld c,0
mr_bits:
        ld a,(hl)
mr_bit:
        or a
        jr z,mr_bnext
        srl a
        jr nc,mr_bit
        inc c
        jr mr_bit
mr_bnext:
        inc hl
        djnz mr_bits
        ld a,(head+8)
        cp c
        jr nz,mr_noboot
        ld hl,s_boot            ; "Boot header A5 00 ...: the Unicard boots from this image"
        call API_STRCPY
        ld hl,head
        ld b,9
mr_hex:
        ld a,(hl)
        call API_HEX2
        ld a,' '
        ld (de),a
        inc de
        inc hl
        djnz mr_hex
        ld hl,s_boot2
        call API_STRCPY
        jp ln_end
mr_noboot:
        ld hl,s_noboot
        call API_STRCPY
        jp ln_end

; sec_read: the next 512 bytes of the file to SECT
sec_read:
        ld hl,SECT
        ld bc,512
        jp iv_read

; lamac_mark: Z when the sector read starts with the mark of Lamac's CP/M RAM disk: user 1Fh, bytes 8-15 = 08h-0Fh
lamac_mark:
        ld hl,SECT
        ld a,(hl)
        cp 1Fh
        ret nz
        ld l,low (SECT+8)
        ld a,8
lm_byte:
        cp (hl)
        ret nz
        inc hl
        inc a
        cp 10h
        jr nz,lm_byte
        ret

; basic_mark: Z when the sector read starts as the RAM file of MZ-800 BASIC: 08h-0Fh in bytes 8-15, the first free
; byte from 10h up to the capacity, the capacity at least 100h and not past the file
basic_mark:
        ld hl,SECT+8
        ld a,8
bm_byte:
        cp (hl)
        ret nz
        inc hl
        inc a
        cp 10h
        jr nz,bm_byte
        ld hl,(SECT)            ; the capacity: 100h or more
        ld a,h
        or a
        jr z,bm_no
        ld de,(size)            ; not past the file (a file of 64 KB or more: any)
        ld a,(size+2)
        ld c,a
        ld a,(size+3)
        or c
        jr nz,bm_cap
        ex de,hl
        or a
        sbc hl,de
        jr c,bm_no
        ex de,hl
bm_cap:
        ld de,(SECT+2)          ; the first free byte: 10h up to the capacity
        ex de,hl
        ld bc,10h
        or a
        sbc hl,bc
        jr c,bm_no
        add hl,bc
        ex de,hl                ; HL = capacity, DE = first free
        or a
        sbc hl,de
        jr c,bm_no
        xor a                   ; Z
        ret
bm_no:
        or 1                    ; NZ
        ret

; basic_list: the files of the BASIC RAM file: "MZ-800 BASIC RAM file (RAM:): 6365 of 49136 bytes used", the head
; of the columns, a line a file (as mzqview), "9 files, 6211 bytes"; a file not closed (its length 0) ends it
basic_list:
        ld hl,ndirs
        inc (hl)
        ld hl,s_basic
        ld (dtitle),hl
        ld hl,0
        ld (nftab),hl
        call dr_show
        ld hl,(SECT+2)          ; the first free byte, the capacity
        ld (bfree),hl
        ld hl,(SECT)
        ld (bcap),hl
        call ln_new
        call ln_end
        call ln_new
        ld hl,s_basic
        call API_STRCPY
        ld hl,s_colon
        call API_STRCPY
        ld hl,(bfree)
        ld bc,10h
        or a
        sbc hl,bc
        call API_DEC16
        ld hl,s_of
        call API_STRCPY
        ld hl,(bcap)
        ld bc,10h
        or a
        sbc hl,bc
        call API_DEC16
        ld hl,s_bused
        call API_STRCPY
        call ln_end
        ld hl,s_bhead
        call ln_text
        xor a
        ld (bfiles),a
        ld hl,0
        ld (bbytes),hl
        ld hl,10h               ; the first file
bl_file:
        ld (boff),hl
        ld de,(bfree)           ; up to the first free byte
        or a
        sbc hl,de
        jr nc,bl_end
        ld hl,(boff)
        ld (iv_tgt),hl
        ld hl,0
        ld (iv_tgt+2),hl
        call go_tgt
        jr c,bl_end
        ld hl,SECT              ; its length, state, header block (69 bytes)
        ld bc,69
        call iv_read
        ld hl,(SECT)
        ld a,h
        or l
        jr z,bl_end             ; not closed (WOPEN without CLOSE)
        call bl_line
        ld hl,(boff)            ; the next file: + 2 + its length
        inc hl
        inc hl
        ld de,(SECT)
        add hl,de
        jr nc,bl_file
bl_end:
        call ln_new             ; "9 files, 6211 bytes"
        ld a,(bfiles)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_files
        call API_STRCPY
        ld hl,(bbytes)
        call API_DEC16
        ld hl,s_bbytes
        call API_STRCPY
        jp ln_end

; bl_line: "  1 BTX  NAME              12345   0000  0000" of the header at SECT+5
bl_line:
        call ln_new
        ld hl,bfiles
        inc (hl)
        ld l,(hl)
        ld h,0
        ld (nftab),hl
        call ln_num3
        ld a,4
        call ln_col
        ld a,(SECT+5)           ; type
        call ln_type
        ld a,9
        call ln_col
        ld hl,SECT+6            ; the name (Sharp ASCII)
        ld b,17
        call ln_sharp
        ld a,27
        call ln_col
        ld hl,(SECT+5+20)       ; size
        push hl
        ld bc,(bbytes)
        add hl,bc
        ld (bbytes),hl
        pop hl
        call API_DEC16
        ld a,35
        call ln_col
        ld hl,(SECT+5+22)       ; load
        call ln_hex4
        ld a,41
        call ln_col
        ld hl,(SECT+5+24)       ; exec
        call ln_hex4
        jp ln_end

; fits: CF = 0 when the file has a sector at iv_tgt (size >= iv_tgt + 512)
fits:
        ld hl,(size)
        ld de,(iv_tgt)
        or a
        sbc hl,de
        ld hl,(size+2)
        ld de,(iv_tgt+2)
        sbc hl,de
        ret c                   ; size < tgt
        ld a,h                  ; HL:(low word) = size - tgt: at least 512?
        or l
        ret nz                  ; CF = 0
        ld hl,(size)
        ld de,(iv_tgt)
        or a
        sbc hl,de
        ld de,512
        or a
        sbc hl,de
        ret

; dir_at: the CP/M directory at iv_tgt (when the file reaches past it), the title HL. Out: A = 1 found, else 0
dir_at:
        push hl
        call fits
        pop hl
        ld a,0
        ret c
        push hl
        call go_tgt
        pop hl
        ld a,0
        ret c
        push hl
        call sec_read
        pop hl
        ld b,64                 ; 1024 entries at most
        ; fall through

; dir_here: the CP/M directory from the sector in SECT on (at most B sectors), its title HL: its lines. Out: A = 1
; found, else 0
dir_here:
        ld (dtitle),hl
        ld hl,0
        ld (nftab),hl
        call dr_show
        call dir_scan
        or a
        ret z
        ld hl,ndirs
        inc (hl)
        call dir_lines
        ld a,1
        ret

; dir_scan: while the sectors from SECT on hold only CP/M entries (at most B), their entries into FTAB. Out: A = the
; sectors taken (0: no directory)
dir_scan:
        ld a,b
        ld (dmax),a
        xor a
        ld (dsec),a
        ld (ftfull),a
        ld hl,0
        ld (nftab),hl
dsn_sector:
        ld hl,SECT
        ld b,16
        call cpm_dir_check
        jr c,dsn_end
        ld hl,SECT
        ld b,16
        call cpm_dir_add
        ld hl,dsec
        inc (hl)
        ld a,(hl)               ; the window every 8 sectors (its drawing is slower than a sector)
        and 7
        call z,dr_show
        ld hl,dsec
        ld a,(dmax)
        cp (hl)
        jr z,dsn_end
        call sec_read
        jr dsn_sector
dsn_end:
        ld a,(dsec)
        ret

; dir_lines: an empty line, "TITLE: 4 files, 57 KB", the files three to a row
dir_lines:
        call ln_new
        call ln_end
        call ln_new
        ld hl,(dtitle)
        call API_STRCPY
        ld hl,s_colon
        call API_STRCPY
        ld hl,(nftab)
        call API_DEC16
        ld hl,s_files
        call API_STRCPY
        call total_kb
        call API_DEC16
        ld hl,s_kbs
        call API_STRCPY
        ld a,(ftfull)
        or a
        jr z,dl_end
        ld hl,s_more
        call API_STRCPY
dl_end:
        call ln_end
        ld hl,(nftab)
        ld a,h
        or l
        jp nz,cpm_rows
        ld hl,s_nofiles
        jp ln_text

; dr_show: "TITLE: 12 files" in the window
dr_show:
        ld de,pbuf
        ld hl,(dtitle)
        call API_STRCPY
        ld hl,s_colon
        call API_STRCPY
        ld hl,(nftab)
        call API_DEC16
        ld hl,s_files0
        call API_STRCPY
        ld ix,dr_win
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,pbuf
        ld b,DR_W-4
        jp API_PUTSN

DR_W        equ 50
dr_win:
        defb 10, 0+(80-DR_W)/2, 5, DR_W
        defw s_dr_t, dr_draw
dr_draw:
        ret

; go_tgt: the file to iv_tgt: SEEK, forwards by reading, backwards by opening it again. Out: CF = 1 error
go_tgt:
        ld a,(iv_seekok)
        or a
        jp nz,iv_goto
        ld hl,(iv_tgt)          ; target before the position: from the start again
        ld de,(iv_pos)
        or a
        sbc hl,de
        ld hl,(iv_tgt+2)
        ld de,(iv_pos+2)
        sbc hl,de
        jp nc,iv_goto
        call API_FCLOSE
        ld hl,(iv_tgt)
        push hl
        ld hl,(iv_tgt+2)
        push hl
        ld hl,(path)
        call iv_open            ; (the position 0)
        pop hl
        ld (iv_tgt+2),hl
        pop hl
        ld (iv_tgt),hl
        ret c
        jp iv_goto

mr_maprun:
        ld hl,0
        ld (nblk),hl
        ld (nused),hl
        xor a
        ld (stopped),a
        ld ix,pr_win            ; the progress window
        call API_WIN_OPEN
        ld a,(used0)            ; the first block is read
        jr mr_mark
mr_next:
        ld hl,(nblk)            ; all of the file, at most MAP_MAX blocks
        ld de,(nall)
        or a
        sbc hl,de
        jr nc,mr_done
        call API_BREAK          ; ESC held: the map stops here
        jr nz,mr_stop
        ld a,(nblk)
        and PR_EVERY-1
        call z,mr_progress
        call rb_fast
mr_mark:
        push af
        ld hl,(nblk)            ; a new row every MAP_W blocks: "  64K ####...."
        ld a,l
        and MAP_W-1
        jr nz,mr_cell
        ld a,(nblk)
        or a
        jr nz,mr_rowend
        ld a,(nblk+1)
        or a
        jr z,mr_row
mr_rowend:
        ld de,(lp)
        call ln_end
mr_row:
        call ln_new
        ld hl,(nblk)            ; the offset of the row in KB
        ld bc,(bsize)
        call mul16_kb
        call ln_kb5
        ld a,' '
        ld (de),a
        inc de
        ld (lp),de
mr_cell:
        pop af
        ld de,(lp)
        ld (de),a
        inc de
        ld (lp),de
        cp '#'
        jr nz,mr_cnt
        ld hl,(nused)
        inc hl
        ld (nused),hl
mr_cnt:
        ld hl,(nblk)
        inc hl
        ld (nblk),hl
        jr mr_next
mr_stop:
        ld a,1
        ld (stopped),a
mr_release:                     ; until ESC is up (else the pager would take it)
        call API_FRAME
        call API_BREAK
        jr nz,mr_release
mr_done:
        call API_WIN_CLOSE
        ld de,(lp)
        call ln_end
        call API_FCLOSE
        call ln_new
        call ln_end
        call ln_new             ; "12 of 256 blocks hold data"
        ld hl,(nused)
        call API_DEC16
        ld hl,s_of
        call API_STRCPY
        ld hl,(nblk)
        call API_DEC16
        ld hl,s_used
        call API_STRCPY
        ld a,(cut)
        or a
        jr z,mr_nocut
        ld hl,s_cut
        call API_STRCPY
mr_nocut:
        ld a,(stopped)
        or a
        jr z,mr_nostop
        ld hl,s_stopped
        call API_STRCPY
mr_nostop:
        call ln_end
mr_title:
        ld de,title             ; "RAM disk image PATH"
        ld hl,s_title
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 60
        jr c,mr_tpath
        ld c,a
        ld b,0
        add hl,bc
mr_tpath:
        call API_STRCPY
        ld hl,title
        jp pg_show

; size_kb: HL = the size in KB, up (bytes 1-3 of size / 4 + any rest)
size_kb:
        ld hl,(size+1)
        ld a,(size+3)
        srl a
        rr h
        rr l
        srl a
        rr h
        rr l
        ld a,(size)             ; a rest below 1 KB: one more
        or a
        jr nz,sk_up
        ld a,(size+1)
        and 3
        ret z
sk_up:
        inc hl
        ret

; blk_size: bsize = 256, doubled while the blocks of the file are more than MAP_MAX; nall = the blocks (at most
; MAP_MAX, cut = 1 when the file is longer)
blk_size:
        ld hl,256
        ld (bsize),hl
        xor a
        ld (cut),a
bk_try:
        call blocks             ; HL = the blocks of bsize, CF = 1 over 65535
        jr c,bk_double
        ld de,MAP_MAX+1
        or a
        sbc hl,de
        add hl,de
        jr c,bk_ok
bk_double:
        ld hl,(bsize)
        ld a,h
        cp BLK_MAX              ; 1 KB blocks at most (1 MB)
        jr nc,bk_cut
        add hl,hl
        ld (bsize),hl
        jr bk_try
bk_cut:
        ld a,1
        ld (cut),a
        ld hl,MAP_MAX
bk_ok:
        ld (nall),hl
        ret

; blocks: HL = size / bsize, up (bsize a power of 2, 256 or more). CF = 1 too many
blocks:
        ld hl,(size+1)          ; size / 256 (24 bits in A:H:L) + 1 when a rest
        ld a,(size+3)
        ld c,a
        ld a,(size)
        or a
        jr z,bl_exact
        inc hl
        ld a,h
        or l
        jr nz,bl_exact
        inc c
bl_exact:
        ld de,(bsize)           ; / (bsize / 256) with rounding up
        ld a,d
bl_div:
        rra
        jr c,bl_done
        ld b,a
        srl c                   ; C:H:L / 2, up
        rr h
        rr l
        jr nc,bl_nr
        inc hl
        ld a,h
        or l
        jr nz,bl_nr
        inc c
bl_nr:
        ld a,b
        jr bl_div
bl_done:
        ld a,c
        or a
        ret z                   ; CF = 0
        scf
        ret

; read_block: one block of bsize (in parts of BLK_PART) to HL; A = '#' data, '.' only 00h or only FFh
read_block:
        ld a,'.'
        ld (bstate),a
        ld hl,(bsize)
        ld (bleft),hl
rb_part:
        ld hl,(bleft)
        ld a,h
        or l
        jr z,rb_end
        ld bc,BLK_PART
        or a
        sbc hl,bc
        jr nc,rb_full
        ld bc,(bleft)
        ld hl,0
rb_full:
        ld (bleft),hl
        push bc
        ld hl,BLK
        call iv_read
        pop bc
        ld a,(bstate)           ; data in this part?
        cp '#'
        jr z,rb_part
        ld hl,BLK
        ld a,(hl)
        or a
        jr z,rb_same
        inc a
        jr nz,rb_data           ; neither 00h nor FFh
rb_same:
        ld e,(hl)
rb_scan:
        ld a,(hl)
        cp e
        jr nz,rb_data
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,rb_scan
        jr rb_part
rb_data:
        ld a,'#'
        ld (bstate),a
        jr rb_part
rb_end:
        ld a,(bstate)
        ret

; rb_fast: one block of bsize straight from the data port: A = '.' when it holds only its first byte, 00h or FFh,
; else '#' (once it differs the rest is only read, API_FREAD). A byte every 44 T: INIR (21 T) and the compare unrolled
; by 8 (25 T) made the card's VGA wave and its network slow (2026-11-16, docs/hw-otazky.md 40: 42 T is clean)
rb_fast:
        ld a,(bsize+1)
        ld d,a                  ; D = its parts of 256 bytes
        ld c,UC_DATA
        in e,(c)                ; the first byte
        ld b,255                ; the rest of the first part
        ld a,e
        or a
        jr z,rf_cmp
        inc a
        jr nz,rf_rest           ; neither 00h nor FFh: data
rf_cmp:
        in a,(c)                ; 12
        cp e                    ; 4
        jr nz,rf_diff           ; 7
        nop                     ; 4
        nop                     ; 4
        djnz rf_cmp             ; 13: 44 T a byte
        dec d
        jr nz,rf_cmp            ; (B = 0: the next 256)
        ld a,'.'
        ret
rf_diff:                        ; data: B - 1 bytes left in this part
        dec b
rf_rest:                        ; B bytes left in this part (0 none), D - 1 whole parts: read them away
        dec d
        ld c,b
        ld b,d
        ld hl,BLK               ; (1 KB at most)
        call API_FREAD
        ld a,'#'
        ret

; mr_progress: "N KB of M KB read" and the progress bar (API_PBAR) in the window
mr_progress:
        ld hl,(nblk)
        ld bc,(bsize)
        call mul16_kb
        ld de,pbuf
        call API_DEC16
        ld hl,s_kb_of
        call API_STRCPY
        ld hl,(nall)
        ld bc,(bsize)
        call mul16_kb
        call API_DEC16
        ld hl,s_kb_end
        call API_STRCPY
        ld ix,pr_win
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,pbuf
        ld b,PR_W-4
        call API_PUTSN
        ld hl,(nblk)            ; the percent: nblk * 100 / nall, both halved until nall is below 256
        ld de,(nall)
mp_scale:
        ld a,d
        or a
        jr z,mp_pct
        srl d
        rr e
        srl h
        rr l
        jr mp_scale
mp_pct:
        ld a,e
        or a
        ret z
        ld c,e
        ld h,0                  ; L (at most nall) * 100
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        call API_DIV8
        push hl
        ld de,3*256+0           ; the whole width (win_goto: inside the frame and its space), a free row around
        call API_WIN_GOTO
        pop hl
        ld a,l
        ld b,PR_W-4
        jp API_PBAR

PR_W        equ 40
pr_win:
        defb 9, 0+(80-PR_W)/2, 8, PR_W
        defw s_pr_t, pr_draw
pr_draw:                        ; ESC, the progress so far
        ld de,5*256+1
        call API_WIN_GOTO
        ld hl,s_pr_esc
        call API_PUTS
        jp mr_progress

; mul16_kb: HL = HL * BC / 1024 (the offset in KB; BC a multiple of 256). Keeps DE
mul16_kb:
        push de
        call mk_mul
        pop de
        ret
mk_mul:
        ld a,b                  ; BC / 256 = B: HL * B / 4
        ld de,0
        ex de,hl
mk_loop:
        or a
        jr z,mk_div
        add hl,de
        dec a
        jr mk_loop
mk_div:
        srl h
        rr l
        srl h
        rr l
        ret

; ln_kb5: HL as "nnnnnK" right-aligned in 6 characters to DE
ln_kb5:
        push de
        ld de,numbuf
        call API_DEC16
        xor a
        ld (de),a
        ex de,hl                ; the digits: 5 - their count spaces before
        ld de,numbuf
        or a
        sbc hl,de
        ld a,5
        sub l
        pop de
        jr c,lk_num
        jr z,lk_num
        ld b,a
lk_sp:
        ld a,' '
        ld (de),a
        inc de
        djnz lk_sp
lk_num:
        ld hl,numbuf
        call API_STRCPY
        ld a,'K'
        ld (de),a
        inc de
        ret

        include "cpmdir.inc"
        include "imgview.inc"
        include "viewer.inc"

s_size:
        defb 'Size ', 0
s_bytes:
        defb ' bytes (', 0
s_kb:
        defb ' KB)', 0
s_boot:
        defb 'Boot header ', 0
s_boot2:
        defb '(the Unicard boots from it)', 0
s_noboot:
        defb 'No boot header (A5h and the count of its 1 bits).', 0
s_map1:
        defb 'Map: a character = ', 0
s_map2:
        defb ' bytes, # data, . empty (only 00h or FFh)', 0
s_of:
        defb ' of ', 0
s_used:
        defb ' blocks hold data', 0
s_cut:
        defb ' (the map shows the first 1 MB)', 0
s_stopped:
        defb ' (stopped by ESC)', 0
s_pr_t:
        defb 'Map', 0
s_pr_esc:
        defb 'ESC stops the map here', 0
s_kb_of:
        defb ' KB of ', 0
s_kb_end:
        defb ' KB read', 0
s_title:
        defb 'RAM disk image ', 0
s_nofile:
        defb 'Select an MZR file.', 0
s_basic:
        defb 'MZ-800 BASIC RAM file (RAM:)', 0
s_bused:
        defb ' bytes used', 0
s_bhead:
        defb '  # Type Name              Size    Load  Exec', 0
s_bbytes:
        defb ' bytes', 0
s_lamac:
        defb 'Lamac', 27h, 's CP/M RAM disk (E:)', 0
s_at0:
        defb 'CP/M directory at 0', 0
s_slice0:
        defb 'RomWBW slice 0 (hd1k)', 0
s_slice1:
        defb 'RomWBW slice 1 (hd1k)', 0
s_noslice1:
        defb 'RomWBW slice 1 not read: no SEEK (the card has the old API).', 0
s_colon:
        defb ': ', 0
s_files:
        defb ' files, ', 0
s_kbs:
        defb ' KB', 0
s_files0:
        defb ' files', 0
s_dr_t:
        defb 'Reading the directories', 0
s_more:
        defb ' (more not listed)', 0
s_nofiles:
        defb 'No files.', 0
s_err:
        defb 'Cannot read the file.', 0
s_empty:
        defb 'The file is empty.', 0

path:       defw 0
size:       defs 4
bsize:      defw 0
bleft:      defw 0
bstate:     defb 0
nall:       defw 0
nblk:       defw 0
nused:      defw 0
used0:      defb 0
cut:        defb 0
stopped:    defb 0
pbuf:       defs 64
lp:         defw 0
head:       defs 9
ndirs:      defb 0
bfree:      defw 0
bcap:       defw 0
boff:       defw 0
bbytes:     defw 0
bfiles:     defb 0
slice0:     defb 0
dtitle:     defw 0
dmax:       defb 0
dsec:       defb 0
numbuf:     defs 8
title:      defs 80

mod_end:
