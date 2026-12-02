; Module NEWIMG: a new empty image in the browser's directory (K in the browser, F5 Tools, Disk; the author 2026-11-25:
; "pusť se do 2 - vytváření prázdných obrazů", docs/napady.md). A list of the kinds, the name, then the file is written
; with a progress bar (ESC stops it and deletes the part written); the browser comes back on the new file. A new
; image goes to the module mounts at once (the author 2026-11-26: "po vytvoreni image by to melo nabidnout hned mount
; a defaultne na CR mountnout"): its question (the drive, as QD, as the RAM disk) with CR on the first button, ESC
; leaves it unmounted.
;   - MZQ: an empty formatted quick disk: 00 16 16 A5, 0 blocks, "CRC" (as mz800emu writes the header), zeros up to
;     the size of the firmware's QD (0EFFFh + 16);
;   - DSK, Sharp Disk BASIC (FSMZ) 40 or 80 cylinders x 2 sides x 16 x 256 B, as mzdisk --format-basic: the data
;     inverted (the MZ-800 FDC bus), filler FFh (00h), DINFO in block 15 (volume 0, the file area and used 30h, the
;     blocks), the directory in the blocks 16-23 (the first one begins 80h 01h), no IPLPRO; logical track T is DSK
;     track T xor 1 and the side in the sector IDs is inverted, as on a real Disk BASIC floppy;
;   - DSK, CP/M 360 KB, 720 KB (9 x 512 B) or 1.44 MB (18 x 512 B), as a floppy of Lamac's CP/M 1.4 and mzdisk
;     --format-cpm: filler E5h (an empty directory), the sectors interleaved (1,6,2,7,3,8,4,9,5; HD 1,7,13,2,...),
;     cylinder 0 side 1 the boot track of the MZ-800 (16 x 256 B, FFh, not bootable);
;   - MZR: a RAM disk of 64 KB, 256 KB or 1 MB, zeros.
; DSK is the Extended CPC DSK; every sector's data length is 128 << N (mzdisk 0.8.3: Greaseweazle needs it).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA, MENU_DISK, 'K', 0      ; (MF_DIRAREA: the browser on the new file afterwards)
        defw mod_end-MOD_BASE
        defw ni_run, 0
        defw 0
        defb 'New disk image'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

K_MZQ       equ 0               ; kinds
K_FSMZ      equ 1
K_CPM       equ 2
K_MZR       equ 3
NKINDS      equ 9
KREC        equ 8               ; a record: kind, cylinders / units, sectors, 0, label, default name
FILL_BUF    equ 6000h           ; 512 bytes of the filler
SPEC_BUF    equ 6200h           ; a special sector (DINFO, the first directory block)
TI_BUF      equ 6300h           ; Track-Info
DI_BUF      equ 6400h           ; Disk-Info
QD_SIZE     equ 0EFFFh+16       ; the firmware's QDISK_SIZE (emu_QD.h)
NAMEMAX     equ 31              ; the card's long names (fileman)
LIST_W      equ 50
LW          equ LIST_W-4
PR_W        equ 60

ni_run:
        call API_INFO
        push hl
        pop ix
        ld l,(ix+CI_CURPATH)
        ld h,(ix+CI_CURPATH+1)
        ld (curpp),hl
        ld l,(ix+CI_BRCUR)
        ld h,(ix+CI_BRCUR+1)
        ld (brcurp),hl
        ld hl,(curpp)           ; only on the SD card
        ld de,s_cloud
        ld b,6
        call pfx_cmp
        jr z,ni_net
        ld hl,(curpp)
        ld de,s_ftp
        ld b,4
        call pfx_cmp
        jr nz,ni_choose
ni_net:
        ld hl,s_net
        jp API_MSG

; ---- the kind ----
ni_choose:
        xor a
        ld (sel),a
        ld ix,lwin
        call API_WIN_OPEN
nc_key:
        call API_GETKEY
        jr c,nc_special
        cp 1Bh
        jp z,API_WIN_CLOSE
        cp 0Dh
        jr z,nc_done
        jr nc_key
nc_special:
        ld c,a
        ld a,(sel)
        ld b,a
        ld a,c
        cp K_UP
        jr nz,nc_down
        ld a,b
        or a
        jr z,nc_key
        dec a
        jr nc_move
nc_down:
        cp K_DOWN
        jr nz,nc_key
        ld a,b
        cp NKINDS-1
        jr z,nc_key
        inc a
nc_move:
        push af
        ld a,b
        call nc_invert
        pop af
        ld (sel),a
        call nc_invert
        jr nc_key
nc_done:
        call API_WIN_CLOSE
        ld a,(sel)              ; IY = its record
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,kinds
        add hl,de
        push hl
        pop iy
        ld (krec),hl

; ---- the name ----
        ld l,(iy+6)             ; the default name to edit
        ld h,(iy+7)
        ld de,name
        call API_STRCPY
        call ask_name
        ret c                   ; ESC
        ld hl,name              ; no spaces at its ends, no '/', ':'
        call rtrim
        ld hl,name
        ld a,(hl)
        cp ' '+1
        jp c,ni_badname
nn_char:
        ld a,(hl)
        or a
        jr z,nn_ext
        inc hl
        cp '/'
        jp z,ni_badname
        cp ':'
        jp z,ni_badname
        jr nn_char
nn_ext:                         ; no extension: the kind's one
        ld hl,name
        ld b,0
nn_dot:
        ld a,(hl)
        or a
        jr z,nn_dotend
        cp '.'
        jr nz,nn_dot1
        ld b,1
nn_dot1:
        inc hl
        jr nn_dot
nn_dotend:
        ld a,b
        or a
        jr nz,nn_path
        ex de,hl                ; DE = the name's end
        ld iy,(krec)
        ld l,(iy+6)
        ld h,(iy+7)
nn_findext:
        ld a,(hl)
        inc hl
        cp '.'
        jr nz,nn_findext
        dec hl
        call API_STRCPY
        ld hl,name              ; (at most NAMEMAX still)
        call API_STRLEN
        ld a,b
        cp NAMEMAX+1
        jp nc,ni_badname
nn_path:
        ld hl,(curpp)           ; path = the directory / the name
        ld de,path
        call API_STRCPY
        dec de
        ld a,(de)
        inc de
        cp '/'
        jr z,nn_join
        ld a,'/'
        ld (de),a
        inc de
nn_join:
        ld hl,name
        call API_STRCPY

; ---- there already: overwrite? ----
        ld a,UC_STAT
        out (UC_CMD),a
        ld hl,path
        call API_UC_SENDSTR
        call API_UC_STATUS
        rlca
        jr c,ni_create          ; not there
        ld hl,name
        ld de,qbuf
        call API_STRCPY
        ld hl,s_exists
        call API_STRCPY
        ld hl,qbuf
        call API_YESNO
        ret c

; ---- the file ----
ni_create:
        ld hl,path
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        jp c,ni_cannot
        xor a
        ld (failed),a
        ld (stopped),a
        ld (pct),a
        ld (done),a
        ld ix,pwin
        call API_WIN_OPEN
        ld iy,(krec)
        ld a,(iy+0)
        cp K_MZQ
        jr z,ni_mzq
        cp K_MZR
        jr z,ni_mzr
        call mk_dsk
        jr ni_written
ni_mzq:
        call mk_mzq
        jr ni_written
ni_mzr:
        call mk_mzr
ni_written:
        call API_FCLOSE
        jr nc,ni_closed
        ld a,1
        ld (failed),a
ni_closed:
        call API_WIN_CLOSE
        ld a,(failed)
        ld b,a
        ld a,(stopped)
        or b
        jr z,ni_back
        ld a,UC_UNLINK          ; the part written away
        out (UC_CMD),a
        ld hl,path
        call API_UC_SENDSTR
        call API_UC_STATUS
        ld a,(stopped)
        or a
        jr z,ni_cannot
ni_esc_up:                      ; ESC still held: let it go first (else it closes the message at once)
        call API_BREAK
        jr z,ni_esc_off
        call API_FRAME
        jr ni_esc_up
ni_esc_off:
        ld hl,s_stopped
        jr ni_msg
ni_cannot:
        ld hl,s_cannot
        ld de,qbuf
        call API_STRCPY
        ld hl,name
        call API_STRCPY
        ld hl,s_dot
        call API_STRCPY
        ld hl,qbuf
ni_msg:
        jp API_MSG
ni_badname:
        ld hl,s_badname
        jp API_MSG

; ni_back: the browser on the new file (its index in the directory read again), the file to the module mounts
ni_back:
        call ni_mount
        ld hl,(curpp)
        call API_DIR_LOAD
        ret c
        ld (idx),de
        ld b,h
        ld c,l
        ld hl,0
nb_find:
        ld a,b
        or c
        ret z
        push hl
        push bc
        add hl,hl
        ld de,(idx)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,6
        add hl,de
        ld de,name
        call str_ieq
        pop bc
        pop hl
        jr z,nb_found
        inc hl
        dec bc
        jr nb_find
nb_found:
        ex de,hl
        ld hl,(brcurp)
        ld (hl),e
        inc hl
        ld (hl),d
        ret

; ni_mount: the new image to the module mounts (CI_NEXT: its file entry with pathbuf = the image, the argument
; VA_TYPE + its type); nothing without that module
ni_mount:
        ld c,'U'
        call vw_find_key
        ret c
        push af
        call API_INFO
        ld de,CI_PATHBUF
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,path
        call API_STRCPY
        ld iy,(krec)
        ld a,(iy+0)
        ld c,VA_TYPE+FT_QD
        cp K_MZQ
        jr z,nm_hand
        ld c,VA_TYPE+FT_RAM
        cp K_MZR
        jr z,nm_hand
        ld c,VA_TYPE+FT_DSK
nm_hand:
        pop af
        jp vw_hand

; ---- the writers. Out: failed or stopped set ----
; mk_mzq: the header, zeros up to QD_SIZE (121 parts of 512 bytes at most)
mk_mzq:
        ld a,121
        ld (total),a
        ld a,0
        call fill
        ld hl,qd_head           ; the header in the first 512 bytes
        ld de,FILL_BUF
        ld bc,8
        ldir
        ld hl,QD_SIZE
mq_part:
        ld a,h
        or l
        jr z,mq_end
        ld bc,512
        push hl
        or a
        sbc hl,bc
        pop hl
        jr nc,mq_full
        ld b,h                  ; the last bytes
        ld c,l
mq_full:
        push hl
        push bc
        ld hl,FILL_BUF
        call put
        pop bc
        pop hl
        ret c
        or a
        sbc hl,bc
        push hl
        ld hl,FILL_BUF          ; zeros after the header
        ld (hl),0
        ld de,FILL_BUF+1
        ld bc,7
        ldir
        call step
        pop hl
        ret c
        jr mq_part
mq_end:
        ret

; mk_mzr: zeros, units of 8 KB (the record's +1: the units)
mk_mzr:
        ld a,(iy+1)
        ld (total),a
        ld a,0
        call fill
        ld a,(iy+1)
        ld b,a
mr_unit:
        push bc
        ld b,16
mr_part:
        push bc
        ld hl,FILL_BUF
        ld bc,512
        call put
        pop bc
        jr c,mr_out
        djnz mr_part
        call step
mr_out:
        pop bc
        ret c
        djnz mr_unit
        ret

; mk_dsk: Disk-Info, then the tracks (cylinder 0 side 0, cylinder 0 side 1, ...)
mk_dsk:
        ld a,(iy+1)             ; cylinders
        ld (cyls),a
        add a,a
        ld (total),a
        ld hl,DI_BUF
        ld (hl),0
        ld de,DI_BUF+1
        ld bc,255
        ldir
        ld hl,s_dskhead
        ld de,DI_BUF
        ld bc,s_dskhead_end-s_dskhead
        ldir
        ld a,(cyls)
        ld (DI_BUF+30h),a
        ld a,2
        ld (DI_BUF+31h),a
        xor a                   ; the size of every track (256 units)
        ld (cyl),a
        ld hl,DI_BUF+34h
md_size:
        ld b,0
md_side:
        ld a,b
        ld (side),a
        push hl
        push bc
        call geometry
        pop bc
        pop hl
        ld a,(tsize)
        ld (hl),a
        inc hl
        inc b
        ld a,b
        cp 2
        jr c,md_side
        ld a,(cyl)
        inc a
        ld (cyl),a
        ld c,a
        ld a,(cyls)
        cp c
        jr nz,md_size
        ld hl,DI_BUF
        ld bc,256
        call put
        ret c
        xor a
        ld (cyl),a
md_cyl:
        xor a
        ld (side),a
        call mk_track
        ret c
        ld a,1
        ld (side),a
        call mk_track
        ret c
        ld a,(cyl)
        inc a
        ld (cyl),a
        ld b,a
        ld a,(cyls)
        cp b
        jr nz,md_cyl
        ret

; geometry: the track cyl, side of the kind IY: nsec, ssize code (1 256 B, 2 512 B), map, filler, head, tsize
geometry:
        ld a,(iy+0)
        cp K_FSMZ
        jr z,ge_sharp
        ld a,(cyl)              ; CP/M: cylinder 0 side 1 is the boot track
        or a
        jr nz,ge_cpm
        ld a,(side)
        or a
        jr z,ge_cpm
        ld a,1                  ; (its side as it is)
        ld (head),a
        jr ge_256
ge_sharp:
        ld a,(side)             ; Sharp: the side inverted in the IDs
        xor 1
        ld (head),a
ge_256:
        ld a,16
        ld (nsec),a
        ld a,1
        ld (ssize),a
        ld hl,map16
        ld (map),hl
        ld a,0FFh
        ld (filler),a
        ld a,17                 ; (256 + 16 x 256) / 256
        ld (tsize),a
        ret
ge_cpm:
        ld a,(side)
        ld (head),a
        ld a,(iy+2)
        ld (nsec),a
        ld a,2
        ld (ssize),a
        ld a,0E5h
        ld (filler),a
        ld hl,map9
        ld a,(nsec)
        cp 9
        ld b,19                 ; (256 + 9 x 512) / 256
        jr z,ge_map
        ld hl,map18
        ld b,37
ge_map:
        ld (map),hl
        ld a,b
        ld (tsize),a
        ret

; mk_track: the Track-Info and the sectors of the track cyl, side. Out: CF = 1 failed or stopped
mk_track:
        call geometry
        ld hl,TI_BUF
        ld (hl),0
        ld de,TI_BUF+1
        ld bc,255
        ldir
        ld hl,s_track
        ld de,TI_BUF
        ld bc,12
        ldir
        ld a,(cyl)
        ld (TI_BUF+10h),a
        ld a,(side)
        ld (TI_BUF+11h),a
        ld a,(ssize)
        ld (TI_BUF+14h),a
        ld a,(nsec)
        ld (TI_BUF+15h),a
        ld a,4Eh                ; GAP3
        ld (TI_BUF+16h),a
        ld a,(filler)
        ld (TI_BUF+17h),a
        ld ix,TI_BUF+18h        ; the sector IDs: C H R N, ST1 ST2, the length 128 << N
        ld hl,(map)
        ld a,(nsec)
        ld b,a
mt_id:
        ld a,(cyl)
        ld (ix+0),a
        ld a,(head)
        ld (ix+1),a
        ld a,(hl)
        ld (ix+2),a
        inc hl
        ld a,(ssize)
        ld (ix+3),a
        ld (ix+7),a             ; (1: 0100h, 2: 0200h)
        ld de,8
        add ix,de
        djnz mt_id
        ld hl,TI_BUF
        ld bc,256
        call put
        ret c
        ld a,(filler)
        call fill
        ld hl,(map)             ; the sectors in the order of the IDs
        ld (mp),hl
        ld a,(nsec)
        ld b,a
mt_sec:
        push bc
        ld hl,(mp)
        ld a,(hl)
        inc hl
        ld (mp),hl
        call special            ; HL = the data of the sector R = A
        ld b,0                  ; its size
        ld c,b
        ld a,(ssize)
        ld b,a
        call put
        pop bc
        ret c
        djnz mt_sec
        jp step

        include "viewer.inc"

; special: HL = the data of the sector A of this track: the FSMZ DINFO (block 15) and the first directory block (16),
; else the filler
special:
        ld b,a
        ld hl,FILL_BUF
        ld a,(iy+0)
        cp K_FSMZ
        ret nz
        ld a,(cyl)
        or a
        ret nz
        ld a,(side)             ; block = (DSK track xor 1) x 16 + R - 1
        or a
        jr z,sp_dir
        ld a,b                  ; logical track 0: block 15 = R 16
        cp 16
        ret nz
        ld hl,SPEC_BUF          ; DINFO (inverted): volume 0, the file area 30h, used 30h, the blocks
        ld a,0FFh
        call spec_fill
        ld a,0CFh
        ld (SPEC_BUF+1),a
        ld (SPEC_BUF+2),a
        ld a,(cyls)             ; 40 cylinders: 1279 (04FFh), 80: 2047 (07FFh, the bitmap's end)
        cp 41
        ld a,0FBh
        jr c,sp_blocks
        ld a,0F8h
sp_blocks:
        ld (SPEC_BUF+5),a
        xor a
        ld (SPEC_BUF+4),a
        ld hl,SPEC_BUF
        ret
sp_dir:
        ld a,b                  ; logical track 1: block 16 = R 1
        cp 1
        ret nz
        ld a,0FFh
        call spec_fill
        ld a,7Fh                ; 80h 01h inverted
        ld (SPEC_BUF),a
        ld a,0FEh
        ld (SPEC_BUF+1),a
        ld hl,SPEC_BUF
        ret
spec_fill:
        ld hl,SPEC_BUF
        ld (hl),a
        ld de,SPEC_BUF+1
        ld bc,255
        ldir
        ret

; fill: FILL_BUF = 512 bytes of A
fill:
        ld hl,FILL_BUF
        ld (hl),a
        ld de,FILL_BUF+1
        ld bc,511
        ldir
        ret

; put: BC bytes of HL into the file. CF = 1 an error (failed) or ESC (stopped)
put:
        call API_FWRITE
        jr c,pu_err
        call API_BREAK
        jr nz,pu_stop
        or a                    ; (CF = 0)
        ret
pu_stop:
        ld a,1
        ld (stopped),a
        scf
        ret
pu_err:
        ld a,1
        ld (failed),a
        scf
        ret

; step: one part more done, the bar when its percent changes. CF = 0
step:
        ld hl,done
        inc (hl)
        ld l,(hl)
        ld h,0
        ld e,l
        ld d,h
        add hl,hl               ; x 100
        add hl,hl
        add hl,de               ; x 5
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; x 20 x 5
        ld a,(total)
        ld c,a
        call API_DIV8
        ld a,l
        ld hl,pct
        cp (hl)
        jr z,st_same
        ld (hl),a
        call pw_bar
st_same:
        or a
        ret

; ---- the windows ----
nc_invert:                      ; the row A of the list inverted
        ld ix,lwin
        add a,(ix+W_ROW)
        inc a
        ld d,a
        ld a,(ix+W_COL)
        add a,2
        ld e,a
        ld b,LW
        jp API_INVERT
lwin:
        defb 0+(25-NKINDS-4)/2, 0+(80-LIST_W)/2, NKINDS+4, LIST_W
        defw s_title, nc_draw
nc_draw:                        ; IX = the window
        ld b,0
ncd_item:
        push bc
        ld d,b
        ld e,0
        call API_WIN_GOTO
        ld a,(sel)
        cp b
        ld a,A_NORM
        jr nz,ncd_attr
        ld a,A_BAR
ncd_attr:
        call API_ATTR
        ld a,b                  ; its label
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,kinds+4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld b,LW
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        ld a,b
        cp NKINDS
        jr c,ncd_item
        ld d,NKINDS+1
        ld e,0
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,s_lkeys
        call API_PUTS
        ld a,A_NORM
        jp API_ATTR

; ask_name: the name (name) edited in a window. CF = 1 ESC
ask_name:
        ld ix,awin
        call API_WIN_OPEN
        ld a,(ix+W_ROW)         ; the input line under the label
        add a,3
        ld d,a
        ld a,(ix+W_COL)
        add a,3
        ld e,a
        ld hl,name
        ld b,NAMEMAX
        ld c,PR_W-6
        call API_INPUT
        push af
        call API_WIN_CLOSE
        pop af
        ret
awin:
        defb 9, 0+(80-PR_W)/2, 6, PR_W
        defw s_title, an_draw
an_draw:
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_ask
        call API_PUTS
        ld hl,(curpp)
        ld b,PR_W-30
        jp API_PUTSN

pwin:
        defb 8, 0+(80-PR_W)/2, 8, PR_W
        defw s_title, pw_draw
pw_draw:                        ; IX = the window
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_making
        call API_PUTS
        ld hl,name
        ld b,PR_W-16
        call API_PUTSN
        ld de,5*256+1
        call API_WIN_GOTO
        ld hl,s_esc
        call API_PUTS
pw_bar:
        push ix
        ld ix,pwin
        ld de,3*256+0
        call API_WIN_GOTO
        ld a,(pct)
        ld b,PR_W-4
        call API_PBAR
        pop ix
        ret

; ---- helpers ----
; pfx_cmp: Z when the B characters at HL are those at DE (letters in either case)
pfx_cmp:
        ld a,(hl)
        or 20h
        ex de,hl
        cp (hl)
        ex de,hl
        ret nz
        inc hl
        inc de
        djnz pfx_cmp
        ret

; str_ieq: Z when the strings HL and DE are equal in any case (letters a-z)
str_ieq:
        ld a,(de)
        call upper
        ld c,a
        ld a,(hl)
        call upper
        cp c
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr str_ieq
upper:
        cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; rtrim: the spaces at the end of the string HL away
rtrim:
        ld d,h
        ld e,l
rt_end:
        ld a,(hl)
        or a
        jr z,rt_back
        inc hl
        jr rt_end
rt_back:
        or a
        push hl
        sbc hl,de
        pop hl
        ret z
        dec hl
        ld a,(hl)
        cp ' '+1
        ret nc
        ld (hl),0
        jr rt_back

; the kinds: kind, cylinders (DSK) or units of 8 KB (MZR), sectors (CP/M), 0, the label, the default name
kinds:
        defb K_MZQ, 0, 0, 0
        defw l_mzq, n_mzq
        defb K_FSMZ, 40, 16, 0
        defw l_basic320, n_basic
        defb K_FSMZ, 80, 16, 0
        defw l_basic640, n_basic
        defb K_CPM, 40, 9, 0
        defw l_cpm360, n_cpm
        defb K_CPM, 80, 9, 0
        defw l_cpm720, n_cpm
        defb K_CPM, 80, 18, 0
        defw l_cpm1440, n_cpm
        defb K_MZR, 8, 0, 0
        defw l_ram64, n_ram
        defb K_MZR, 32, 0, 0
        defw l_ram256, n_ram
        defb K_MZR, 128, 0, 0
        defw l_ram1m, n_ram
map16:
        defb 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
map9:                           ; Lamac's CP/M interleave (mzdisk DSK_SEC_ORDER_INTERLACED_LEC)
        defb 1, 6, 2, 7, 3, 8, 4, 9, 5
map18:                          ; HD (DSK_SEC_ORDER_INTERLACED_LEC_HD)
        defb 1, 7, 13, 2, 8, 14, 3, 9, 15, 4, 10, 16, 5, 11, 17, 6, 12, 18
qd_head:
        defb 00h, 16h, 16h, 0A5h, 0, 'CRC'
s_dskhead:
        defb 'EXTENDED CPC DSK File', 0Dh, 0Ah, 'Disk-Info', 0Dh, 0Ah
        defb 'UC-UniMgr 3.0 '
s_dskhead_end:
s_track:
        defb 'Track-Info', 0Dh, 0Ah
l_mzq:
        defb 'Quick disk, empty (MZQ)', 0
l_basic320:
        defb 'Floppy, Disk BASIC 320 KB (DSK)', 0
l_basic640:
        defb 'Floppy, Disk BASIC 640 KB (DSK)', 0
l_cpm360:
        defb 'Floppy, CP/M 360 KB (DSK)', 0
l_cpm720:
        defb 'Floppy, CP/M 720 KB (DSK)', 0
l_cpm1440:
        defb 'Floppy, CP/M 1.44 MB HD (DSK)', 0
l_ram64:
        defb 'RAM disk 64 KB (MZR)', 0
l_ram256:
        defb 'RAM disk 256 KB (MZR)', 0
l_ram1m:
        defb 'RAM disk 1 MB (MZR)', 0
n_mzq:
        defb 'new.mzq', 0
n_basic:
        defb 'basic.dsk', 0
n_cpm:
        defb 'cpm.dsk', 0
n_ram:
        defb 'ramdisk.mzr', 0
s_title:
        defb 'New disk image', 0
s_lkeys:
        defb 'CR choose, ESC back', 0
s_ask:
        defb 'Name of the new image in ', 0
s_making:
        defb 'Creating ', 0
s_esc:
        defb 'ESC stops it', 0
s_exists:
        defb ' exists. Overwrite it?', 0
s_net:
        defb 'A new image goes on the SD card:', 0Dh
        defb 'open one of its directories first.', 0
s_badname:
        defb 'The name: 1-31 characters, no / or :.', 0
s_cannot:
        defb 'Cannot write ', 0
s_dot:
        defb '.', 0
s_stopped:
        defb 'Stopped: the image was deleted.', 0
s_cloud:
        defb 'cloud:'
s_ftp:
        defb 'ftp:'
sel:        defb 0
cyls:       defb 0
cyl:        defb 0
side:       defb 0
head:       defb 0
nsec:       defb 0
ssize:      defb 0
filler:     defb 0
tsize:      defb 0
total:      defb 0
done:       defb 0
pct:        defb 0
failed:     defb 0
stopped:    defb 0
map:        defw 0
mp:         defw 0
krec:       defw 0
curpp:      defw 0
brcurp:     defw 0
idx:        defw 0
name:       defs NAMEMAX+8
path:       defs 256
qbuf:       defs 64
mod_end:
