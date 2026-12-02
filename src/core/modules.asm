; Modules (docs/moduly.md): files /unicard/umgr/*.umx, loaded one at a time into the slot C000h-FFFFh.
;
; Header (64 bytes at C000h, src/inc/umx.inc):
;   +00 'UMX', +03 ABI, +04 flags (MF_*), +05 menu (0 File, 1 Disk, 2 Tools, 3 Setup, 4 Help, FFh none),
;   +06 hotkey (upper case letter, 0 = none), +07 0, +08 size of the file, +0A run entry, +0C file entry (0 = none),
;   +0E capabilities needed (CAP_*), +10 title (24 bytes), +28 file extensions (4 x 3 characters, 00h = unused; a
;   2-character one ends with 00h), +34 the F-key of a direct action (3, 4, 6-10; 0 none), +35 its label (7 bytes)
; At start the core reads only the headers (mod_scan) into the module table; a module is loaded when it is used.
; A module is called with HL = full path of the selected entry (pathbuf), A = its type (FT_*), B = its flags.
; A module may hand the entry to another one (CI_NEXT, next_mod): after it returns the core loads that one and calls
; its file entry with the same pathbuf (the viewers: V, TAB text / hex), the browser only after the last one.

MH_ABI      equ 3               ; header offsets
MH_FLAGS    equ 4
MH_MENU     equ 5
MH_KEY      equ 6
MH_SIZE     equ 8
MH_RUN      equ 0Ah
MH_FILE     equ 0Ch
MH_CAPS     equ 0Eh
MH_TITLE    equ 10h
MH_EXTS     equ 28h
MH_FKEY     equ 34h
MH_FKLBL    equ 35h
MH_LEN      equ 40h
MF_DIRAREA  equ 01h             ; flag: uses DIR_AREA (the core reads the directory again afterwards)
MF_FILE     equ 02h             ; flag: opens files of its extensions (CR in the browser)
MF_VIEW     equ 04h             ; flag: a viewer of its extensions (the module view hands their files to it)
MF_START    equ 08h             ; flag: its start entry (MH_START) is called at the start of the manager
MH_START    equ 3Ch             ; the start entry (word; MF_START)
FK_LBL      equ 7               ; bytes of a label of fk_lbl
VA_TEXT     equ 1               ; next_arg, the argument of a viewer (src/inc/umx.inc): as text
VA_HEX      equ 2               ;   as hex
VA_OPEN     equ 80h             ;   CR in the browser

MOD_MAX     equ 24
MOD_REC     equ 52              ; table record:
MR_NAME     equ 0               ;   file name "NAME.UMX" + 00h (13)
MR_FLAGS    equ 13
MR_MENU     equ 14
MR_KEY      equ 15
MR_TITLE    equ 16              ;   title, at most 20 characters + 00h (21)
MR_EXTS     equ 37              ;   extensions (12)
MOD_NAMEMAX equ 12
MOD_TITLEMAX equ 20

; mod_rec: HL = record A of the module table. Keeps BC
mod_rec:
        push bc
        ld l,a
        ld h,0
        ld b,h
        ld c,l
        add hl,hl               ; 2
        add hl,hl               ; 4
        push hl
        add hl,hl               ; 8
        add hl,hl               ; 16
        push hl
        add hl,hl               ; 32
        pop bc
        add hl,bc               ; 48
        pop bc
        add hl,bc               ; 52
        ld bc,mod_table
        add hl,bc
        pop bc
        ret

; mod_path: modpath = "/unicard/umgr/" + the name HL (00h-ended)
mod_path:
        push hl
        ld hl,s_mod_dir
        ld de,modpath
        call str_copy
        ld a,'/'
        ld (de),a
        inc de
        pop hl
        jp str_copy

; ---- mod_find_key: module with the hotkey A (upper case). Out: CF = 0 and A = module; CF = 1 none ----
mod_find_key:
        ld c,a
        ld a,(mod_count)
        or a
        scf
        ret z
        ld b,a
        xor a
mfk_loop:
        push af
        call mod_rec
        ld de,MR_KEY
        add hl,de
        ld a,(hl)
        cp c
        jr z,mfk_found
        pop af
        inc a
        djnz mfk_loop
        scf
        ret
mfk_found:
        pop af
        or a
        ret

; ---- mod_find_ext: module opening files with the extension of the selected entry. Out: CF = 0, A = module;
;      CF = 1 none (also for an empty list). mod_find_ext_from: the first one from module A on ----
mod_find_ext:
        xor a
mod_find_ext_from:
        push af
        ld hl,(dir_count)
        ld a,h
        or l
        jr z,mfe_none
        ld hl,(br_cur)          ; the extension (2 or 3 characters after the last '.') in upper case -> mod_ext
        call dir_entry
        ld de,5
        add hl,de
        ld b,(hl)               ; the name's length
        inc hl
        call ext_find
        jr c,mfe_none
        ld de,mod_ext
        call ext_up
        ld a,(mod_count)
        ld c,a
        pop af
mfe_mod:
        cp c
        ccf
        ret c                   ; past the last module: none
        push af
        push bc
        call mod_rec
        ld de,MR_FLAGS
        add hl,de
        bit 1,(hl)              ; MF_FILE
        jr z,mfe_next
        ld de,MR_EXTS-MR_FLAGS
        add hl,de
        ld b,4
mfe_ext:
        push hl
        ld de,mod_ext
        ld a,(de)
        cp (hl)
        jr nz,mfe_ext_no
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,mfe_ext_no
        inc hl
        inc de
        ld a,(de)
        cp (hl)
        jr nz,mfe_ext_no
        pop hl
        pop bc
        pop af
        or a
        ret
mfe_ext_no:
        pop hl
        inc hl
        inc hl
        inc hl
        djnz mfe_ext
mfe_next:
        pop bc
        pop af
        inc a
        jr mfe_mod
mfe_none:
        pop af
        scf
        ret

; ---- mod_run: load module A and call its run entry (mod_open_file: its file entry). next_arg: the argument for a
;      viewer (VA_*, the caller sets it; 0 after every run) ----
mod_open_file:
        ld c,MH_FILE
        jr mr_go
mod_run:
        ld c,MH_RUN
mr_go:
        call mod_load
        ret c
        call mod_select         ; pathbuf, A = type, B = flags of the selected entry
        ld (mod_ftype),a
        ld a,b
        ld (mod_fflags),a
        xor a
        ld (mod_dirty),a
        ld (bar_shift),a        ; (the menu line F1-F5 again when the browser comes back)
        ld (bar_cnt),a
mr_call:                        ; (a module the entry was handed to: the same pathbuf, type and flags)
        ld a,(MOD_SLOT+MH_FLAGS) ; a module using DIR_AREA: a blank screen below its windows until it sets its
        and MF_DIRAREA          ; own repaint (API_BASE); others keep the browser below their dialogs
        jr z,mr_base
        ld (mod_dirty),a
        ld hl,mod_blank
        ld (ui_base),hl
mr_base:
        ld hl,0
        ld (ui_idle),hl
        ld (scr_fontp),hl       ; (the core's font)
        xor a
        ld (br_delay),a
        ld (mod_cr),a
        ld (next_mod),a
        ld a,(mod_fflags)
        ld b,a
        ld a,(mod_ftype)
        ld hl,pathbuf
mod_call:
        call 0                  ; (patched: the module's entry)
        ld a,(next_mod)         ; the module handed the entry on (CI_NEXT): that one's file entry now
        or a
        jr z,mr_done
        dec a
        ld c,MH_FILE
        call mod_load
        jr nc,mr_call
mr_done:
        ld hl,0                 ; the core's font again (a module may leave its own)
        ld (scr_fontp),hl
        call mnt_read           ; the images of row 1 again (the module mounts mounts and ejects)
        xor a                   ; (the editor typed text)
        ld (kbd_text),a
        ld (next_arg),a
        ld a,(mod_dirty)
        or a
        jr z,mr_back
        ld hl,(br_cur)          ; the directory again, the cursor where it was
        push hl
        call br_load
        pop hl
        call br_move_quiet
        ld a,(mod_ret)          ; a module run for another (the file manager's F3): back to that one
        or a
        jr nz,mr_return
        ld a,(mod_cr)
        or a
        jp z,br_resume          ; back in the browser: all drawn again
        dec a
        jr nz,mr_chain
        call br_resume
        jp br_enter             ; (the file manager: CR on a file)
mr_chain:                       ; mod_cr = a module's key: that one on the entry, then this one again
        ld a,(mod_cur)
        inc a
        ld (mod_ret),a
        ld a,(mod_cr)
        call mod_find_key
        jp nc,mod_run
        xor a
        ld (mod_ret),a
        jp br_resume
mr_return:
        dec a
        push af
        xor a
        ld (mod_ret),a
        pop af
        jp mod_run
mr_back:
        ld a,(mod_ret)          ; (as above, after a module without MF_DIRAREA)
        or a
        jr nz,mr_return
        ld hl,(ui_base)         ; the browser stayed under the module's windows (it set no screen of its own and
        ld de,br_repaint        ; closed them all): it is on the screen, only its keys again
        or a
        sbc hl,de
        jp nz,br_resume
        ld a,(win_cnt)
        or a
        jp nz,br_resume
        call mnt_draw           ; (row 1 may have changed)
        jp br_handlers

; mod_load: module A into the slot, mod_call patched to the entry C (MH_RUN, MH_FILE). Out: CF = 1 not loaded or
; no such entry (an error shown; the module to go back to forgotten)
mod_load:
        ld (mod_cur),a
        ld a,c
        ld (mod_entry),a
        ld a,(mod_cur)
        call mod_rec
        call mod_path
        ld hl,modpath
        ld a,FA_READ
        call api_file_open
        jr c,mr_err
        ld hl,MOD_SLOT
        ld bc,MH_LEN
        call api_file_read
        ld hl,(MOD_SLOT+MH_SIZE)
        ld bc,MH_LEN
        or a
        sbc hl,bc
        jr c,mr_err_close       ; smaller than its header
        ld b,h
        ld c,l
        ld hl,MOD_SLOT+MH_LEN
        call api_file_read
        call api_file_close
        ld a,(MOD_SLOT)
        cp 'U'
        jr nz,mr_err
        ld a,(mod_entry)        ; the entry
        ld l,a
        ld h,high MOD_SLOT
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or h
        jr z,mr_none            ; no such entry
        ld (mod_call+1),hl
        ld hl,(ui_base)         ; the base screen of the module before (a hand-over CI_NEXT, a return mod_ret)
        ld a,h                  ; went with it: a blank one until this one sets its own (else a window, e.g. of a
        cp high MOD_SLOT        ; download from ftp:, repainted the base by a jump into this module, 2026-11-25)
        jr c,ml_ok
        ld hl,mod_blank
        ld (ui_base),hl
ml_ok:
        or a
        ret
mr_err_close:
        call api_file_close
mr_err:
        ld hl,s_mod_err
        call dlg_msg
mr_none:
        xor a                   ; no module to go back to
        ld (mod_ret),a
        ld (next_arg),a
        scf
        ret

; mod_select: pathbuf = full path of the selected entry (cur_path for ".." or an empty list). Out: A = type, B = flags
mod_select:
        ld hl,(dir_count)
        ld a,h
        or l
        jr z,msel_dir
        ld hl,(br_cur)
        call dir_entry
        ld a,(hl)
        bit DF_UP,a
        jr nz,msel_dir
        push af
        ld de,6
        add hl,de
        call br_full_path
        pop bc                  ; B = flags
        jr c,msel_dir
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        ret
msel_dir:
        ld hl,cur_path
        ld de,pathbuf
        call str_copy
        xor a
        ld b,1 << DF_DIR
        ret

; mod_blank: repaint of a module's screen before it sets its own: a blank screen
mod_blank:
        jp scr_cls

s_mod_dir:
        defb '/unicard/umgr', 0
s_mod_err:
        defb 'Cannot load the module.', 0
