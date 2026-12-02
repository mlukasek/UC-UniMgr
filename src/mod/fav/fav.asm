; Module FAV: the favourites and the recently run programs, F7 = SHIFT+F2 (the author 2026-11-25: "na spouštění MZF
; by se to favorites a recent hodit mohlo. Co to dát na SHIFT+F2?"). A window with two lists, TAB between them:
;   - Favourites (/unicard/umgr/fav.cfg): files and directories in the user's order, at most 16;
;   - Recent (/unicard/umgr/recent.cfg): the last 10 programs run, the newest first. The core writes the path of each
;     program it runs into /unicard/umgr/last.cfg (run.asm, run_last); the start entry (MF_START) puts it on top.
; CR opens the entry: a directory in the browser, a file as CR in the browser does (runs, mounts, opens): the module
; reads its directory (API_DIR_LOAD), the core then does CR on it (CI_BRCUR, CI_MODCR). INST adds the browser's entry
; (in Recent: the chosen program) to the favourites; DEL (the backspace: only a line of the list, the author: "mazání
; přes DEL"), F8 or SHIFT+INST removes one after a question; SHIFT+UP, SHIFT+DOWN move a favourite; ESC back.
; The files have a full path a line, a directory ends with '/'. The lists are written at once.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA+MF_START, MENU_NONE, 0, 0
        defw mod_end-MOD_BASE
        defw fv_run, 0
        defw 0
        defb 'Favourites'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 7, 'Fav', 0        ; F7 (SHIFT+F2)
        defs MOD_BASE+MH_START-$
        defw fv_start
        defs MOD_BASE+MH_LEN-$

PLEN        equ 128             ; a path with its 00h
FMAX        equ 16              ; favourites
RMAX        equ 10              ; recent programs
IOMAX       equ FMAX*(PLEN+2)   ; a list as a file (with CR LF)
LIST_W      equ 72              ; the window
LW          equ LIST_W-4        ; its line
C_DIR       equ 26              ; the column of the directory
DIRW        equ LW-C_DIR

; ---- fv_start (MF_START): the program run last (last.cfg) on top of the recent ones. At the core's start: only
;      the module's own memory, no drawing ----
fv_start:
        ld a,1
        ld (quiet),a
        ld hl,s_last
        ld de,iobuf
        call read_file
        ret c                   ; no program run since
        ld hl,iobuf             ; its first line -> lastp
        add hl,bc
        ld (hl),0
        ld hl,iobuf
        ld de,lastp
        ld b,PLEN-1
fs_copy:
        ld a,(hl)
        or a
        jr z,fs_end
        cp 0Dh
        jr z,fs_end
        cp 0Ah
        jr z,fs_end
        ld (de),a
        inc hl
        inc de
        djnz fs_copy
fs_end:
        xor a
        ld (de),a
        ld a,(lastp)
        or a
        jr z,fs_unlink
        call load_rec
        call rec_push
        call save_rec
fs_unlink:
        ld a,UC_UNLINK          ; last.cfg away: taken
        out (UC_CMD),a
        ld hl,s_last
        call API_UC_SENDSTR
        jp API_UC_STATUS

; rec_push: lastp on top of the recent programs (the same path from below away, at most RMAX)
rec_push:
        ld c,0
rp_find:
        ld a,(nrec)
        cp c
        jr z,rp_insert
        ld a,c
        ld de,recs
        call slot
        ld de,lastp
        push bc
        call str_ieq
        pop bc
        jr z,rp_del
        inc c
        jr rp_find
rp_del:
        ld a,c
        ld de,recs
        ld hl,nrec
        call list_del
rp_insert:
        ld a,(nrec)             ; full: the oldest goes
        cp RMAX
        jr c,rp_room
        ld a,RMAX-1
        ld (nrec),a
rp_room:
        ld a,(nrec)             ; all one place down (from the end)
        or a
        jr z,rp_put
        ld de,0
        call slot               ; HL = their bytes
        ld b,h
        ld c,l
        ld de,recs-1
        add hl,de               ; HL = their last byte
        ld d,h
        ld e,l
        push bc
        ld bc,PLEN
        ex de,hl
        add hl,bc
        ex de,hl
        pop bc
        lddr
rp_put:
        ld hl,lastp
        ld de,recs
        call API_STRCPY
        ld hl,nrec
        inc (hl)
        ret

; ---- fv_run: HL = the browser's entry (its full path), B bit 0 = a directory ----
fv_run:
        xor a
        ld (quiet),a
        ld (tab),a
        ld (sel),a
        push bc                 ; the entry as a favourite (a directory with '/') -> bpath
        call API_STRLEN
        ld a,b
        pop bc
        cp PLEN-2
        jr c,fr_short
        xor a                   ; too long: INST says so
        ld (bpath),a
        jr fr_info
fr_short:
        push bc
        ld de,bpath
        call API_STRCPY
        pop bc
        bit 0,b
        jr z,fr_info
        dec de                  ; a directory: '/' at its end (not twice)
        ld a,(de)
        inc de
        cp '/'
        jr z,fr_info
        ld a,'/'
        ld (de),a
        inc de
        xor a
        ld (de),a
fr_info:
        call API_INFO           ; the core's directory, cursor, CR afterwards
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
        ld l,(ix+CI_MODCR)
        ld h,(ix+CI_MODCR+1)
        ld (modcrp),hl
        call load_fav
        call load_rec
        ld hl,bpath             ; "INST add NAME"
        call last_name
        ld de,addtxt
        call API_STRCPY
fl_open:                        ; the window for the rows of the lists (its height follows them, wrows)
        ld ix,lwin
        call wrows
        add a,6
        ld (ix+W_H),a
        ld b,a
        ld a,25
        sub b
        srl a
        ld (ix+W_ROW),a
        ld (ix+W_COL),0+(80-LIST_W)/2   ; (0+: pasmo)
        ld (ix+W_W),LIST_W
        ld hl,s_title
        ld (ix+W_TITLE),l
        ld (ix+W_TITLE+1),h
        ld hl,fl_draw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        call API_WIN_OPEN
fl_key:
        call API_GETKEY
        jr c,fl_special
        cp 1Bh
        jp z,fl_esc
        cp 0Dh
        jp z,fl_enter
        cp 08h                  ; DEL (the backspace)
        jp z,fl_del
        cp 09h
        jp z,fl_tab
        jr fl_key
fl_special:
        cp K_STAB
        jp z,fl_tab
        cp K_LEFT               ; LEFT: the left tab (Favourites), RIGHT: the right one (Recent); the author
        jr z,fl_left            ; 2026-12-02: "nejen TAB, ale i LEFT a RIGHT"
        cp K_RIGHT
        jr z,fl_right
        cp K_INS
        jp z,fl_ins
        cp K_DEL                ; SHIFT+INST
        jp z,fl_del
        cp K_F8
        jp z,fl_del
        cp K_PGUP               ; SHIFT+UP
        jp z,fl_mvup
        cp K_PGDN
        jp z,fl_mvdown
        ld c,a
        ld a,(sel)
        ld b,a                  ; B = the old row
        ld a,c
        cp K_UP
        jr nz,fl_down
        ld a,b
        or a
        jr z,fl_key
        dec a
        jr fl_move
fl_down:
        cp K_DOWN
        jr nz,fl_key
        call count
        or a
        jr z,fl_key
        dec a
        cp b
        jr z,fl_key
        ld a,b
        inc a
fl_move:
        push af                 ; the bar off the old row, on the new one
        ld a,b
        call fl_invert
        pop af
        ld (sel),a
        call fl_invert
        jr fl_key

fl_reopen:                      ; the list changed: the window anew
        call API_WIN_CLOSE
        jp fl_open

; ---- ESC: back where the browser was ----
fl_esc:
        call home_back
        jp API_WIN_CLOSE
home_back:
        ld hl,home
        ld de,(curpp)
        jp API_STRCPY

fl_left:
        ld a,(tab)
        or a
        jp z,fl_key
        jr fl_tab
fl_right:
        ld a,(tab)
        or a
        jp nz,fl_key

; ---- TAB: the other list ----
fl_tab:
        ld a,(tab)
        xor 1
        ld (tab),a
        xor a
        ld (sel),a
        jr fl_reopen

; ---- CR: open the entry ----
fl_enter:
        call count
        or a
        jp z,fl_key
        call cur_path           ; HL = its path -> tpath
        ld de,tpath
        call API_STRCPY
        dec de                  ; a directory (ends with '/')
        ld a,(de)
        cp '/'
        jr nz,fe_file
        ld hl,tpath             ; its '/' away, but not of "/" and "cloud:/"
        call API_STRLEN
        ld a,b
        cp 2
        jr c,fe_dir
        dec de
        ld a,(de)
        inc de
        cp ':'
        jr z,fe_dir
        xor a
        ld (de),a
fe_dir:
        ld hl,tpath
        call API_DIR_LOAD
        jp c,fe_noread
        ld hl,0                 ; the browser in it, on its first entry
        xor a
        jr fe_go
fe_file:
        ld hl,tpath             ; the directory and the name
        call last_name          ; HL = the name in tpath
        push hl
        ld de,tname
        call API_STRCPY
        pop hl
        ld de,tpath+1
        or a
        sbc hl,de               ; HL = the index of its '/' in tpath
        jp c,fe_gone            ; (no '/')
        ld a,h
        or l
        ld de,tpath
        add hl,de               ; HL = the '/' (Z kept: "/NAME", the directory "/")
        jr z,fe_root
        dec hl
        ld a,(hl)
        inc hl
        cp ':'
        jr nz,fe_cut            ; "cloud:/NAME": the directory "cloud:/"
fe_root:
        inc hl
fe_cut:
        ld (hl),0
        ld hl,tpath
        call API_DIR_LOAD
        jr c,fe_noread
        ld (fe_idx),de          ; the name among the entries (HL of them)
        ld b,h
        ld c,l
        ld hl,0
fe_find:
        ld a,b
        or c
        jr z,fe_gone
        push hl
        push bc
        add hl,hl
        ld de,(fe_idx)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,6                 ; the name of the entry
        add hl,de
        ld de,tname
        call str_ieq
        pop bc
        pop hl
        jr z,fe_found
        inc hl
        dec bc
        jr fe_find
fe_found:
        ld a,1                  ; the core does CR on it
fe_go:
        ex de,hl
        ld hl,(brcurp)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(modcrp)
        ld (hl),a
        jp API_WIN_CLOSE
fe_noread:
        call home_back
        ld hl,s_noread
        ld de,qbuf
        call API_STRCPY
        ld hl,tpath
        call API_STRCPY
        ld hl,s_dot
        jr fe_msg
fe_gone:
        call home_back
        ld hl,tname
        ld de,qbuf
        call API_STRCPY
        ld hl,s_gone
fe_msg:
        call API_STRCPY
        ld hl,qbuf
        call API_MSG
        jp fl_key

; ---- INST: the browser's entry (in Recent: the chosen program) to the favourites ----
fl_ins:
        ld hl,bpath
        ld a,(tab)
        or a
        jr z,fi_have
        call count
        or a
        jp z,fl_key
        call cur_path
fi_have:
        ld a,(hl)
        or a
        ld de,s_long
        jr z,fi_msg
        ld (fi_path),hl
        ld c,0                  ; there already: the bar on it
fi_find:
        ld a,(nfav)
        cp c
        jr z,fi_new
        ld a,c
        ld de,favs
        call slot
        ld de,(fi_path)
        push bc
        call str_ieq
        pop bc
        jr z,fi_show
        inc c
        jr fi_find
fi_new:
        ld a,(nfav)
        cp FMAX
        ld de,s_full
        jr nc,fi_msg
        ld de,favs
        call slot
        ex de,hl
        ld hl,(fi_path)
        call API_STRCPY
        ld hl,nfav
        ld c,(hl)
        inc (hl)
        push bc
        call save_fav
        pop bc
fi_show:
        xor a                   ; the favourites, the bar on it
        ld (tab),a
        ld a,c
        ld (sel),a
        jp fl_reopen
fi_msg:
        ex de,hl
        call API_MSG
        jp fl_key

; ---- DEL, F8, SHIFT+INST: remove the entry (a question) ----
fl_del:
        call count
        or a
        jp z,fl_key
        call cur_path
        call last_name
        push hl
        ld hl,s_delq
        ld de,qbuf
        call API_STRCPY
        pop hl
        call API_STRCPY
        ld hl,s_delq0
        ld a,(tab)
        or a
        jr z,fd_q
        ld hl,s_delq1
fd_q:
        call API_STRCPY
        ld hl,qbuf
        call API_YESNO
        jp c,fl_key
        ld a,(tab)
        or a
        jr nz,fd_rec
        ld a,(sel)
        ld de,favs
        ld hl,nfav
        call list_del
        call save_fav
        jr fd_sel
fd_rec:
        ld a,(sel)
        ld de,recs
        ld hl,nrec
        call list_del
        call save_rec
fd_sel:
        call count              ; the bar on the next one, or the last one
        ld b,a
        ld a,(sel)
        cp b
        jr c,fd_set
        ld a,b
        or a
        jr z,fd_set
        dec a
fd_set:
        ld (sel),a
        jp fl_reopen

; ---- SHIFT+UP, SHIFT+DOWN: a favourite one place up or down ----
fl_mvup:
        ld a,(tab)
        or a
        jp nz,fl_key
        ld a,(sel)
        or a
        jp z,fl_key
        dec a
        ld (sel),a
        jr fm_swap
fl_mvdown:
        ld a,(tab)
        or a
        jp nz,fl_key
        ld a,(nfav)
        or a
        jp z,fl_key
        dec a
        ld b,a
        ld a,(sel)
        cp b
        jp nc,fl_key
        push af
        inc a
        ld (sel),a
        pop af
fm_swap:                        ; the favourites A and A + 1 exchanged
        ld de,favs
        call slot
        ld d,h
        ld e,l
        ld bc,PLEN
        ex de,hl
        add hl,bc
        ex de,hl
        ld b,PLEN
fs_byte:
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz fs_byte
        call save_fav
        jp fl_reopen

; ---- the window ----
; count: A = the entries of the list shown
count:
        ld a,(tab)
        or a
        ld a,(nfav)
        ret z
        ld a,(nrec)
        ret

; wrows: A = the rows of the window: the longer of the two lists, never fewer than before in this run. A smaller
; window would leave the screen around it blank (the browser below is gone, MF_DIRAREA): TAB, LEFT and RIGHT keep
; its size (the author 2026-12-02, the screen of the card after LEFT from a longer Recent)
wrows:
        ld a,(tab)
        push af
        xor a
        ld (tab),a
        call rows
        ld c,a
        ld a,1
        ld (tab),a
        call rows
        cp c
        jr nc,wr_long
        ld a,c
wr_long:
        ld c,a
        pop af
        ld (tab),a
        ld a,(wmax)
        cp c
        ret nc
        ld a,c
        ld (wmax),a
        ret

; rows: A = its rows (at least 1: "none")
rows:
        call count
        or a
        ret nz
        inc a
        ret

; cur_path: HL = the path of the entry under the bar
cur_path:
        ld a,(tab)
        or a
        ld de,favs
        jr z,cp_slot
        ld de,recs
cp_slot:
        ld a,(sel)
        jp slot

; fl_invert: the row A inverted
fl_invert:
        ld ix,lwin
        add a,(ix+W_ROW)
        add a,2
        ld d,a
        ld a,(ix+W_COL)
        add a,2
        ld e,a
        ld b,LW
        jp API_INVERT

; fl_draw: the tabs, the entries, the keys (IX = the window)
fl_draw:
        ld de,0
        call API_WIN_GOTO
        ld a,(tab)
        or a
        ld a,A_BAR
        jr z,fd_t0
        ld a,A_NORM
fd_t0:
        call API_ATTR
        ld hl,s_tab0
        call API_PUTS
        ld a,A_NORM
        call API_ATTR
        ld a,' '
        call API_PUTC
        ld a,(tab)
        or a
        ld a,A_NORM
        jr z,fd_t1
        ld a,A_BAR
fd_t1:
        call API_ATTR
        ld hl,s_tab1
        call API_PUTS
        ld a,A_NORM
        call API_ATTR
        call count
        or a
        jr nz,fd_lines
        ld de,1*256+0
        call API_WIN_GOTO
        ld a,(tab)
        or a
        ld hl,s_none0
        jr z,fd_none
        ld hl,s_none1
fd_none:
        call API_PUTS
        jr fd_keys
fd_lines:
        ld b,0
fd_line:
        push bc
        ld a,b
        call row_text
        pop bc
        push bc
        ld d,b
        inc d
        ld e,0
        call API_WIN_GOTO
        ld a,(sel)
        cp b
        ld a,A_NORM
        jr nz,fd_attr
        ld a,A_BAR
fd_attr:
        call API_ATTR
        ld hl,lbuf
        ld b,LW
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        call count
        cp b
        jr nz,fd_line
fd_keys:
        call wrows
        add a,2
        ld d,a
        ld e,0
        push de
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld a,(tab)
        or a
        ld hl,s_keys0
        jr z,fd_k
        ld hl,s_keys1
fd_k:
        call API_PUTS
        pop de
        inc d
        call API_WIN_GOTO
        ld a,(tab)
        or a
        ld hl,s_keys1b
        jr nz,fd_k2
        ld hl,s_add
        call API_PUTS
        ld hl,addtxt
        ld a,(hl)
        or a
        jr nz,fd_k2
        ld hl,s_toolong
fd_k2:
        ld b,LW-9
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; row_text: lbuf = the entry A of the list: its name (a directory with '/'), then its directory (the end of it)
row_text:
        ld (sel_tmp),a
        ld a,(sel)
        push af
        ld a,(sel_tmp)
        ld (sel),a
        call cur_path
        pop af
        ld (sel),a
        ld (rp),hl
        ld hl,lbuf
        ld (hl),' '
        ld de,lbuf+1
        ld bc,LW-1
        ldir
        ld hl,(rp)
        call last_name
        ld (np),hl
        ld de,lbuf
        ld b,C_DIR-2
        call put
        ld hl,(np)              ; the directory: rp .. np
        ld de,(rp)
        or a
        sbc hl,de
        ld a,h
        or l
        ret z
        ld bc,DIRW
        or a
        sbc hl,bc
        jr c,rt_short
        jr z,rt_short
        ld de,(rp)              ; longer: its end
        add hl,de
        ld b,DIRW
        jr rt_dir
rt_short:
        add hl,bc
        ld b,l
        ld hl,(rp)
rt_dir:
        ld de,lbuf+C_DIR
putn:                           ; B characters of HL to DE
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz putn
        ret
put:                            ; at most B characters of HL to DE (no 00h)
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        djnz put
        ret

; last_name: HL = the last name of the path HL (a directory: with its '/'; "/" and "cloud:/" themselves). Keeps BC
last_name:
        push bc
        ld (ln_path),hl
        call API_STRLEN
        ld c,b                  ; C = the end of the search
        ld a,b
        or a
        jr z,ln_whole
        ld e,b
        ld d,0
        add hl,de
        dec hl                  ; the last character
        ld a,(hl)
        cp '/'
        jr nz,ln_back
        ld a,b
        cp 2
        jr c,ln_whole
        dec c
        dec hl
ln_back:
        ld a,c
        or a
        jr z,ln_whole
        ld a,(hl)
        cp '/'
        jr z,ln_slash
        dec hl
        dec c
        jr ln_back
ln_slash:
        inc hl
        ld a,(hl)
        or a
        jr nz,ln_end
ln_whole:
        ld hl,(ln_path)
ln_end:
        pop bc
        ret

; ---- the lists ----
load_fav:
        ld hl,s_fav
        ld de,favs
        ld c,FMAX
        call load_list
        ld (nfav),a
        ret
load_rec:
        ld hl,s_recent
        ld de,recs
        ld c,RMAX
        call load_list
        ld (nrec),a
        ret
save_fav:
        ld hl,s_fav
        ld de,favs
        ld a,(nfav)
        jr save_list
save_rec:
        ld hl,s_recent
        ld de,recs
        ld a,(nrec)
        ; fall through

; save_list: the list (the table DE, A entries) into the file HL. CF = 1 not written (a message, not at the start)
save_list:
        ld (sl_path),hl
        ld (ll_tab),de
        ld (sl_n),a
        ld de,iobuf
        ld c,0
sl_item:
        ld a,(sl_n)
        cp c
        jr z,sl_write
        push de
        ld a,c
        ld de,(ll_tab)
        call slot
        pop de
        call API_STRCPY
        ld a,0Dh
        ld (de),a
        inc de
        ld a,0Ah
        ld (de),a
        inc de
        inc c
        jr sl_item
sl_write:
        ld hl,iobuf
        ex de,hl
        or a
        sbc hl,de
        push hl
        ld hl,(sl_path)
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        pop bc
        jr c,sl_err
        ld a,b
        or c
        jr z,sl_close
        ld hl,iobuf
        call API_FWRITE
        jr c,sl_close_err
sl_close:
        call API_FCLOSE
        ret nc
        jr sl_err
sl_close_err:
        call API_FCLOSE
sl_err:
        ld a,(quiet)
        or a
        scf
        ret nz
        ld hl,s_err
        call API_MSG
        scf
        ret

; load_list: the file HL into the table DE (at most C entries, a line each, empty lines skipped). Out: A = entries
load_list:
        ld (ll_tab),de
        ld a,c
        ld (ll_max),a
        ld de,iobuf
        call read_file
        ld a,0
        ret c
        ld hl,iobuf
        add hl,bc
        ld (hl),0
        ld hl,iobuf
        ld c,0
ll_line:
        ld a,(hl)
        or a
        jr z,ll_end
        cp 0Dh
        jr z,ll_skip
        cp 0Ah
        jr z,ll_skip
        ld a,(ll_max)
        cp c
        jr z,ll_end
        push hl
        ld a,c
        ld de,(ll_tab)
        call slot
        ex de,hl
        pop hl
        ld b,PLEN-1
ll_char:
        ld a,(hl)
        or a
        jr z,ll_put
        cp 0Dh
        jr z,ll_put
        cp 0Ah
        jr z,ll_put
        inc hl
        inc b
        dec b
        jr z,ll_char            ; (too long: the rest dropped)
        ld (de),a
        inc de
        dec b
        jr ll_char
ll_put:
        xor a
        ld (de),a
        inc c
        jr ll_line
ll_skip:
        inc hl
        jr ll_line
ll_end:
        ld a,c
        ret

; read_file: the file HL to DE (at most IOMAX bytes). Out: BC = its length; CF = 1 not there
read_file:
        ld (rf_dst),de
        ld a,FA_READ
        call API_FOPEN
        jr c,rdf_none
        ld hl,fsize
        call API_FSIZE
        ld bc,IOMAX
        ld hl,(fsize+2)
        ld a,h
        or l
        jr nz,rdf_read
        ld hl,(fsize)
        or a
        sbc hl,bc
        jr nc,rdf_read
        ld bc,(fsize)
rdf_read:
        push bc
        ld hl,(rf_dst)
        call API_FREAD
        call API_FCLOSE
        pop bc
        or a
        ret
rdf_none:
        ld a,UC_STORNO          ; the error of the missing file away
        out (UC_CMD),a
        scf
        ret

; list_del: the entry A of the list (the table DE, its count at (HL)) away, the ones after it one place up
list_del:
        ld (ld_cnt),hl
        ld c,a
        call slot               ; HL = the entry
        push hl
        ld de,PLEN
        add hl,de
        push hl                 ; the next one
        ld hl,(ld_cnt)
        ld a,(hl)
        dec a
        sub c                   ; the entries after it
        ld de,0
        call slot
        ld b,h
        ld c,l
        pop hl
        pop de
        ld a,b
        or c
        jr z,ld_count
        ldir
ld_count:
        ld hl,(ld_cnt)
        dec (hl)
        ret

; slot: HL = the entry A of the table DE (A * PLEN). Keeps BC, DE
slot:
        ld l,0
        srl a
        rr l
        ld h,a
        add hl,de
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

s_fav:
        defb '/unicard/umgr/fav.cfg', 0
s_recent:
        defb '/unicard/umgr/recent.cfg', 0
s_last:
        defb '/unicard/umgr/last.cfg', 0
s_title:
        defb 'Favourites', 0
s_tab0:
        defb ' Favourites ', 0
s_tab1:
        defb ' Recent ', 0
s_none0:
        defb 'No favourites yet: INST adds the entry of the browser.', 0
s_none1:
        defb 'No program run yet.', 0
s_keys0:
        defb 'CR open  DEL remove  SHIFT+UP/DOWN move  TAB/RIGHT Recent  ESC back', 0
s_keys1:
        defb 'CR open  DEL remove  INST to the favourites  TAB/LEFT Favourites', 0
s_keys1b:
        defb 'The programs run last, the newest first.', 0
s_add:
        defb 'INST add ', 0
s_toolong:
        defb '(the path is too long)', 0
s_long:
        defb 'The path is too long for the favourites.', 0
s_full:
        defb 'There is room for 16 favourites.', 0
s_delq:
        defb 'Remove ', 0
s_delq0:
        defb ' from the favourites?', 0
s_delq1:
        defb ' from the recent programs?', 0
s_gone:
        defb ' is not there any more.', 0
s_noread:
        defb 'Cannot read ', 0
s_dot:
        defb '.', 0
s_err:
        defb 'Cannot write the list to /unicard/umgr.', 0
quiet:      defb 0              ; at the start: no messages
tab:        defb 0              ; 0 favourites, 1 recent
sel:        defb 0
sel_tmp:    defb 0
nfav:       defb 0
nrec:       defb 0
ll_max:     defb 0
sl_n:       defb 0
ll_tab:     defw 0
sl_path:    defw 0
rf_dst:     defw 0
ld_cnt:     defw 0
fi_path:    defw 0
fe_idx:     defw 0
curpp:      defw 0              ; the core's cur_path, br_cur, mod_cr
brcurp:     defw 0
modcrp:     defw 0
rp:         defw 0
np:         defw 0
ln_path:    defw 0
fsize:      defs 4
lwin:       defs 8
lbuf:       defs LW
            defb 0
wmax:       defb 0              ; the window's rows so far (wrows)
mod_end:
favs        equ mod_end         ; FMAX paths (after the module: not in its file)
recs        equ mod_end+FMAX*PLEN
iobuf       equ mod_end+(FMAX+RMAX)*PLEN    ; a list as a file (IOMAX + its 00h)
lastp       equ iobuf+IOMAX+1   ; the program run last (fv_start)
bpath       equ lastp+PLEN      ; the browser's entry as a favourite
tpath       equ bpath+PLEN      ; CR: the path being opened
tname       equ tpath+PLEN
home        equ tname+PLEN      ; the browser's directory (256)
addtxt      equ home+256
qbuf        equ addtxt+PLEN     ; a message or a question
