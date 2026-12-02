; Module FIND: files by name in the browser's directory and all below it (CTRL+F in the browser, F5 Tools, File; the
; author 2026-11-25: "zkus to vyhledávání", docs/napady.md 3). The name: a part of it, or with * and ? the whole of
; it; any case of a-z. The directories are read one after another (API_DIR_LOAD; a parent again after each of its
; subdirectories, as fileman's copy_tree); ESC stops it. The files and directories found are a list (the pager of
; imgview.inc, their full paths); CR on one puts the browser on it, ESC goes back where the browser was. Only the SD
; card (cloud: and ftp: are not searched).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

IV_LINES    equ 6000h           ; imgview.inc: the lines (the paths found) up to IV_LINES_END,
IV_LINES_END equ 7700h
IV_IDX      equ 7700h           ; their starts (IV_MAX words), IV_SCRATCH 256 bytes
IV_MAX      equ 320
IV_SCRATCH  equ 7F00h

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA, MENU_FILE, 06h, 0      ; CTRL+F (MF_DIRAREA: the directories read in 8000h-BFFFh)
        defw mod_end-MOD_BASE
        defw fd_run, 0
        defw 0
        defb 'Find files'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

PATMAX      equ 31
PATHMAX     equ 250
DEPTH       equ 32              ; directory levels
DF_DIR      equ 0               ; the core's entry flags (src/core/dir.asm)
DF_UP       equ 1
DF_VOL      equ 2
FW_W        equ 64

fd_run:
        call API_INFO
        push hl
        pop ix
        ld l,(ix+CI_CURPATH)
        ld h,(ix+CI_CURPATH+1)
        ld (curpp),hl
        ld de,home              ; kept: ESC brings it back (API_DIR_LOAD changes it)
        call API_STRCPY
        ld l,(ix+CI_BRCUR)
        ld h,(ix+CI_BRCUR+1)
        ld (brcurp),hl
        ld hl,home              ; only the SD card
        ld de,s_cloud
        ld b,6
        call pfx_cmp
        jr z,fd_net
        ld hl,home
        ld de,s_ftp
        ld b,4
        call pfx_cmp
        jr nz,fd_ask
fd_net:
        ld hl,s_net
        jp API_MSG
fd_ask:
        call ask_pat
        ret c
        call iv_lines_init
        xor a
        ld (stopped),a
        ld (full),a
        ld (depth),a
        ld hl,0
        ld (nfound),hl
        ld hl,home              ; spath = the directory
        ld de,spath
        call API_STRCPY
        ld ix,swin
        call API_WIN_OPEN
        call walk
        call API_WIN_CLOSE
        ld hl,(nfound)
        ld a,h
        or l
        jr nz,fd_list
        call home_back
        ld a,(stopped)
        or a
        ret nz
        ld hl,s_none
        jp API_MSG
fd_list:
        ld a,(full)             ; more than the list holds
        or a
        jr z,fd_title
        ld hl,s_more
        call ln_text
fd_title:
        ld de,title             ; "Found NAME: N in DIR"
        ld hl,s_found
        call API_STRCPY
        ld hl,pat
        call API_STRCPY
        ld hl,s_colon
        call API_STRCPY
        ld hl,(nfound)
        call API_DEC16
        ld hl,s_in
        call API_STRCPY
        ld hl,home
        ld b,40
        call API_STRLEN
        ld a,b
        sub 40
        jr c,fd_tpath
        ld c,a
        ld b,0
        add hl,bc
fd_tpath:
        call API_STRCPY
        ld a,(stopped)
        or a
        jr z,fd_pager
        ld hl,s_stopped
        call API_STRCPY
fd_pager:
        ld hl,fd_cr             ; the bar on the paths, CR goes to one
        ld (pg_cr),hl
        ld hl,0
        ld (pg_sfirst),hl
        ld hl,(nfound)
        dec hl
        ld (pg_slast),hl
        ld hl,s_keys
        ld (pg_keys),hl
        ld hl,title
        call pg_show
        jp home_back            ; ESC: where the browser was

; fd_cr: CR on the path of the line HL: the browser in its directory, on it
fd_cr:
        add hl,hl
        ld de,IV_IDX
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,tpath
        call API_STRCPY
        ld hl,tpath             ; its name and its directory
        call last_name
        push hl
        ld de,tname
        call API_STRCPY
        pop hl
        ld de,tpath+1
        or a
        sbc hl,de               ; the index of its '/'
        jr c,fc_back
        ld a,h
        or l
        ld de,tpath
        add hl,de
        jr z,fc_root            ; "/NAME": "/"
        jr fc_cut
fc_root:
        inc hl
fc_cut:
        ld (hl),0
        ld hl,tpath
        call API_DIR_LOAD
        jr c,fc_back
        ld (idx),de             ; the name among the entries (HL of them)
        ld b,h
        ld c,l
        ld hl,0
fc_find:
        ld a,b
        or c
        jr z,fc_back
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
        ld de,tname
        call str_ieq
        pop bc
        pop hl
        jr z,fc_found
        inc hl
        dec bc
        jr fc_find
fc_found:
        ex de,hl
        ld hl,(brcurp)
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl                  ; out of the pager (its keys) and of fd_run (its home_back after the pager)
        pop hl
        ld hl,0
        jp API_BASE
fc_back:                        ; (gone meanwhile: the browser where it was)
        call home_back
        pop hl
        pop hl
        ld hl,0
        jp API_BASE

home_back:
        ld hl,home
        ld de,(curpp)
        jp API_STRCPY

; vw_text (imgview.inc, TAB in the pager): no file here, TAB leaves the list as ESC
vw_text:
        jp home_back

; ---- walk: the directories from spath down; the names that match into the lines ----
walk:
        ld hl,0                 ; (".." is entry 0 below the root: DF_UP skips it)
        ld (wi),hl
wk_load:
        call sw_dir             ; the window: this directory
        ld hl,spath
        call API_DIR_LOAD
        jr nc,wk_loaded
        ld hl,0                 ; not readable: as empty
        ld (wn),hl
        jr wk_next
wk_loaded:
        ld (wn),hl
        ld (idx),de
wk_next:
        call API_BREAK          ; ESC stops it
        jr z,wk_go
        ld a,1
        ld (stopped),a
        ret
wk_go:
        ld hl,(wi)              ; all done here: up
        ld de,(wn)
        or a
        sbc hl,de
        jp nc,wk_up
        ld hl,(wi)
        add hl,hl
        ld de,(idx)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (went),de
        ld a,(de)
        and 06h                 ; DF_UP, DF_VOL: "..", cloud:, ftp:
        jr nz,wk_skip
        ld hl,6                 ; the name matches?
        add hl,de
        ld de,patx
        call wmatch
        call z,wk_hit
        ld a,(full)
        or a
        ret nz
        ld de,(went)
        ld a,(de)
        bit DF_DIR,a
        jr z,wk_skip
        ld a,(depth)            ; a directory: into it
        cp DEPTH
        jr nc,wk_skip
        ld hl,spath             ; (the path too long: not)
        call API_STRLEN
        ld a,(de)
        ld hl,(went)
        ld de,5
        add hl,de
        ld a,(hl)               ; its name's length
        add a,b
        jr c,wk_skip
        cp PATHMAX-2
        jr nc,wk_skip
        ld a,(depth)            ; push: the next index, the length of spath
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,stack
        add hl,de
        ld de,(wi)
        inc de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        ld a,(depth)
        inc a
        ld (depth),a
        ld hl,(went)            ; spath / the name
        ld de,6
        add hl,de
        ex de,hl
        ld hl,spath
        call add_name
        ld hl,0
        ld (wi),hl
        jp wk_load
wk_skip:
        ld hl,(wi)
        inc hl
        ld (wi),hl
        jp wk_next
wk_up:
        ld a,(depth)
        or a
        ret z                   ; the start directory done
        dec a
        ld (depth),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,stack
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (wi),de
        ld e,(hl)               ; spath back to its length
        ld d,0
        ld hl,spath
        add hl,de
        ld (hl),0
        jp wk_load              ; (read again: the subdirectory used the directory area)

; wk_hit: the entry went matches: its full path as a line
wk_hit:
        call ln_new
        jr c,wh_full
        ld hl,spath
        call API_STRCPY
        ld hl,(went)            ; the line = spath / the name
        ld bc,6
        add hl,bc
        ex de,hl
        ld hl,(iv_ls)
        call add_name_de        ; HL = its 00h
        ex de,hl
        call ln_end
        ld hl,(nfound)
        inc hl
        ld (nfound),hl
        jp sw_count
wh_full:
        ld a,1
        ld (full),a
        ret

; add_name: the path HL += "/" + the name DE (no second '/' after "/")
add_name:
        call add_name_de
        ret
; add_name_de: as add_name. Out: HL = the path's new end (its 00h)
add_name_de:
        ld a,(hl)
        or a
        jr z,an_end
        inc hl
        jr add_name_de
an_end:
        dec hl
        ld a,(hl)
        inc hl
        cp '/'
        jr z,an_copy
        ld (hl),'/'
        inc hl
an_copy:
        ld a,(de)
        ld (hl),a
        or a
        ret z
        inc hl
        inc de
        jr an_copy

; ---- the name ----
; ask_pat: the name to find (pat; patx: upper case, a part of the name made *part*). CF = 1 ESC or empty
ask_pat:
        ld ix,fwin
        call API_WIN_OPEN
        ld a,(ix+W_ROW)
        add a,4
        ld d,a
        ld a,(ix+W_COL)
        add a,3
        ld e,a
        ld hl,pat
        ld b,PATMAX
        ld c,FW_W-6
        call API_INPUT
        push af
        call API_WIN_CLOSE
        pop af
        ret c
        ld a,(pat)
        or a
        scf
        ret z
        ld hl,pat               ; with * or ?: as it is, else *pat*
        ld b,0
ap_wild:
        ld a,(hl)
        or a
        jr z,ap_build
        inc hl
        cp '*'
        jr z,ap_w
        cp '?'
        jr nz,ap_wild
ap_w:
        ld b,1
        jr ap_wild
ap_build:
        ld de,patx
        ld a,b
        or a
        jr nz,ap_copy
        ld a,'*'
        ld (de),a
        inc de
ap_copy:
        ld hl,pat
ap_char:
        ld a,(hl)
        or a
        jr z,ap_end
        call upper
        ld (de),a
        inc hl
        inc de
        jr ap_char
ap_end:
        ld a,b
        or a
        jr nz,ap_done
        ld a,'*'
        ld (de),a
        inc de
ap_done:
        xor a
        ld (de),a
        ret                     ; (CF = 0)

; wmatch: Z when the name HL matches the pattern DE (upper case; * any characters, ? one)
wmatch:
        ld a,(de)
        cp '*'
        jr z,wm_star
        or a
        jr z,wm_end
        ld c,a
        ld a,(hl)
        or a
        jr z,wm_no
        ld a,c
        cp '?'
        jr z,wm_one
        ld a,(hl)
        call upper
        cp c
        jr nz,wm_no
wm_one:
        inc hl
        inc de
        jr wmatch
wm_star:
        inc de
ws_loop:
        push hl
        push de
        call wmatch
        pop de
        pop hl
        ret z
        ld a,(hl)
        or a
        jr z,wm_no
        inc hl
        jr ws_loop
wm_end:
        ld a,(hl)
        or a
        ret
wm_no:
        ld a,1
        or a
        ret

; ---- helpers ----
; last_name: HL = the last name of the path HL. Keeps BC
last_name:
        push bc
        ld d,h
        ld e,l
ln_find:
        ld a,(hl)
        or a
        jr z,ln_back
        inc hl
        jr ln_find
ln_back:
        or a                    ; back to the last '/' (or the start)
        push hl
        sbc hl,de
        pop hl
        jr z,ln_end_
        dec hl
        ld a,(hl)
        cp '/'
        jr nz,ln_back
        inc hl
ln_end_:
        pop bc
        ret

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

; ---- the windows ----
fwin:
        defb 8, 0+(80-FW_W)/2, 7, FW_W
        defw s_title, fw_draw
fw_draw:
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_ask
        call API_PUTS
        ld de,2*256+1
        call API_WIN_GOTO
        ld hl,s_in2
        call API_PUTS
        ld hl,home
        ld b,FW_W-20
        jp API_PUTSN

swin:
        defb 9, 0+(80-FW_W)/2, 6, FW_W
        defw s_title, sw_draw
sw_draw:
        call sw_dir
        jp sw_count
sw_dir:                         ; the directory read
        push ix
        ld ix,swin
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,spath
        call API_STRLEN
        ld a,b
        sub FW_W-6
        jr c,sd_put
        ld c,a
        ld b,0
        add hl,bc
sd_put:
        ld b,FW_W-6
        call API_PUTSN
        pop ix
        ret
sw_count:                       ; "N found, ESC stops"
        push ix
        ld ix,swin
        ld de,2*256+1
        call API_WIN_GOTO
        ld de,cbuf
        ld hl,(nfound)
        call API_DEC16
        ld hl,s_count
        call API_STRCPY
        ld hl,cbuf
        ld b,FW_W-6
        call API_PUTSN
        pop ix
        ret

        include "imgview.inc"

s_title:
        defb 'Find files', 0
s_ask:
        defb 'A part of the name, or a name with * and ? (any case):', 0
s_in2:
        defb 'In this directory and below: ', 0
s_count:
        defb ' found, ESC stops', 0
s_found:
        defb 'Found ', 0
s_colon:
        defb ': ', 0
s_in:
        defb ' in ', 0
s_stopped:
        defb ' (stopped)', 0
s_more:
        defb '(more: the list is full, find a longer name)', 0
s_keys:
        defb ' CR go to it  UP/DOWN  SHIFT+UP/DOWN page  ESC back', 0
s_none:
        defb 'Nothing found.', 0
s_net:
        defb 'Searches the SD card: open one of its', 0Dh
        defb 'directories first.', 0
s_cloud:
        defb 'cloud:'
s_ftp:
        defb 'ftp:'
stopped:    defb 0
full:       defb 0
depth:      defb 0
nfound:     defw 0
wi:         defw 0              ; the entry of this directory
wn:         defw 0              ; its entries
went:       defw 0
idx:        defw 0
curpp:      defw 0
brcurp:     defw 0
pat:        defs PATMAX+1
patx:       defs PATMAX+3
cbuf:       defs 32
title:      defs 80
stack:      defs DEPTH*4        ; a level: the next index (2), the length of spath (1)
spath:      defs 256
home:       defs 256
tpath:      defs 256
tname:      defs 64
mod_end:
