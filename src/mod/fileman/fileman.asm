; Module FILEMAN: the two-panel file manager (F in the browser, File menu; docs/fileman.md), keys as in Norton
; Commander: TAB the other panel, F3 view, F4 edit, F5 copy, F6 move or rename, F7 new directory, F8 delete
; (directories with all inside), INST and + - * mark. ESC back to the browser in the active panel's directory, CR on
; a file: the browser does CR on it. Letters find names as in the browser.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; The directories are read by the core (API_DIR_LOAD: as the browser's, sorted, with ".." and cloud:) into
; DIR_AREA and copied into the panel: the left one in the work area 6000h-7FFFh, the right one after the module up
; to BSS. An entry is as the core's: +0 flags (DF_*, bits 4-7 the type), +1 size (4), +5 length, +6 name, 00h;
; bit 3 marks it here. The operations go to the card as in the module fileops before: COPY 9Ah (UC API rev 2, in
; the background with the progress, ESC = STORNO), RENAME 34h, UNLINK 31h, MKDIR 40h, STAT 30h.

        include "umx.inc"

PW          equ 40              ; a panel's width with its frame
INNER       equ PW-2
PROWS       equ 20              ; rows of entries
PROW0       equ 2               ; the first of them (row 1: the frame with the path)
NAMEW       equ 26              ; cells of a name
PATHW       equ 34              ; cells of the path in the frame
INFO_ROW    equ 23
KEYS_ROW    equ 24
PATHMAX     equ 250
NAMEMAX     equ 31              ; a new name: the card's FatFs takes long names up to 31 characters (FF_MAX_LFN 32)
FIND_MAX    equ 16
FIND_TIME   equ 50              ; frames (1 s)
S_PROGRESS  equ 40h             ; status bit 6: a command runs in the background

DF_DIR      equ 0               ; the core's flags (src/core/dir.asm)
DF_UP       equ 1
DF_VOL      equ 2
DF_MARK     equ 3               ; marked (only here)

PS_COUNT    equ 0               ; a panel (IY): entries
PS_TOP      equ 2               ; the first one shown
PS_CUR      equ 4               ; the cursor
PS_BASE     equ 6               ; its memory: the index, then the entries
PS_END      equ 8
PS_MARKS    equ 10
PS_NDIRS    equ 12
PS_NFILES   equ 14
PS_COL      equ 16              ; the first column on the screen
PS_TRUNC    equ 17              ; 1: more entries than room
PS_MSIZE    equ 18              ; the bytes of the marked files (4)
PS_PATH     equ 22              ; the directory (256 bytes)
P_SIZE      equ PS_PATH+256

BSS         equ 0F900h          ; buffers (not in the file)
panel0      equ BSS
panel1      equ panel0+P_SIZE
srcp        equ panel1+P_SIZE   ; paths of an operation (256 each)
dstp        equ srcp+256
line        equ dstp+256        ; a row being drawn (84)
txt         equ line+84         ; texts of the questions, an old path (340)
botb        equ txt+340         ; the frame's bottom text (48)
findb       equ botb+48         ; the start of a name typed (FIND_MAX)
mask        equ findb+FIND_MAX  ; the mask of + and - (32)
numb        equ mask+32         ; a number (12)
ST0         equ 6000h           ; the left panel's entries
ST0_END     equ 8000h

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA, MENU_FILE, 'F', 0      ; (MF_DIRAREA: the core reads its directory again afterwards)
        defw mod_end-MOD_BASE
        defw fm_run, 0
        defw 0
        defb 'File manager'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 6, 'Files', 0      ; F6 (SHIFT+F1)
        defs MOD_BASE+MH_LEN-$

; ---- fm_run: the left panel in the browser's directory on its cursor, the right one as the last time ----
fm_run:
        call API_INFO           ; the core's pointers
        push hl
        pop ix
        ld l,(ix+CI_CURPATH)
        ld h,(ix+CI_CURPATH+1)
        ld (curp),hl
        ld l,(ix+CI_CAPS)
        ld h,(ix+CI_CAPS+1)
        ld a,(hl)
        ld (caps),a
        ld l,(ix+CI_BRCUR)
        ld h,(ix+CI_BRCUR+1)
        ld (brcurp),hl
        ld l,(ix+CI_FOLD)
        ld h,(ix+CI_FOLD+1)
        ld (foldp),hl
        ld l,(ix+CI_FRAMES)
        ld h,(ix+CI_FRAMES+1)
        ld (framep),hl
        ld l,(ix+CI_MODCR)
        ld h,(ix+CI_MODCR+1)
        ld (modcrp),hl
        xor a
        ld (quit),a
        ld (find_len),a
        ld (mask+1),a           ; the mask of + and -: * (BSS is not cleared)
        ld a,'*'
        ld (mask),a
        ld iy,panel1            ; the panels empty
        ld hl,mod_end
        ld de,BSS
        ld a,PW
        call pn_init
        ld iy,panel0
        ld hl,ST0
        ld de,ST0_END
        xor a
        call pn_init
        call cfg_load           ; txt = the other panel's directory, its cursor, the active side
        ld hl,panel0            ; the browser's directory in the panel active the last time
        ld de,panel1
        ld a,(cf_side)
        cp 'R'
        jr nz,fr_sides
        ex de,hl
fr_sides:
        ld (act),hl
        ld (oth),de
        ld de,PS_PATH
        add hl,de
        ex de,hl
        ld hl,(curp)
        call API_STRCPY
        ld hl,(oth)
        ld de,PS_PATH
        add hl,de
        ex de,hl
        ld hl,txt
        call API_STRCPY
        ld hl,fm_repaint
        call API_BASE
        call fm_paint
        ld iy,(oth)
        ld hl,(cf_cur)
        ld (iy+PS_CUR),l
        ld (iy+PS_CUR+1),h
        ld hl,(cf_top)
        ld (iy+PS_TOP),l
        ld (iy+PS_TOP+1),h
        call pn_reload
        ld iy,(act)
        ld hl,(brcurp)
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (iy+PS_CUR),l
        ld (iy+PS_CUR+1),h
        call pn_reload
        call fm_paint
fm_loop:
        ld iy,(act)
        call fm_getkey
        call fm_do
        ld a,(quit)
        or a
        jr z,fm_loop
        ld a,(qcr)              ; 0 ESC, 1 CR on a file, 'V' or 'E': that module on it, then here again

; ---- fm_exit: the browser in the active panel's directory, on its cursor; A for the core (CI_MODCR) ----
fm_exit:
        ld hl,(modcrp)
        ld (hl),a
        ld iy,(act)
        call pn_path
        ld de,(curp)
        call API_STRCPY
        ld hl,(brcurp)
        ld a,(iy+PS_CUR)
        ld (hl),a
        inc hl
        ld a,(iy+PS_CUR+1)
        ld (hl),a
        jp cfg_save

; pn_init: the panel IY empty: memory HL to DE, column A
pn_init:
        ld (iy+PS_COL),a
        ld (iy+PS_BASE),l
        ld (iy+PS_BASE+1),h
        ld (iy+PS_END),e
        ld (iy+PS_END+1),d
        xor a
        ld (iy+PS_COUNT),a
        ld (iy+PS_COUNT+1),a
        ld (iy+PS_TOP),a
        ld (iy+PS_TOP+1),a
        ld (iy+PS_CUR),a
        ld (iy+PS_CUR+1),a
        ld (iy+PS_TRUNC),a
        ld (iy+PS_PATH),'/'
        ld (iy+PS_PATH+1),a
        jp pn_stats

; ---- keys ----
; fm_getkey: a key (A, CF = special); while a start of a name is typed, its time ends it
fm_getkey:
        ld a,(find_len)
        or a
        jp z,API_GETKEY
fg_poll:
        call API_KEY            ; one frame
        ret nz
        call find_age
        jr c,fg_poll
        call find_end
        jp API_GETKEY

fm_do:
        jr c,fm_special
        cp '?'
        jr z,fd_cmd
        cp '+'
        jr z,fd_cmd
        cp '-'
        jr z,fd_cmd
        cp '*'
        jr z,fd_cmd
        cp ' '                  ; a space only inside a start typed
        jr z,fd_space
        cp 21h
        jr c,fd_cmd
        cp 7Fh
        jp c,fm_find
fd_cmd:
        cp 1Bh                  ; BREAK / ESC (the author 2026-11-15, as the browser; DEL did it): a find typed: only
        jr nz,fd_other          ; its end; else the parent directory, in the root back to the browser (as F10)
        ld a,(find_len)
        or a
        jp nz,find_end
        call pn_path
        inc hl
        ld a,(hl)
        or a
        jr z,fm_esc
        jp pn_up
fd_other:
        call find_end
        cp 0Dh
        jp z,fm_enter
        cp 09h
        jp z,fm_tab
        cp '?'
        jp z,fm_help
        cp '+'
        jp z,mk_plus
        cp '-'
        jp z,mk_minus
        cp '*'
        jp z,mk_invert
        ret
fd_space:
        ld a,(find_len)
        or a
        ld a,' '
        jp nz,fm_find
        ret
fm_esc:
        xor a
fm_quit:                        ; A = what the core does then (CI_MODCR)
        ld (qcr),a
        ld a,1
        ld (quit),a
        ret

; fm_view, fm_edit: F3, F4: the viewer or the editor on the cursor's file, then back here
fm_view:
        ld c,'V'
        jr fv_go
fm_edit:
        ld c,'E'
fv_go:
        call pe_cur
        ret c
        ld a,(hl)
        and 1 << DF_DIR | 1 << DF_UP | 1 << DF_VOL
        ret nz                  ; a file only
        ld a,c
        jr fm_quit
fm_special:
        call find_end
        cp K_STAB               ; SHIFT+TAB: the other panel too
        jp z,fm_tab
        cp K_ALT                ; ALPHA+letter
        jr c,fs_keys
        cp K_ALT+26
        jr nc,fs_keys
        add a,'A'-K_ALT
        cp 'C'
        jp z,op_copy
        cp 'M'
        jp z,op_move
        cp 'N'
        jp z,op_mkdir
        cp 'D'
        jp z,op_delete
        cp 'R'
        jp z,fm_reload
        cp 'V'
        jr z,fm_view
        cp 'E'
        jr z,fm_edit
        ret
fs_keys:
        cp K_F3
        jr z,fm_view
        cp K_F4
        jr z,fm_edit
        cp K_F5
        jp z,op_copy
        cp K_F6
        jp z,op_move
        cp K_F7
        jp z,op_mkdir
        cp K_F8
        jp z,op_delete
        cp K_F10
        jr z,fm_esc
        cp K_F1
        jp z,fm_help
        cp K_INS
        jp z,mk_toggle
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        ld de,1
        cp K_UP
        jr z,fs_minus
        cp K_DOWN
        jr z,fs_plus
        ld de,PROWS
        cp K_LEFT
        jr z,fs_minus
        cp K_PGUP
        jr z,fs_minus
        cp K_RIGHT
        jr z,fs_plus
        cp K_PGDN
        jr z,fs_plus
        ld hl,0
        cp K_HOME
        jr z,fs_go
        cp K_LHOME
        jr z,fs_go
        cp K_LEND
        ret nz
        ld hl,7FFFh             ; past the last: clamped
        jr fs_go
fs_minus:
        or a
        sbc hl,de
        jr nc,fs_go
        ld hl,0
        jr fs_go
fs_plus:
        add hl,de
fs_go:
        jp pn_goto

; fm_tab: the other panel active
fm_tab:
        call bar_cur            ; the bar off here
        ld hl,(act)
        ld de,(oth)
        ld (act),de
        ld (oth),hl
        call pn_frame           ; the path not highlighted
        ld iy,(act)
        call pn_frame
        call bar_cur
        jp info_draw

fm_help:
        ld hl,s_help
        jp API_MSG

; ---- the panels: reading ----
; pn_reload: read the panel's directory again (the root when it cannot), the cursor kept (clamped)
pn_reload:
        call pn_load
        ret nc
        call pn_path
        ld (hl),'/'
        inc hl
        ld (hl),0
        call pn_load
        ret nc
        xor a                   ; not even the root: empty
        ld (iy+PS_COUNT),a
        ld (iy+PS_COUNT+1),a
        jp pn_stats

; pn_load: read the panel's directory (API_DIR_LOAD) and copy it in. CF = 1 it cannot be read (the panel kept)
pn_load:
        call pn_path
        call API_DIR_LOAD       ; HL = entries, DE = their index
        ret c
        ld (fl_src),de
        ld (fl_n),hl
        xor a
        ld (iy+PS_TRUNC),a
        ld (iy+PS_COUNT),a
        ld (iy+PS_COUNT+1),a
        ld e,(iy+PS_BASE)
        ld d,(iy+PS_BASE+1)
        ld (fl_idx),de
        add hl,hl               ; the entries after an index of all
        add hl,de
        ld (fl_dat),hl
pl_loop:
        ld hl,(fl_n)
        ld a,h
        or l
        jr z,pl_end
        dec hl
        ld (fl_n),hl
        ld hl,(fl_src)
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (fl_src),hl          ; DE = the core's entry
        ld hl,5
        add hl,de
        ld a,(hl)
        add a,7
        ld c,a
        ld b,0                  ; BC = its size
        ld hl,(fl_dat)
        add hl,bc
        push de
        ld e,(iy+PS_END)
        ld d,(iy+PS_END+1)
        ex de,hl
        or a
        sbc hl,de               ; the end - past it
        pop hl                  ; HL = the core's entry
        jr c,pl_full
        ld de,(fl_dat)
        push de
        push hl
        ld hl,(fl_idx)          ; the index -> it
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (fl_idx),hl
        pop hl
        ldir
        ld (fl_dat),de
        pop hl
        res DF_MARK,(hl)
        ld l,(iy+PS_COUNT)
        ld h,(iy+PS_COUNT+1)
        inc hl
        ld (iy+PS_COUNT),l
        ld (iy+PS_COUNT+1),h
        jr pl_loop
pl_full:
        ld (iy+PS_TRUNC),1
pl_end:
        call pn_clamp
        call pn_stats
        or a
        ret

; pn_clamp: the cursor in the list, the page around it
pn_clamp:
        ld e,(iy+PS_COUNT)
        ld d,(iy+PS_COUNT+1)
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        or a
        sbc hl,de
        jr c,pc_in
        ld a,d
        or e
        jr z,pc_zero
        dec de
        ld (iy+PS_CUR),e
        ld (iy+PS_CUR+1),d
        jr pc_in
pc_zero:
        ld (iy+PS_CUR),a
        ld (iy+PS_CUR+1),a
pc_in:
        ; fall through

; pn_fix_top: the page so that the cursor is on it. CF = 1 when it moved
pn_fix_top:
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        ld e,(iy+PS_TOP)
        ld d,(iy+PS_TOP+1)
        or a
        sbc hl,de
        jr c,pft_up             ; the cursor above the page
        ld de,PROWS
        or a
        sbc hl,de
        ccf
        ret nc                  ; on the page
        ld l,(iy+PS_CUR)        ; below it: the cursor on its last row
        ld h,(iy+PS_CUR+1)
        ld de,PROWS-1
        or a
        sbc hl,de
        jr pft_set
pft_up:
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
pft_set:
        ld (iy+PS_TOP),l
        ld (iy+PS_TOP+1),h
        scf
        ret

; pn_stats: the panel's directories, files and marked entries counted
pn_stats:
        ld hl,0
        ld (st_d),hl
        ld (st_f),hl
        ld (st_m),hl
        ld (st_mb),hl
        ld (st_mb+2),hl
        ld bc,0
ps_loop:
        ld l,(iy+PS_COUNT)
        ld h,(iy+PS_COUNT+1)
        or a
        sbc hl,bc
        jr z,ps_end
        ld h,b
        ld l,c
        call pe_ptr
        ld a,(hl)
        inc bc
        and 1 << DF_UP | 1 << DF_VOL
        jr nz,ps_loop
        ld a,(hl)
        push hl
        ld hl,st_f
        bit DF_DIR,a
        jr z,ps_count
        ld hl,st_d
ps_count:
        call inc16
        pop hl
        bit DF_MARK,a
        jr z,ps_loop
        push hl
        ld hl,st_m
        call inc16
        pop hl
        inc hl                  ; its size added
        ld de,st_mb
        push bc
        ld b,4
        or a
ps_add:
        ld a,(de)
        adc a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz ps_add
        pop bc
        jr ps_loop
ps_end:
        ld hl,(st_d)
        ld (iy+PS_NDIRS),l
        ld (iy+PS_NDIRS+1),h
        ld hl,(st_f)
        ld (iy+PS_NFILES),l
        ld (iy+PS_NFILES+1),h
        ld hl,(st_m)
        ld (iy+PS_MARKS),l
        ld (iy+PS_MARKS+1),h
        ld hl,(st_mb)
        ld (iy+PS_MSIZE),l
        ld (iy+PS_MSIZE+1),h
        ld hl,(st_mb+2)
        ld (iy+PS_MSIZE+2),l
        ld (iy+PS_MSIZE+3),h
        ret

inc16:
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; pe_ptr: HL = the entry number HL of the panel IY. Keeps BC
pe_ptr:
        add hl,hl
        ld e,(iy+PS_BASE)
        ld d,(iy+PS_BASE+1)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret

; pe_cur: HL = the cursor's entry, CF = 1 the panel is empty. Keeps BC
pe_cur:
        ld a,(iy+PS_COUNT)
        or (iy+PS_COUNT+1)
        scf
        ret z
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        call pe_ptr
        or a
        ret

; pn_path: HL = the panel's directory. Keeps BC, DE
pn_path:
        push iy
        pop hl
        push de
        ld de,PS_PATH
        add hl,de
        pop de
        ret

; pn_named: the cursor on the entry named HL (exactly), if there is one
pn_named:
        ld (nm_name),hl
        ld bc,0
pnn_loop:
        ld l,(iy+PS_COUNT)
        ld h,(iy+PS_COUNT+1)
        or a
        sbc hl,bc
        ret z
        ld h,b
        ld l,c
        call pe_ptr
        ld de,6
        add hl,de
        ld de,(nm_name)
        call streq
        jr z,pnn_found
        inc bc
        jr pnn_loop
pnn_found:
        ld (iy+PS_CUR),c
        ld (iy+PS_CUR+1),b
        jp pn_fix_top

; ---- the panels: moving ----
; pn_goto: the cursor to HL (clamped); the bar moves, or the page
pn_goto:
        ld e,(iy+PS_COUNT)
        ld d,(iy+PS_COUNT+1)
        ld a,d
        or e
        ret z
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,pg_in
        ex de,hl
        dec hl
pg_in:
        ld e,(iy+PS_CUR)
        ld d,(iy+PS_CUR+1)
        or a
        sbc hl,de
        add hl,de
        ret z
        push hl
        call bar_cur            ; off
        pop hl
        ld (iy+PS_CUR),l
        ld (iy+PS_CUR+1),h
        call pn_fix_top
        jr c,pg_page
        call bar_cur            ; on
        jp info_draw
pg_page:
        call pn_rows
        jp info_draw

; pn_enter: CR: a directory opened (".." the parent), a file: back to the browser, which does CR on it
fm_enter:
        call pe_cur
        ret c
        ld a,(hl)
        bit DF_UP,a
        jp nz,pn_up
        bit DF_VOL,a
        jr nz,fe_vol
        bit DF_DIR,a
        jr nz,fe_dir
        ld a,1                  ; a file: the browser does CR on it
        jp fm_quit
fe_vol:                         ; "cloud:" -> "cloud:/"
        ld de,6
        add hl,de
        ld de,dstp
        call API_STRCPY
        ld a,'/'
        ld (de),a
        inc de
        xor a
        ld (de),a
        jr fe_go
fe_dir:
        ld de,6
        add hl,de
        ld b,h
        ld c,l
        call pn_path
        ld de,dstp
        call mkpath
        ld hl,s_long
        jp c,API_MSG
fe_go:
        call pn_path            ; the old one kept (txt) for a directory that cannot be read
        ld de,txt
        call API_STRCPY
        ld hl,dstp
        call pn_path
        ex de,hl
        ld hl,dstp
        call API_STRCPY
        xor a
        ld (iy+PS_CUR),a
        ld (iy+PS_CUR+1),a
        ld (iy+PS_TOP),a
        ld (iy+PS_TOP+1),a
        call pn_load
        jr nc,pn_shown
        ld hl,txt
        call pn_path
        ex de,hl
        ld hl,txt
        call API_STRCPY
        call pn_reload
        call pn_shown
        ld hl,s_noread
        jp API_MSG
pn_shown:
        call pn_draw
        jp info_draw

; pn_up: DEL, "..": the parent directory, the cursor on the one left
pn_up:
        call pn_path
        inc hl
        ld a,(hl)
        dec hl
        or a
        ret z                   ; the root
        ld d,h
        ld e,l
pu_scan:                        ; DE = the last '/'
        ld a,(hl)
        or a
        jr z,pu_found
        cp '/'
        jr nz,pu_next
        ld d,h
        ld e,l
pu_next:
        inc hl
        jr pu_scan
pu_found:
        inc de
        ld a,(de)
        dec de
        or a
        jr nz,pu_name
        ld (de),a               ; "cloud:/": back to "/", the cursor on "cloud:"
        call pn_path
        ld de,txt
        call API_STRCPY
        call pn_path
        ld (hl),'/'
        inc hl
        ld (hl),0
        jr pu_load
pu_name:
        push de
        inc de
        ex de,hl
        ld de,txt
        call API_STRCPY         ; the name left
        call pn_path
        ex de,hl                ; DE = the path
        pop hl                  ; HL = its last '/'
        or a
        sbc hl,de
        add hl,de
        jr z,pu_keep            ; "/NAME" -> "/"
        dec hl
        ld a,(hl)
        inc hl
        cp ':'
        jr nz,pu_cut
pu_keep:
        inc hl                  ; "cloud:/NAME" -> "cloud:/"
pu_cut:
        ld (hl),0
pu_load:
        xor a
        ld (iy+PS_CUR),a
        ld (iy+PS_CUR+1),a
        call pn_reload
        ld hl,txt
        call pn_named
        jr pn_shown

; ---- drawing ----
; fm_paint: the whole screen (cleared first: no HW scroll left by a module before)
fm_paint:
        call API_CLS
        ld de,KEYS_ROW
; fm_repaint: the rows D..E (API_BASE: the core passes the rows of a closed window, 0..24 for all). Every row is
; drawn whole, so nothing else must be cleared
fm_repaint:
        push iy
        ld a,e
        ld (fr_end),a
        ld a,d
fr_loop:
        push af
        call fm_row
        pop af
        ld hl,fr_end
        cp (hl)
        inc a
        jr c,fr_loop
        pop iy
        ret

; fm_row: the row A of the screen
fm_row:
        or a
        jr z,fw_head
        cp KEYS_ROW
        jr z,fw_keys
        cp INFO_ROW
        jr z,fw_info
        ld iy,panel0
        call fw_panel
        ld iy,panel1
fw_panel:                       ; the row A (1-22) of the panel IY. Keeps A
        push af
        cp 1
        jr z,fw_frame
        cp PROW0+PROWS
        jr z,fw_bottom
        sub PROW0
        call pn_row
        pop af
        ret
fw_frame:
        call pn_frame
        pop af
        ret
fw_bottom:
        call pn_bottom
        pop af
        ret
fw_info:
        ld iy,(act)
        jp info_draw
fw_head:
        ld a,A_REV
        call API_ATTR
        ld de,0
        call API_GOTO
        ld hl,s_head
        ld b,72
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        jp API_CLOCK
fw_keys:
        ld a,A_REV
        call API_ATTR
        ld de,KEYS_ROW*256
        call API_GOTO
        ld hl,s_keys
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

pn_draw:
        call pn_frame
        call pn_rows
        jp pn_bottom

; pn_frame: the frame's top with the path (reversed in the active panel)
pn_frame:
        ld hl,line
        ld (hl),0C9h            ; box drawing of CP852
        inc hl
        ld b,INNER
        ld a,0CDh
pf_fill:
        ld (hl),a
        inc hl
        djnz pf_fill
        ld (hl),0BBh
        ld d,1
        ld e,(iy+PS_COL)
        call API_GOTO
        ld hl,line
        ld b,PW
        call API_PUTSN
        call pn_is_act
        ld a,A_NORM
        jr nz,pf_attr
        ld a,A_REV
pf_attr:
        call API_ATTR
        ld a,(iy+PS_COL)
        add a,2
        ld e,a
        ld d,1
        call API_GOTO
        ld a,' '
        call API_PUTC
        call pn_path
        call API_STRLEN
        ld a,b
        sub PATHW
        jr c,pf_put             ; it fits
        ld e,a                  ; else its end
        ld d,0
        add hl,de
        ld b,PATHW
pf_put:
        call API_PUTSN
        ld a,' '
        call API_PUTC
        ld a,A_NORM
        jp API_ATTR

; pn_is_act: Z when IY is the active panel. Keeps BC, DE, HL
pn_is_act:
        push hl
        push de
        push iy
        pop hl
        ld de,(act)
        or a
        sbc hl,de
        pop de
        pop hl
        ret

; pn_bottom: the frame's bottom: "D dirs, F files" or "N marked"
pn_bottom:
        ld hl,line
        ld (hl),0C8h
        inc hl
        ld b,INNER
        ld a,0CDh
pb_fill:
        ld (hl),a
        inc hl
        djnz pb_fill
        ld (hl),0BCh
        ld d,PROW0+PROWS
        ld e,(iy+PS_COL)
        call API_GOTO
        ld hl,line
        ld b,PW
        call API_PUTSN
        ld de,botb
        ld a,' '
        ld (de),a
        inc de
        ld l,(iy+PS_MARKS)
        ld h,(iy+PS_MARKS+1)
        ld a,h
        or l
        jr z,pb_counts
        call API_DEC16
        ld hl,s_marked
        call API_STRCPY
        push iy
        pop hl
        ld bc,PS_MSIZE
        add hl,bc
        call API_DEC32
        ld hl,s_bytes
        call API_STRCPY
        jr pb_trunc
pb_counts:
        ld l,(iy+PS_NDIRS)
        ld h,(iy+PS_NDIRS+1)
        call API_DEC16
        ld hl,s_dirs
        call API_STRCPY
        ld l,(iy+PS_NFILES)
        ld h,(iy+PS_NFILES+1)
        call API_DEC16
        ld hl,s_files
        call API_STRCPY
pb_trunc:
        ld a,(iy+PS_TRUNC)
        or a
        ld hl,s_more
        call nz,API_STRCPY
        ld a,' '
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld a,(iy+PS_COL)
        add a,2
        ld e,a
        ld d,PROW0+PROWS
        call API_GOTO
        ld hl,botb
        jp API_PUTS

; pn_rows: the rows of the page
pn_rows:
        xor a
prs_loop:
        push af
        call pn_row
        pop af
        inc a
        cp PROWS
        jr nz,prs_loop
        ret

; pn_row: the row A of the page (the bar on it when it is the active panel's cursor)
pn_row:
        ld (pr_r),a
        ld e,a
        ld d,0
        ld l,(iy+PS_TOP)
        ld h,(iy+PS_TOP+1)
        add hl,de
        ld (pr_i),hl
        ld e,(iy+PS_COUNT)
        ld d,(iy+PS_COUNT+1)
        or a
        sbc hl,de
        jr nc,pr_empty
        ld hl,(pr_i)
        call pe_ptr
        call ent_text
        jr pr_put
pr_empty:
        ld hl,line+1
        ld b,INNER
pr_sp:
        ld (hl),' '
        inc hl
        djnz pr_sp
pr_put:
        ld a,0BAh
        ld (line),a
        ld (line+PW-1),a
        ld a,(pr_r)
        add a,PROW0
        ld d,a
        ld e,(iy+PS_COL)
        call API_GOTO
        ld hl,line
        ld b,PW
        call API_PUTSN
        call pn_is_act
        ret nz
        ld hl,(pr_i)
        ld e,(iy+PS_CUR)
        ld d,(iy+PS_CUR+1)
        or a
        sbc hl,de
        ret nz
        ld a,(pr_r)
        jr bar_row

; bar_cur: the bar of the cursor inverted (on or off), when it is on the page
bar_cur:
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        ld e,(iy+PS_TOP)
        ld d,(iy+PS_TOP+1)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,l
        cp PROWS
        ret nc
        ld a,(iy+PS_COUNT)
        or (iy+PS_COUNT+1)
        ret z
        ld a,l
; bar_row: the row A of the page inverted
bar_row:
        add a,PROW0
        ld d,a
        ld a,(iy+PS_COL)
        inc a
        ld e,a
        ld b,INNER
        jp API_INVERT

; ent_text: the entry HL as INNER characters at line+1: mark, name, size or <DIR>
ent_text:
        ld de,line+1
        ld a,(hl)
        ld (et_flags),a
        ld a,' '
        ld (de),a
        ld a,(et_flags)
        bit DF_MARK,a
        jr z,et_name
        ld a,'*'
        ld (de),a
et_name:
        inc de
        push hl
        ld bc,5
        add hl,bc
        ld b,(hl)               ; the length
        inc hl
        ld c,NAMEW
        ld a,b
        cp NAMEW+1
        jr c,et_copy
        ld b,NAMEW-1            ; a long one: its start and '~'
et_copy:
        ld a,b
        or a
        jr z,et_pad
et_c1:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        dec c
        djnz et_c1
        ld a,c
        cp 1
        jr nz,et_pad
        ld a,(hl)
        or a
        jr z,et_pad
        ld a,'~'
        ld (de),a
        inc de
        dec c
et_pad:
        ld a,c
        or a
        jr z,et_size
        ld a,' '
et_p1:
        ld (de),a
        inc de
        dec c
        jr nz,et_p1
et_size:
        ld a,' '
        ld (de),a
        inc de
        pop hl
        ld a,(et_flags)
        push de
        ld de,s_up
        bit DF_UP,a
        jr nz,et_word
        ld de,s_vol
        bit DF_VOL,a
        jr nz,et_word
        ld de,s_dir
        bit DF_DIR,a
        jr nz,et_word
        pop de
        inc hl                  ; the size, right aligned in 10
        push de
        ld de,numb
        call API_DEC32
        xor a
        ld (de),a
        ex de,hl                ; HL past the digits
        ld de,numb
        or a
        sbc hl,de
        ld a,10
        sub l
        pop de
        ld b,a
        jr z,et_digits
        ld a,' '
et_sp:
        ld (de),a
        inc de
        djnz et_sp
et_digits:
        ld hl,numb
        jr et_put
et_word:
        ex de,hl
        pop de
et_put:                         ; 10 characters of HL (00h ends them)
        ld b,10
et_w1:
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        djnz et_w1
        ret

; info_draw: row 23: the start of a name typed, else the cursor's name
info_draw:
        ld de,INFO_ROW*256
        call API_GOTO
        ld a,(find_len)
        or a
        jr z,id_name
        ld hl,s_find            ; "Find: START"
        ld de,line
        call API_STRCPY
        ld hl,findb
        ld a,(find_len)
        ld c,a
        ld b,0
        ldir
        xor a
        ld (de),a
        ld hl,line
        jr id_put
id_name:
        call pe_cur
        jr nc,id_ent
        ld hl,s_empty
        jr id_put
id_ent:
        ld de,6
        add hl,de
id_put:
        ld a,' '
        call API_PUTC
        ld b,79
        jp API_PUTSN

; ---- find by letters (as the browser's: src/core/find.asm) ----
fm_find:
        call fold
        ld c,a
        call find_age           ; CF = 1 within the time
        ld hl,(framep)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (find_t),de
        jr nc,ff_single
        ld a,(find_len)
        or a
        jr z,ff_single
        dec a                   ; one letter so far and the same again: the next name with it
        jr nz,ff_grow
        ld a,(findb)
        cp c
        jr z,ff_single
ff_grow:
        ld a,(find_len)
        cp FIND_MAX
        ret nc
        ld e,a
        ld d,0
        ld hl,findb
        add hl,de
        ld (hl),c
        inc a
        ld b,a
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        call find_from
        ret c                   ; no name starts so: dropped
        ld a,b
        ld (find_len),a
        jr ff_move
ff_single:
        ld a,c
        ld (findb),a
        ld b,1
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        inc hl
        call find_from
        jp c,find_end
        ld a,1
        ld (find_len),a
ff_move:
        call pn_goto
        jp info_draw

; find_age: CF = 1 when the last character came less than FIND_TIME frames ago
find_age:
        ld hl,(framep)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,(find_t)
        or a
        sbc hl,de
        ld a,h
        or a
        ret nz                  ; (CF = 0)
        ld a,l
        cp FIND_TIME
        ret

; find_from: the first entry from HL on (around) whose name starts with the B characters of findb (folded),
; ".." left out. Out: HL = it, CF = 0; CF = 1 none. Keeps B
find_from:
        ld e,(iy+PS_COUNT)
        ld d,(iy+PS_COUNT+1)
        ld a,d
        or e
        scf
        ret z
        ld (ff_left),de
ffr_loop:
        push hl
        ld e,(iy+PS_COUNT)
        ld d,(iy+PS_COUNT+1)
        or a
        sbc hl,de
        pop hl
        jr c,ffr_in
        ld hl,0
ffr_in:
        push hl
        push bc
        call pe_ptr
        bit DF_UP,(hl)
        jr nz,ffr_no
        ld de,6
        add hl,de
        ld de,findb
ffr_cmp:
        ld a,(hl)
        or a
        jr z,ffr_no
        call fold
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,ffr_no
        inc hl
        inc de
        djnz ffr_cmp
        pop bc
        pop hl
        or a
        ret
ffr_no:
        pop bc
        pop hl
        inc hl
        push hl
        ld hl,(ff_left)
        dec hl
        ld (ff_left),hl
        ld a,h
        or l
        pop hl
        jr nz,ffr_loop
        scf
        ret

; fold: A without case and diacritics (the core's fold_tab). Keeps BC, DE, HL
fold:
        push hl
        ld hl,(foldp)
        add a,l
        ld l,a
        jr nc,fo_nc
        inc h
fo_nc:
        ld a,(hl)
        pop hl
        ret

; find_end: the find over, row 23 back. Keeps AF
find_end:
        push af
        ld a,(find_len)
        or a
        jr z,fe_none
        xor a
        ld (find_len),a
        call info_draw
fe_none:
        pop af
        ret

; ---- marks ----
; mk_toggle: INST: the cursor's entry marked or not, the cursor down
mk_toggle:
        call pe_cur
        ret c
        ld a,(hl)
        and 1 << DF_UP | 1 << DF_VOL
        jr nz,mt_down
        ld a,(hl)
        xor 1 << DF_MARK
        ld (hl),a
        call pn_stats
        call pn_bottom
        ld l,(iy+PS_CUR)        ; the row again (with the bar)
        ld h,(iy+PS_CUR+1)
        ld e,(iy+PS_TOP)
        ld d,(iy+PS_TOP+1)
        or a
        sbc hl,de
        ld a,l
        call pn_row
mt_down:
        ld l,(iy+PS_CUR)
        ld h,(iy+PS_CUR+1)
        inc hl
        jp pn_goto

mk_plus:
        ld a,1
        jr mk_mask
mk_minus:
        xor a
mk_mask:
        ld (mk_on),a
        ld hl,s_mark_t
        or a
        jr nz,mm_title
        ld hl,s_unmark_t
mm_title:
        ld de,s_mask_l          ; (the mask as the last time)
        ld bc,mask
        ld a,31
        call ask_line
        ret c
        ld a,2                  ; mark (1) or not (0) the files matching
        jr mk_all
mk_invert:
        ld a,3
mk_all:
        ld (mk_how),a
        ld bc,0
ma_loop:
        ld l,(iy+PS_COUNT)
        ld h,(iy+PS_COUNT+1)
        or a
        sbc hl,bc
        jr z,ma_end
        ld h,b
        ld l,c
        inc bc
        call pe_ptr
        ld a,(hl)
        and 1 << DF_UP | 1 << DF_VOL | 1 << DF_DIR
        jr nz,ma_loop           ; files only
        ld a,(mk_how)
        cp 3
        jr z,ma_flip
        push hl
        push bc
        ld de,6
        add hl,de
        ld de,mask
        call wild
        pop bc
        pop hl
        jr nz,ma_loop
        res DF_MARK,(hl)
        ld a,(mk_on)
        or a
        jr z,ma_loop
        set DF_MARK,(hl)
        jr ma_loop
ma_flip:
        ld a,(hl)
        xor 1 << DF_MARK
        ld (hl),a
        jr ma_loop
ma_end:
        call pn_stats
        call pn_rows
        jp pn_bottom

; wild: Z when the name HL matches the mask DE (* any characters, ? one; case and diacritics do not count)
wild:
        xor a
        ld (wd_star),a
wd_loop:
        ld a,(de)
        cp '*'
        jr nz,wd_char
        inc de
        ld (wd_mask),de
        ld (wd_name),hl
        ld a,1
        ld (wd_star),a
        jr wd_loop
wd_char:
        ld a,(hl)
        or a
        jr z,wd_end
        ld a,(de)
        or a
        jr z,wd_back
        cp '?'
        jr z,wd_next
        call fold
        ld c,a
        ld a,(hl)
        call fold
        cp c
        jr nz,wd_back
wd_next:
        inc hl
        inc de
        jr wd_loop
wd_back:                        ; no match here: the last * takes one more character
        ld a,(wd_star)
        or a
        jr z,wd_no
        ld hl,(wd_name)
        inc hl
        ld (wd_name),hl
        ld de,(wd_mask)
        jr wd_loop
wd_end:                         ; the name ended: the rest of the mask only *
        ld a,(de)
        cp '*'
        jr nz,wd_tail
        inc de
        jr wd_end
wd_tail:
        or a
        ret
wd_no:
        or 1
        ret

; ---- the selection: the marked entries, else the cursor's (not .., not a volume) ----
; sel_start: Out: sel_n how many (0 none), sel_one = 1 when only the cursor's
sel_start:
        ld hl,0
        ld (sel_i),hl
        ld l,(iy+PS_MARKS)
        ld h,(iy+PS_MARKS+1)
        ld (sel_n),hl
        xor a
        ld (sel_one),a
        ld a,h
        or l
        ret nz
        call pe_cur
        ret c
        ld a,(hl)
        and 1 << DF_UP | 1 << DF_VOL
        ret nz
        ld hl,1
        ld (sel_n),hl
        ld a,1
        ld (sel_one),a
        ret

; sel_next: HL = the next entry of the selection. CF = 1 none left
sel_next:
        ld a,(sel_one)
        or a
        jr z,sn_marks
        ld hl,(sel_i)
        ld a,h
        or l
        scf
        ret nz
        inc hl
        ld (sel_i),hl
        jp pe_cur
sn_marks:
        ld bc,(sel_i)
sn_loop:
        ld l,(iy+PS_COUNT)
        ld h,(iy+PS_COUNT+1)
        or a
        sbc hl,bc
        scf
        ret z
        ld h,b
        ld l,c
        inc bc
        call pe_ptr
        bit DF_MARK,(hl)
        jr z,sn_loop
        ld (sel_i),bc
        or a
        ret

; sel_paths: srcp = the active panel's directory / the name of the entry HL, dstp = the other one's. CF = 1 long
sel_paths:
        ld (sp_ent),hl
        ld de,6
        add hl,de
        ld b,h
        ld c,l
        push bc
        call pn_path
        ld de,srcp
        call mkpath
        pop bc
        ret c
        ld hl,(oth)
        ld de,PS_PATH
        add hl,de
        ld de,dstp
        jp mkpath

; sel_question: txt = TEXT HL + the name of the only entry, or "N entries", + TEXT2 DE
sel_question:
        push de
        ld de,txt
        call API_STRCPY
        ld a,(sel_one)
        or a
        jr z,sq_n
        push de
        call pe_cur             ; (DE changes)
        pop de
        ld bc,6
        add hl,bc
        call API_STRCPY
        jr sq_end
sq_n:
        ld hl,(sel_n)
        call API_DEC16
        ld hl,s_entries
        call API_STRCPY
sq_end:
        pop hl
        jp API_STRCPY

; same_dirs: Z when both panels show the same directory
same_dirs:
        call pn_path
        ex de,hl
        ld hl,(oth)
        ld bc,PS_PATH
        add hl,bc
        jp streq

; ---- F5: copy to the other panel ----
op_copy:
        ld a,(caps)
        and CAP_REV2
        ld hl,s_nocopy
        jp z,API_MSG
        call sel_start
        call sel_none
        ret c
        ld a,(sel_one)
        or a
        jr z,oc_many
        call pe_cur             ; one: its destination to edit
        call sel_paths
        ld hl,s_long
        jp c,API_MSG
        ld hl,s_copy_t
        ld de,s_copy_l
        ld bc,dstp
        ld a,PATHMAX
        call ask_line
        ret c
        ld a,(dstp)
        or a
        ret z
        jr oc_go
oc_many:
        call same_dirs
        ld hl,s_same_dir
        jp z,API_MSG
        ld hl,s_copy_q
        ld de,s_q_to
        call sel_question
        call q_other
        ret c
oc_go:
        call op_begin
        ld ix,pr_win
        call API_WIN_OPEN
        ld hl,0
        ld (sel_i),hl
oc_loop:
        call sel_next
        jr c,oc_end
        ld a,(sel_one)          ; one: its destination as edited
        or a
        jr nz,oc_one
        call sel_paths
        jr c,oc_long
        jr oc_check
oc_one:
        ld (sp_ent),hl
        ld de,6
        add hl,de
        ld b,h
        ld c,l
        call pn_path
        ld de,srcp
        call mkpath
        jr c,oc_long
oc_check:
        ld hl,srcp
        ld de,dstp
        call streq
        ld hl,s_same
        jr z,oc_msg
        ld hl,(sp_ent)
        bit DF_DIR,(hl)
        jr z,oc_file
        ld hl,srcp
        ld de,dstp
        call inside
        ld hl,s_into
        jr z,oc_msg
        call copy_tree
        jr oc_next
oc_file:
        call cf_want
        call copy_file
oc_next:
        ld a,(abort)
        or a
        jr z,oc_loop
oc_end:
        call API_WIN_CLOSE
        jp op_end
oc_long:
        ld hl,s_long
oc_msg:
        call API_MSG
        jr oc_end

; copy_tree: the directory srcp with all inside to dstp (made). abort = 1 on an error or ESC
copy_tree:
        ld a,UC_MKDIR           ; (it may exist)
        out (UC_CMD),a
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        ld hl,1                 ; the entries after ".."
        push hl
ct_load:
        ld hl,srcp
        call API_DIR_LOAD
        jr c,ct_noread
        ld (ct_n),hl
        ld (core_idx),de
ct_next:
        pop hl
        ld de,(ct_n)
        or a
        sbc hl,de
        add hl,de
        ret nc                  ; all done
        push hl
        call core_ent           ; HL = the core's entry HL
        pop de
        inc de
        push de
        push hl
        ld de,6
        add hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,srcp
        call padd
        pop bc
        jr c,ct_long2
        push de                 ; the end of srcp
        ld hl,dstp
        call padd
        jr c,ct_long1
        pop hl                  ; HL = srcp's end, DE = dstp's end
        ex (sp),hl              ; (sp) = srcp's end, HL = the entry
        push de
        bit DF_DIR,(hl)
        jr z,ct_file
        call copy_tree
        call ct_cut
        ld a,(abort)
        or a
        jr z,ct_load            ; the directory again (DIR_AREA used inside)
        pop hl
        ret
ct_file:
        call cf_want
        call copy_file
        call ct_cut
        ld a,(abort)
        or a
        jr z,ct_next
        pop hl
        ret
ct_long1:
        pop de                  ; srcp as it was
        xor a
        ld (de),a
ct_long2:
        pop hl
        pop hl
        ld hl,s_long
        call API_MSG
        jr ct_abort
ct_noread:
        pop hl
        ld hl,s_noread
        call API_MSG
ct_abort:
        ld a,1
        ld (abort),a
        ret

; ct_cut: srcp and dstp back (their ends on the stack under the return address: dstp's, then srcp's)
ct_cut:
        pop bc                  ; the return address
        pop hl
        ld (hl),0               ; dstp
        pop hl
        ld (hl),0               ; srcp
        push bc
        ret

; core_ent: HL = the core's entry number HL (after API_DIR_LOAD)
core_ent:
        add hl,hl
        ld de,(core_idx)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret

; copy_file: srcp to dstp (COPY 9Ah in the background, the progress window open). abort = 1 on ESC or an error
copy_file:
        call pr_show
        ld a,(ovw_all)
        or a
        jr nz,cf_go
        ld a,UC_STAT            ; the destination exists: overwrite? (ftp:: the card lists its directory in the
        out (UC_CMD),a          ; background)
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        rlca
        jr c,cf_go
        call ask_ovw
        cp 'N'
        jr z,cf_skip
        cp 'A'
        jr nz,cf_yes
        ld (ovw_all),a
cf_yes:
        cp 1Bh
        jr z,cf_abort
cf_go:
        ld a,UC_COPY
        out (UC_CMD),a
        ld hl,srcp
        call API_UC_SENDSTR
        ld hl,dstp
        call API_UC_SENDSTR
        xor a
        ld (pct),a
        call uc_sts
        rlca
        jr c,cf_failed
        ld a,(sts)
        and S_PROGRESS
        jr z,cf_done
cf_wait:
        call API_KEY            ; a frame; ESC cancels
        jr z,cf_poll
        jr c,cf_poll
        cp 1Bh
        jr z,cf_cancel
cf_poll:
        call uc_sts
        ld a,(sts)
        and S_PROGRESS
        jr z,cf_end
        ld a,(sts+2)
        ld hl,pct
        cp (hl)
        jr z,cf_wait
        ld (hl),a
        call pr_pct
        jr cf_wait
cf_cancel:
        ld a,UC_STORNO          ; the card stops and deletes the unfinished copy
        out (UC_CMD),a
        ld hl,s_cancelled
        call API_MSG
        jr cf_abort
cf_end:
        ld a,(sts)
        rlca
        jr c,cf_failed
cf_done:
        call size_check
        jr c,cf_abort
        ld hl,(n_done)
        inc hl
        ld (n_done),hl
        ret
cf_failed:
        ld hl,s_copy_err
        call err_msg
cf_abort:
        ld a,1
        ld (abort),a
        ret
cf_skip:                        ; N: not copied (a move keeps its source)
        ld (skipped),a
        ret

; cf_want: the size of the entry HL (its listing) as the size the copy must have (size_check)
cf_want:
        push hl
        inc hl
        ld de,cf_size
        ld bc,4
        ldir
        pop hl
        ret

; size_check: a copy from cloud: or ftp: (a download) and to ftp: (an upload) has the size of the source's listing,
; else it is deleted with a message, CF = 1 (the author 2026-11-25: a copy on a failing network "nemělo by to
; skončit v pohodě s blbě okopírovaným souborem"; the card checks the end of the download, not what the server or a
; proxy on the way gave). Size 0 listed: not checked. An upload whose size the server does not tell (STAT on ftp:
; failed, not with "no file": a listing too big, the network): unver = 1, CF = 0 (a move keeps its source)
size_check:
        ld hl,srcp              ; from the cloud or ftp:
        call on_net
        jr z,cc_net
        ld hl,dstp              ; to ftp:
        call on_ftp
        jr nz,cc_ok
cc_net:
        ld hl,cf_size
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        jr z,cc_ok
        ld a,UC_STAT            ; (ftp:: in the background, a fresh listing of its directory)
        out (UC_CMD),a
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        and 82h
        cp 02h
        jr z,cc_read
        ld a,(sts+2)            ; not there (FatFs: no file, no path) or not known (7: the network, the listing)
        cp 6
        jr z,cc_bad
        ld a,1
        ld (unver),a
        jr cc_ok
cc_read:
        ld hl,txt               ; FILINFO: +0 the size
        ld bc,55*256+UC_DATA
        inir
        ld hl,txt
        ld de,cf_size
        ld b,4
cc_cmp:
        ld a,(de)
        cp (hl)
        jr nz,cc_bad
        inc hl
        inc de
        djnz cc_cmp
cc_ok:
        or a
        ret
cc_bad:
        ld a,UC_UNLINK          ; the bad copy away (ftp:: in the background)
        out (UC_CMD),a
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        ld hl,dstp
        call last_name
        ld de,txt
        call API_STRCPY
        push de
        ld hl,dstp
        call on_ftp
        pop de
        ld hl,s_cloud_size
        jr nz,cc_text
        ld hl,s_put_size
cc_text:
        call API_STRCPY
        ld hl,txt
        call API_MSG
        scf
        ret

; on_net: Z when the path HL is on cloud: or ftp: (a volume of the network); on_ftp: on ftp:. Keep HL (not DE, B)
on_net:
        push hl
        ld de,s_cloud
        ld b,6
        call pfx_cmp
        pop hl
        ret z
on_ftp:
        push hl
        ld de,s_ftp
        ld b,4
        call pfx_cmp
        pop hl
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

; ask_ovw: "NAME exists. Overwrite it?" Out: A = 'Y' (also CR), 'N', 'A' all, 1Bh ESC
ask_ovw:
        ld hl,dstp
        call last_name
        ld de,txt
        call API_STRCPY
        ld hl,s_exists
        call API_STRCPY
        ld hl,txt
        ld de,s_ovw_foot
        call API_DLG_OPEN
        call API_CHOOSE         ; Y, N, A or 1Bh (Yes marked: the arrows, CR, a joystick)
ao_end:
        push af
        call API_WIN_CLOSE
        pop af
        ret

; the progress window: "Copying NAME", the progress bar with the percent (API_PBAR), ESC cancels
PR_W        equ 72
pr_win:
        defb 8, 0+(80-PR_W)/2, 8, PR_W
        defw s_prog_t, pr_draw
pr_draw:                        ; IX = the window
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_copying
        call API_PUTS
        ld hl,srcp
        call last_name
        ld b,PR_W-14
        call API_PUTSN
        ld de,5*256+1
        call API_WIN_GOTO
        ld hl,s_copy_foot
        call API_PUTS
        jr pr_pct
pr_show:                        ; a new file: its name, 0 %
        xor a
        ld (pct),a
        push ix
        ld ix,pr_win
        call pr_draw
        pop ix
        ret
pr_pct:
        push ix
        ld ix,pr_win
        ld de,3*256+0           ; the whole width (win_goto: inside the frame and its space), a free row around
        call API_WIN_GOTO
        ld a,(pct)
        ld b,PR_W-4
        call API_PBAR
        pop ix
        ret

; ---- F6: move or rename ----
op_move:
        call sel_start
        call sel_none
        ret c
        ld a,(sel_one)
        or a
        jr z,om_many
        call pe_cur
        call sel_paths
        ld hl,s_long
        jp c,API_MSG
        ld hl,s_move_t
        ld de,s_move_l
        ld bc,dstp
        ld a,PATHMAX
        call ask_line
        ret c
        ld a,(dstp)
        or a
        ret z
        call op_begin
        call pe_cur
        ld (sp_ent),hl
        call om_one
        jp op_end
om_many:
        call same_dirs
        ld hl,s_same_dir
        jp z,API_MSG
        ld hl,s_move_q
        ld de,s_q_to
        call sel_question
        call q_other
        ret c
        call op_begin
om_loop:
        call sel_next
        jp c,op_end
        call sel_paths
        ld hl,s_long
        jr c,om_msg
        call om_one
        ld a,(abort)
        or a
        jr z,om_loop
        jp op_end
om_msg:
        call API_MSG
        jp op_end

; om_one: RENAME srcp to dstp (the entry sp_ent); between the SD card and ftp: a copy and a delete (om_cross).
; abort = 1 on an error
om_one:
        ld hl,srcp
        ld de,dstp
        call streq
        ret z                   ; the same path: nothing to do
        ld hl,(sp_ent)
        bit DF_DIR,(hl)
        jr z,oo_vol
        ld hl,srcp
        ld de,dstp
        call inside
        ld hl,s_into
        jr z,oo_msg
oo_vol:
        ld hl,srcp              ; one on ftp:, the other on the SD card (cloud: is read-only: RENAME refuses it)
        call on_ftp
        ld c,0
        jr nz,oo_src
        inc c
oo_src:
        ld hl,dstp
        call on_ftp
        jr nz,oo_dst
        inc c
        inc c
oo_dst:
        ld a,c
        or a
        jr z,oo_go              ; neither (the SD card)
        cp 3
        jr z,oo_go              ; both: RENAME on one server
        ld hl,srcp
        ld de,s_cloud
        ld b,6
        call pfx_cmp
        jr z,oo_go
        ld hl,dstp
        ld de,s_cloud
        ld b,6
        call pfx_cmp
        jp nz,om_cross
oo_go:
        ld a,UC_RENAME
        out (UC_CMD),a
        ld hl,srcp
        call API_UC_SENDSTR
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        rlca
        ret nc
        ld hl,s_ren_err
        call err_msg
        jr oo_abort
oo_msg:
        call API_MSG
oo_abort:
        ld a,1
        ld (abort),a
        ret

; om_cross: the move between the SD card and ftp: (the author 2026-11-25: "F6 přesun bych naimplementoval"): a copy
; (the progress window), then the source deleted, only when everything was copied and has the right size (size_check:
; downloads and uploads); a skipped file (N to overwrite) or an unchecked size keeps the source with a message
om_cross:
        xor a
        ld (skipped),a
        ld (unver),a
        ld ix,pr_win
        call API_WIN_OPEN
        ld hl,(sp_ent)
        bit DF_DIR,(hl)
        jr nz,omc_dir
        call cf_want
        call copy_file
        jr omc_copied
omc_dir:
        call copy_tree
omc_copied:
        call API_WIN_CLOSE
        ld a,(abort)
        or a
        ret nz                  ; an error or ESC: the source stays (the message was shown)
        ld a,(skipped)
        or a
        ld hl,s_kept_skip
        jr nz,omc_kept
        ld a,(unver)
        or a
        ld hl,s_kept_unver
        jr nz,omc_kept
        ld hl,(sp_ent)
        bit DF_DIR,(hl)
        jp nz,del_tree
        jp unlink
omc_kept:
        push hl
        ld hl,srcp
        call last_name
        ld de,txt
        call API_STRCPY
        pop hl
        call API_STRCPY
        ld hl,txt
        jp API_MSG

; ---- F7: a new directory in the active panel ----
op_mkdir:
        xor a
        ld (txt),a              ; the name
        ld hl,s_mkdir_t
        ld de,s_mkdir_l
        ld bc,txt
        ld a,NAMEMAX
        call ask_line
        ret c
        ld a,(txt)
        or a
        ret z
        call pn_path
        ld de,dstp
        ld bc,txt
        call mkpath
        ld hl,s_long
        jp c,API_MSG
        ld a,UC_MKDIR
        out (UC_CMD),a
        ld hl,dstp
        call API_UC_SENDSTR
        call uc_wait
        rlca
        jr nc,mk_ok
        ld hl,s_mkdir_err
        call err_msg
        ret
mk_ok:
        call fm_reload_all
        ld hl,txt
        call pn_named
        jp fm_paint

; ---- F8: delete (directories with all inside) ----
op_delete:
        call sel_start
        call sel_none
        ret c
        ld hl,s_del_q
        ld de,s_q_end
        call sel_question
        ld hl,txt
        call API_YESNO
        ret c
        call op_begin
        ld hl,s_deleting
        ld de,0
        call API_DLG_OPEN
od_loop:
        call sel_next
        jr c,od_end
        call sel_paths
        jr c,od_long
        ld hl,(sp_ent)
        bit DF_DIR,(hl)
        jr z,od_file
        call del_tree
        jr od_next
od_file:
        call unlink
od_next:
        ld a,(abort)
        or a
        jr z,od_loop
od_end:
        call API_WIN_CLOSE
        jp op_end
od_long:
        ld hl,s_long
        call API_MSG
        jr od_end

; del_tree: the directory srcp with all inside deleted. abort = 1 on an error
del_tree:
        ld hl,srcp
        call API_DIR_LOAD
        jr c,dt_noread
        ld (ct_n),hl
        ld (core_idx),de
        ld de,2
        or a
        sbc hl,de
        jp c,unlink             ; only "..": empty, it goes now
        ld hl,1
        call core_ent
        bit DF_DIR,(hl)
        jr z,dt_files
        ld de,6                 ; a directory inside first (they are sorted first)
        add hl,de
        ld b,h
        ld c,l
        ld hl,srcp
        call padd
        jr c,dt_long
        push de
        call del_tree
        pop hl
        ld (hl),0
        ld a,(abort)
        or a
        ret nz
        jr del_tree             ; the directory again
dt_files:                       ; only files left: all of them
        ld hl,1
dt_floop:
        ld de,(ct_n)
        or a
        sbc hl,de
        add hl,de
        jr nc,del_tree          ; again: empty now
        push hl
        call core_ent
        ld de,6
        add hl,de
        ld b,h
        ld c,l
        ld hl,srcp
        call padd
        jr c,dt_long1
        push de
        call unlink
        pop hl
        ld (hl),0
        pop hl
        inc hl
        ld a,(abort)
        or a
        ret nz
        jr dt_floop
dt_long1:
        pop hl
dt_long:
        ld hl,s_long
        call API_MSG
        jr dt_abort
dt_noread:
        ld hl,s_noread
        call API_MSG
dt_abort:
        ld a,1
        ld (abort),a
        ret

; unlink: delete srcp (a file or an empty directory). abort = 1 on an error
unlink:
        ld a,UC_UNLINK
        out (UC_CMD),a
        ld hl,srcp
        call API_UC_SENDSTR
        call uc_wait
        rlca
        ret nc
        ld hl,s_del_err
        call err_msg
        ld a,1
        ld (abort),a
        ret

; ---- the operations around ----
; sel_none: CF = 1 (with a message) when nothing is selected
sel_none:
        ld hl,(sel_n)
        ld a,h
        or l
        ret nz
        ld hl,s_noentry
        call API_MSG
        scf
        ret

; q_other: "TEXT DIR?" (txt + the other panel's directory + "?"). CF = 1 no
q_other:
        ld hl,txt               ; past the text so far
        call pend
        ex de,hl
        ld hl,(oth)
        ld bc,PS_PATH
        add hl,bc
        call API_STRCPY
        ld a,'?'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,txt
        jp API_YESNO

op_begin:
        xor a
        ld (abort),a
        ld (ovw_all),a
        ld hl,0
        ld (n_done),hl
        ret

; op_end: both panels read again (the marks go), all drawn
op_end:
        call fm_reload_all
        jp fm_paint

; fm_reload: ALPHA+R: both panels read again
fm_reload:
        call fm_reload_all
        jp fm_paint
fm_reload_all:
        push iy
        ld iy,panel0
        call pn_reload
        ld iy,panel1
        call pn_reload
        pop iy
        ret

; uc_sts: STSR and the 4 status bytes to sts. Out: A = byte 0
uc_sts:
        ld a,UC_STSR
        out (UC_CMD),a
        ld hl,sts
        ld bc,4*256+UC_CMD
        inir
        ld a,(sts)
        ret

; uc_wait: the status of the last command (A = its byte 0, as uc_sts); MKDIR, UNLINK, RENAME on ftp: run in the
; card's background (S_PROGRESS): wait for their end (the card ends them in 10 s at most)
uc_wait:
        call uc_sts
        and S_PROGRESS
        jr z,uw_end
        call API_FRAME
        jr uc_wait
uw_end:
        ld a,(sts)
        ret

; err_msg: the message HL and "(error E, FatFs F)" from the status
err_msg:
        ld de,txt
        call API_STRCPY
        ld hl,s_err_code
        call API_STRCPY
        ld a,(sts+2)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_err_fat
        call API_STRCPY
        ld a,(sts+3)
        ld l,a
        ld h,0
        call API_DEC16
        ld a,')'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,txt
        jp API_MSG

; ask_line: a window with the title HL, the label DE and an input line for the string BC (room A).
; Out: CF = 1 ESC
ask_line:
        ld (al_label),de
        ld (al_value),bc
        ld (al_room),a
        push ix
        ld ix,al_win
        ld (ix+W_TITLE),l
        ld (ix+W_TITLE+1),h
        call API_WIN_OPEN
        ld a,(ix+W_ROW)         ; the input line under the label (win_goto: row + 1, column + 2)
        add a,3
        ld d,a
        ld a,(ix+W_COL)
        add a,3
        ld e,a
        ld hl,(al_value)
        ld a,(al_room)
        ld b,a
        ld c,AL_W-6
        call API_INPUT
        push af
        call API_WIN_CLOSE
        pop af
        pop ix
        ret

AL_W        equ 72
al_win:
        defb 9, 0+(80-AL_W)/2, 6, AL_W  ; row, column, height, width
        defw 0, al_draw
al_draw:                        ; the label (IX = the window)
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,(al_label)
        jp API_PUTS

; ---- the paths ----
; mkpath: DE = the buffer <- the directory HL + "/" + the name BC (no second '/' after "/" or "cloud:/").
; Out: CF = 1 too long
mkpath:
        ld (pj_buf),de
        push bc
        call API_STRCPY         ; DE on the 00h
        pop hl
pj_add:                         ; DE = the 00h of the path at pj_buf, HL = the name
        dec de
        ld a,(de)
        inc de
        cp '/'
        jr z,pj_name
        ld a,'/'
        ld (de),a
        inc de
pj_name:
        call API_STRLEN         ; B = the name's length
        push hl
        ex de,hl
        push hl
        ld de,(pj_buf)
        or a
        sbc hl,de               ; L = the length so far
        ld a,l
        add a,b
        pop de
        pop hl
        jr c,pj_long
        cp PATHMAX
        jr nc,pj_long
        call API_STRCPY
        or a
        ret
pj_long:
        xor a
        ld (de),a
        scf
        ret

; padd: the name BC added to the path buffer HL ("/" + it). Out: DE = its end before (ld (de),0 cuts it again),
; CF = 1 too long
padd:
        ld (pj_buf),hl
        push bc
        call pend
        ex de,hl
        pop hl
        push de
        call pj_add
        pop de
        ret

; pend: HL = the 00h of the string HL. Keeps BC, DE
pend:
        push bc
        call API_STRLEN
        ld a,b
        pop bc
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; last_name: HL = the part of the path HL after its last '/'
last_name:
        ld d,h
        ld e,l
ln_scan:
        ld a,(hl)
        or a
        jr z,ln_end
        inc hl
        cp '/'
        jr nz,ln_scan
        ld d,h
        ld e,l
        jr ln_scan
ln_end:
        ex de,hl
        ret

; inside: Z when the path DE is HL itself or under it (HL + "/...")
inside:
        ld a,(hl)
        or a
        jr z,in_end
        ex de,hl
        cp (hl)
        ex de,hl
        ret nz
        inc hl
        inc de
        jr inside
in_end:
        ld a,(de)
        or a
        ret z
        cp '/'
        ret

; streq: Z when the strings HL and DE are equal
streq:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr streq

; ---- fm.cfg, for the next time (also back from F3, F4): the other panel's directory; then the active panel's
;      side (L, R) and the other panel's cursor and first entry shown, 4 hex digits each ("R00120000") ----
; cfg_load: txt = the directory ("/" without fm.cfg), cf_side, cf_cur, cf_top
cfg_load:
        ld a,'L'
        ld (cf_side),a
        ld hl,0
        ld (cf_cur),hl
        ld (cf_top),hl
        xor a
        ld (txt),a
        ld hl,s_cfg
        ld a,FA_READ
        call API_FOPEN
        jr c,cl_root
        ld hl,txt
        ld bc,300
        call API_FREAD
        call API_FCLOSE
        ld hl,txt
cl_cut:
        ld a,(hl)
        cp 20h
        jr c,cl_end
        inc hl
        jr cl_cut
cl_end:
        ld (hl),0
        inc hl
        ld a,(hl)
        cp 0Ah
        jr nz,cl_side
        inc hl
cl_side:
        ld a,(hl)
        cp 'R'
        jr z,cl_set
        cp 'L'
        jr nz,cl_root
cl_set:
        ld (cf_side),a
        inc hl
        call hex4
        ld (cf_cur),de
        call hex4
        ld (cf_top),de
cl_root:
        ld a,(txt)
        or a
        ret nz
        ld hl,txt
        ld (hl),'/'
        inc hl
        ld (hl),0
        ret

; hex4: DE = 4 hex digits (upper case) at HL, HL past them; 0 when they are not
hex4:
        ld de,0
        ld b,4
hx_loop:
        ld a,(hl)
        sub '0'
        jr c,hx_bad
        cp 10
        jr c,hx_dig
        sub 'A'-'0'-10
        cp 10
        jr c,hx_bad
        cp 16
        jr nc,hx_bad
hx_dig:
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        or l
        ld l,a
        ex de,hl
        inc hl
        djnz hx_loop
        ret
hx_bad:
        ld de,0
        ret

cfg_save:
        ld hl,(oth)
        ld de,PS_PATH
        add hl,de
        ld de,txt
        call API_STRCPY
        ld a,0Dh
        ld (de),a
        inc de
        push de
        ld hl,(act)
        ld de,panel1
        ld a,'L'
        or a
        sbc hl,de
        pop de
        jr nz,cs_side
        ld a,'R'
cs_side:
        ld (de),a
        inc de
        push iy
        ld iy,(oth)
        ld a,(iy+PS_CUR+1)
        call API_HEX2
        ld a,(iy+PS_CUR)
        call API_HEX2
        ld a,(iy+PS_TOP+1)
        call API_HEX2
        ld a,(iy+PS_TOP)
        call API_HEX2
        pop iy
        ld a,0Dh
        ld (de),a
        inc de
        ex de,hl
        ld de,txt
        or a
        sbc hl,de
        push hl
        ld hl,s_cfg
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        pop bc
        ret c                   ; (no card: nothing to say)
        ld hl,txt
        call API_FWRITE
        push af
        call API_FCLOSE
        pop bc
        jr c,cs_err
        bit 0,c
        ret z
cs_err:                         ; (the card full: fw 0.34 reports it)
        ld hl,s_cfg_err
        jp API_MSG

; ---- texts ----
s_head:
        defb ' File manager', 0
s_keys:
        defb ' F3 View  F4 Edit  F5 Copy  F6 Move  F7 MkDir  F8 Del  INST Mark  TAB  ? Help', 0
s_help:
        defb 'TAB                the other panel', 0Dh
        defb 'F3, F4             view, edit the file (SHIFT+V, E), then back here', 0Dh
        defb 'CR                 open a directory; on a file: the browser does CR on it', 0Dh
        defb 'BREAK, ESC         the parent directory; in the root back to the browser', 0Dh
        defb 'F10                back to the browser, in this panel', 27h, 's directory', 0Dh
        defb 'INST               mark the entry', 0Dh
        defb '+  -  *            mark, unmark the files of a mask; turn the marks', 0Dh
        defb 'Letters, digits    the next name starting so', 0Dh
        defb 'F5  (SHIFT+C)      copy to the other panel (directories with all inside)', 0Dh
        defb 'F6  (SHIFT+M)      move to the other panel or rename', 0Dh
        defb 'F7  (SHIFT+N)      new directory', 0Dh
        defb 'F8  (SHIFT+D)      delete (directories with all inside)', 0Dh
        defb 'SHIFT+R            read both panels again', 0Dh, 0Dh
        defb 'F6 to F8 and F10 are SHIFT+F1 to SHIFT+F3 and SHIFT+F5;', 0Dh
        defb 'ALPHA+letter does what SHIFT+letter does.', 0
s_up:
        defb '      <UP>', 0
s_dir:
        defb '     <DIR>', 0
s_vol:
        defb '     <VOL>', 0
s_marked:
        defb ' marked, ', 0
s_bytes:
        defb ' bytes', 0
s_dirs:
        defb ' dirs, ', 0
s_files:
        defb ' files', 0
s_more:
        defb ', more', 0
s_find:
        defb 'Find: ', 0
s_empty:
        defb '(empty)', 0
s_entries:
        defb ' entries', 0
s_q_to:
        defb ' to', 0Dh, 0
s_q_end:
        defb '?', 0
s_copy_t:
        defb 'Copy', 0
s_copy_l:
        defb 'Copy to (CR copies, ESC back):', 0
s_copy_q:
        defb 'Copy ', 0
s_prog_t:
        defb 'Copy', 0
s_copying:
        defb 'Copying ', 0
s_copy_foot:
        defb 'ESC cancels', 0
s_move_t:
        defb 'Move or rename', 0
s_move_l:
        defb 'New path (CR moves, ESC back):', 0
s_move_q:
        defb 'Move ', 0
s_mkdir_t:
        defb 'New directory', 0
s_mkdir_l:
        defb 'Name of the new directory (CR makes it, ESC back):', 0
s_mark_t:
        defb 'Mark', 0
s_unmark_t:
        defb 'Unmark', 0
s_mask_l:
        defb 'Files of the mask (* any characters, ? one):', 0
s_del_q:
        defb 'Delete ', 0
s_deleting:
        defb 'Deleting ...', 0
s_exists:
        defb ' exists. Overwrite it?', 0
s_ovw_foot:
        defb '[Y]es  [N]o  [A]ll  ESC cancel', 0
s_noentry:
        defb 'Select a file or a directory (INST marks more).', 0
s_nocopy:
        defb 'Copying needs a card with the UC API rev 2', 0Dh
        defb '(Unicard firmware 0.28 or newer).', 0
s_same_dir:
        defb 'The other panel shows the same directory.', 0
s_same:
        defb 'The copy must have another path.', 0
s_into:
        defb 'A directory cannot go into itself.', 0
s_long:
        defb 'The path is too long.', 0
s_noread:
        defb 'Cannot read the directory.', 0
s_cancelled:
        defb 'Copying cancelled.', 0
s_copy_err:
        defb 'Copying failed ', 0
s_cloud:
        defb 'cloud:'
s_ftp:
        defb 'ftp:'
s_cloud_size:
        defb ': a broken download (not the listed size). Deleted.', 0
s_put_size:
        defb ': a broken upload (another size on the server). Deleted there.', 0
s_kept_skip:
        defb ': not all copied, it stays here.', 0
s_kept_unver:
        defb ': the server did not tell the size of the copy,', 0Dh
        defb 'it stays here.', 0
s_ren_err:
        defb 'Cannot move it ', 0
s_del_err:
        defb 'Cannot delete it ', 0
s_mkdir_err:
        defb 'Cannot make the directory ', 0
s_err_code:
        defb '(error ', 0
s_err_fat:
        defb ', FatFs ', 0
s_cfg:
        defb '/unicard/umgr/fm.cfg', 0
s_cfg_err:
        defb 'Cannot save /unicard/umgr/fm.cfg.', 0

; ---- variables ----
act:        defw panel0
oth:        defw panel1
curp:       defw 0
brcurp:     defw 0
foldp:      defw 0
framep:     defw 0
modcrp:     defw 0
caps:       defb 0
quit:       defb 0
qcr:        defb 0
fr_end:     defb 0
cf_side:    defb 0
cf_cur:     defw 0
cf_top:     defw 0
st_mb:      defs 4
fl_src:     defw 0
fl_n:       defw 0
fl_idx:     defw 0
fl_dat:     defw 0
st_d:       defw 0
st_f:       defw 0
st_m:       defw 0
nm_name:    defw 0
pr_r:       defb 0
pr_i:       defw 0
et_flags:   defb 0
find_len:   defb 0
find_t:     defw 0
ff_left:    defw 0
mk_on:      defb 0
mk_how:     defb 0
wd_star:    defb 0
wd_mask:    defw 0
wd_name:    defw 0
sel_i:      defw 0
sel_n:      defw 0
sel_one:    defb 0
sp_ent:     defw 0
abort:      defb 0
ovw_all:    defb 0
n_done:     defw 0
ct_n:       defw 0
core_idx:   defw 0
pct:        defb 0
sts:        defs 4
cf_size:    defs 4              ; the size a copy must have (size_check)
skipped:    defb 0              ; om_cross: a file not copied (N)
unver:      defb 0              ; om_cross: the size of an upload not checked
al_label:   defw 0
al_value:   defw 0
al_room:    defb 0
pj_buf:     defw 0

mod_end:
