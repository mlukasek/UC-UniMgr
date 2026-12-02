; Module MOUNTS: the panel of the mounted images (ALPHA+U, Disk menu): the 8 units and their images ("[A] Floppy A
; path", the letter reverse), a unit's letter ejects it, ESC or CR closes. Out of the core since 2026-11-13. Its file entry is CR on an image in the
; browser: the question (a floppy: the drive; the RAM disk: also read-only), MOUNT, the panel (from the core
; since 2026-11-15). And it runs an application of the menu F2 Apps (the core sets CI_APP, the author 2026-11-15):
; its steps in /unicard/umgr/apps.cfg after its line [title], one a line, in their order:
;   A: path, B:, C:, D:   a floppy image into that drive; "-" instead of the path ejects the drive
;   RAM: path             the RAM disk (read and write); RAM-RO: read-only (the image's attribute, CHMOD)
;   QD: path, EMM:, SASI: the Quick disk, the EMM, the SASI disk
;   RUN: path             the program (MZF ...) as CR in the browser but without asking (API_RUN); RUN-J: with the
;                         Japanese character set. The last step: it does not come back
;   REBOOT                the computer reset at once (no panel, no question; the author 2026-11-15: after mounting a
;                         floppy the IPL boots it). The last step
; Empty lines and lines starting with ';' or '#' are skipped. Without RUN the panel shows the units afterwards. An
; unknown step or a failed mount: a message, the rest is not done.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; Units: 0-3 floppy A-D (DSK), 4 RAM disk (MZR), 5 Quick disk (MZQ), 6 EMM (MZE), 7 SASI (HDF, MZS). The card keeps
; the mounted path in /unicard/<unit>.cfg. The panel reads all of them by MOUNTS 98h on a card with the UC API rev 2,
; else these files one by one (fw 0.26). Ejecting on fw 0.26 reports an error even when it works (docs/api.md), so
; the result is checked by reading the paths again.

        include "umx.inc"

UNITS       equ 8
PATHMAX     equ 98              ; the card keeps at most 98 characters
QD_PATHMAX  equ 31              ; fw 0.26 overflows its stack with a longer QD path (docs/api.md)
PATHS       equ 6000h           ; UNITS x 100 bytes: the paths shown (work area)
APPS        equ 7000h           ; apps.cfg (work area; API_RUN reads the program's header to 7000h after taking
APPS_MAX    equ 0F00h           ; its path)
K_RUN       equ 40h             ; step codes (kw_tab): 0-7 the unit, 80h + 4 the RAM disk read-only, K_RUN + 0 / 2,
K_REBOOT    equ 20h             ; REBOOT
MNT_W       equ 66              ; the panel's width
SHOW        equ MNT_W-20        ; characters of a path shown

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_DISK, 'U', 0
        defw mod_end-MOD_BASE
        defw mp_run, mp_file
        defw 0
        defb 'Mounted images'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 9, 'Mount', 0      ; F9 (SHIFT+F4; F7 has fav since 2026-11-25)
        defs MOD_BASE+MH_LEN-$

; ---- mp_run: the units, their images; a unit's key ejects it ----
mp_run:
        call get_rev2
        call API_INFO           ; an application of F2 Apps (CI_APP: its number + 1)?
        ld de,CI_APP
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        ld (hl),0
        or a
        jp nz,app_run
mp_panel:
        call read_all
        call ram_ro
        ld ix,win
        call API_WIN_OPEN
mp_key:
        call API_GETKEY
        jr nc,mp_char
        sub K_ALT               ; SHIFT+letter: the letter
        jr c,mp_key
        cp 26
        jr nc,mp_key
        add a,'A'
mp_char:
        cp 1Bh
        jp z,API_WIN_CLOSE
        cp 0Dh
        jp z,API_WIN_CLOSE
        and 0DFh
        ld hl,keys
        ld b,UNITS
mp_find:
        cp (hl)
        jr z,mp_eject
        inc hl
        djnz mp_find
        jr mp_key
mp_eject:
        ld a,UNITS
        sub b                   ; the unit
        ld c,a
        call eject
        call read_all
        call ram_ro
        ld ix,win
        call draw               ; the lines again (the frame stays)
        jr mp_key

; eject: MOUNT unit C with an empty path (fw 0.26 reports an error even when it ejected: the cfg file decides)
eject:
        ld a,UC_MOUNT
        out (UC_CMD),a
        ld a,c
        out (UC_DATA),a
        ld a,0Dh
        out (UC_DATA),a
        call uc_sts
        ld a,UC_STORNO
        out (UC_CMD),a
        ret

; get_rev2: rev2 = CAP_REV2 of the card (MOUNTS, the whole QD path)
get_rev2:
        call API_INFO
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ld (rev2),a
        ret

; ---- mp_file: CR on an image (HL = its path, A = its type FT_*): ask, mount, the panel ----
mp_file:
        ld (path),hl
        ld c,a
        call API_INFO           ; handed on with another file (newimg: the new image): its type from the argument
        ld de,CI_NEXT           ; (CI_NEXT: the address of the module + 1 and the argument)
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        inc hl
        ld a,(hl)
        sub VA_TYPE
        cp VA_OPEN-VA_TYPE
        jr nc,mf_type
        ld c,a
mf_type:
        call get_rev2
        ld hl,type_unit
mf_find:
        ld a,(hl)
        or a
        jr z,mf_long            ; not an image: its path was too long for the core (FT_OTHER)
        inc hl
        cp c
        ld a,(hl)
        inc hl
        jr nz,mf_find
        ld (unit),a
        inc a
        jr z,mf_dsk             ; a floppy: which drive
        dec a
        call qd_long
        jr nc,mf_ask
        jp API_MSG
mf_long:
        ld hl,s_long
        jp API_MSG
mf_ask:                         ; "Mount NAME as RAM disk?"
        call txt_name
        ld hl,s_as
        call API_STRCPY
        ld a,(unit)
        call unit_name
        call API_STRCPY
        ld a,'?'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,txt
        ld a,(unit)
        cp 4
        jr z,mf_ram
        call API_YESNO
        ret c
        jr mf_mount
mf_ram:                         ; the RAM disk also read-only: the image's FAT attribute (CHMOD), the card then
        ld de,s_yrn             ; opens it read only and ignores the writes (the author 2026-11-13)
        call API_DLG_OPEN
        call API_CHOOSE         ; (Yes marked: the arrows, CR, a joystick)
        ld c,0
        cp 'Y'
        jr z,mfr_go
        inc c
        cp 'R'
        jr z,mfr_go
        jp API_WIN_CLOSE        ; (N, ESC)
mfr_go:
        push bc
        call API_WIN_CLOSE
        pop bc
        call chmod_ro
        jr mf_mount
mf_dsk:                         ; "Mount NAME to the floppy drive:"
        call txt_name
        ld hl,s_drive
        call API_STRCPY
        ld hl,txt
        ld de,s_abcd
        call API_DLG_OPEN
        call API_CHOOSE         ; A-D or 1Bh (A marked: the arrows, CR, a joystick)
        cp 1Bh
        jp z,API_WIN_CLOSE
        sub 'A'
        ld (unit),a
        call API_WIN_CLOSE
mf_mount:
        ld a,(unit)
        ld hl,(path)
        call API_MOUNT
        jp nc,mp_panel          ; done: all the units
        ld hl,s_fail
        jp API_MSG

; qd_long: CF = 1 (and HL = the message) when unit A is the QD, the card has fw 0.26 and the path is over
; QD_PATHMAX: fw 0.26 overflows its stack with it (docs/api.md)
qd_long:
        cp 5
        jr nz,ql_ok
        ld a,(rev2)
        or a
        jr nz,ql_ok
        ld hl,(path)
        call API_STRLEN
        ld a,QD_PATHMAX
        cp b
        ld hl,s_qdlong
        ret                     ; CF = 1: longer
ql_ok:
        or a
        ret

; ---- app_run: the application A - 1 of apps.cfg: its steps (above) ----
app_run:
        dec a
        ld c,a
        push bc
        ld hl,APPS
        ld (hl),0
        ld hl,s_apps_cfg
        ld a,FA_READ
        call API_FOPEN
        pop bc
        jr c,ar_gone
        push bc
        ld hl,APPS
        ld bc,APPS_MAX-1        ; (past the end of the file the card reads 00h)
        call API_FREAD
        ld (hl),0
        call API_FCLOSE
        pop bc
        ld hl,APPS
ar_find:                        ; its line [title]: the C-th one
        ld a,(hl)
        or a
        jr z,ar_gone            ; (apps.cfg changed meanwhile)
        cp '['
        jr nz,ar_skip
        ld a,c
        dec c
        or a
        jr z,ar_found
ar_skip:
        call next_line
        jr ar_find
ar_found:
        call next_line
ar_step:                        ; the steps up to the next application
        ld a,(hl)
        or a
        jp z,mp_panel           ; no RUN: the units now
        cp '['
        jp z,mp_panel
        call step
        ret c                   ; a message was shown: the rest is not done
        jr ar_step
ar_gone:
        ld hl,s_nocfg
        jp API_MSG

; next_line: HL past the end of its line (its LF) or on the 00h at the end
next_line:
        ld a,(hl)
        or a
        ret z
        inc hl
        cp 0Ah
        jr nz,next_line
        ret

; skip_sp: HL past spaces and tabs
skip_sp:
        ld a,(hl)
        cp ' '
        jr z,ss_next
        cp 09h
        ret nz
ss_next:
        inc hl
        jr skip_sp

; step: the line HL done. Out: HL = the next line; CF = 1: an error (shown), stop
step:
        ld (line),hl
        call skip_sp
        ld a,(hl)
        cp 20h
        jr c,st_skip            ; an empty line
        cp ';'
        jr z,st_skip
        cp '#'
        jr z,st_skip
        ld de,kw                ; the keyword up to ':', a space or the line's end, in upper case
        ld b,KW_MAX+1
st_kw:
        ld a,(hl)
        cp ':'
        jr z,st_kw_colon
        cp 21h
        jr c,st_kw_end          ; (a step without a value: REBOOT)
        inc hl
        cp 'a'
        jr c,st_kw1
        and 0DFh
st_kw1:
        ld (de),a
        inc de
        djnz st_kw
        jp st_bad
st_kw_colon:
        inc hl
st_kw_end:
        xor a
        ld (de),a
        call skip_sp
        ld (path),hl            ; the value: up to the line's end, without the spaces at its end
        ld d,h
        ld e,l
st_val:
        ld a,(hl)
        cp 20h
        jr c,st_val_end
        inc hl
        cp ' '
        jr z,st_val
        ld d,h
        ld e,l
        jr st_val
st_val_end:
        call next_line          ; (before the 00h: it may be the CR or the LF)
        ld (next),hl
        xor a
        ld (de),a
        ld hl,kw_tab            ; the keyword's code
st_find:
        ld a,(hl)
        or a
        jp z,st_bad
        ld de,kw
st_cmp:
        ld a,(de)
        cp (hl)
        jr nz,st_no
        inc de
        inc hl
        or a
        jr nz,st_cmp
        ld a,(hl)               ; the code
        jr st_do
st_no:
        ld a,(hl)               ; the next keyword
        inc hl
        or a
        jr nz,st_no
        inc hl
        jr st_find
st_skip:
        ld hl,(line)
        call next_line
        or a
        ret
st_do:
        bit 5,a                 ; REBOOT
        jp nz,st_reboot
        bit 6,a                 ; RUN, RUN-J: back only after an error (the core showed it)
        jr z,st_mount
        and 2
        ld hl,(path)
        call API_RUN
        scf
        ret
st_mount:
        ld (unit),a
        and 7Fh
        ld c,a
        ld hl,(path)            ; "-": eject
        ld a,(hl)
        cp '-'
        jr nz,st_image
        inc hl
        ld a,(hl)
        or a
        jr nz,st_image
        call eject
        jr st_done
st_image:
        ld a,c
        call qd_long
        jr c,st_show
        call exists             ; (fw 0.26 and the emulator take a missing image without an error)
        ld hl,s_nofile
        jr c,st_msg
        ld a,(unit)
        and 7Fh
        ld c,a
        cp 4                    ; the RAM disk: read-only or not, as asked (RAM-RO: bit 7)
        jr nz,st_mnt
        ld a,(unit)
        rlca
        and 1
        ld c,a
        call chmod_ro
        ld c,4
st_mnt:
        ld a,c
        ld hl,(path)
        call API_MOUNT
        jr c,st_fail
st_done:
        ld hl,(next)
        or a
        ret
st_bad:                         ; "Unknown step in apps.cfg:" and the line
        ld hl,s_bad
        jr st_msg
st_fail:
        ld hl,s_fail2
st_msg:
        ld de,txt
        call API_STRCPY
        ld hl,(line)
        ld b,60
stm_copy:
        ld a,(hl)
        cp 20h                  ; (the line's end, or the 00h after the value)
        jr c,stm_end
        ld (de),a
        inc hl
        inc de
        djnz stm_copy
stm_end:
        xor a
        ld (de),a
        ld hl,txt
st_show:
        call API_MSG
        scf
        ret

KW_MAX      equ 7
kw_tab:                         ; keyword, 00h, code
        defb 'A', 0, 0, 'B', 0, 1, 'C', 0, 2, 'D', 0, 3
        defb 'RAM', 0, 4, 'RAM-RO', 0, 84h, 'QD', 0, 5, 'EMM', 0, 6, 'SASI', 0, 7
        defb 'RUN', 0, K_RUN, 'RUN-J', 0, K_RUN+2, 'REBOOT', 0, K_REBOOT
        defb 0

; st_reboot: REBOOT, as Reboot of the core without the question: BOOT, the card resets the computer; a card that
; does not (an old one, the emulator): the MZ-700 mode, the power-on map, the ROM IPL (this code is below D000h,
; still RAM then)
st_reboot:
        ld a,UC_BOOT
        out (UC_CMD),a
        di
        ld a,DMD_700
        out (P_DMD),a
        out (P_BANK4),a
        jp 0

; exists: CF = 1 when the file (path) is not on the card (STAT)
exists:
        ld a,UC_STAT
        out (UC_CMD),a
        ld hl,(path)
        call API_UC_SENDSTR
        call uc_sts
        ld b,a
        ld a,UC_STORNO          ; FILINFO away
        out (UC_CMD),a
        ld a,b
        and 82h
        cp 02h                  ; output, no error
        ret z
        scf
        ret

; chmod_ro: the image (path) read-only (C = 1) or not (C = 0): CHMOD attribute, mask AM_RDO, path
chmod_ro:
        ld a,UC_CHMOD
        out (UC_CMD),a
        ld a,c
        out (UC_DATA),a
        ld a,1
        out (UC_DATA),a
        ld hl,(path)
        call API_UC_SENDSTR
        jp uc_sts

; getkey: a key, SHIFT+letter (ALPHA) as its letter, letters in upper case; other special keys skipped
getkey:
        call API_GETKEY
        jr nc,gk_char
        sub K_ALT
        jr c,getkey
        cp 26
        jr nc,getkey
        add a,'A'
gk_char:
        cp 'a'
        ret c
        and 0DFh
        ret

; txt_name: txt = "Mount " and the name of the image (the last part of its path, at most 30 characters); DE on
; its 00h
txt_name:
        ld de,txt
        ld hl,s_mount
        call API_STRCPY
        ld hl,(path)
        ld b,h
        ld c,l
tn_scan:
        ld a,(hl)
        inc hl
        or a
        jr z,tn_found
        cp '/'
        jr nz,tn_scan
        ld b,h
        ld c,l
        jr tn_scan
tn_found:
        ld h,b
        ld l,c
        ld b,30
tn_copy:
        ld a,(hl)
        or a
        jr z,tn_end
        ld (de),a
        inc hl
        inc de
        djnz tn_copy
tn_end:
        xor a
        ld (de),a
        ret

type_unit:                      ; type, unit (FFh: a floppy, the drive asked)
        defb FT_DSK, 0FFh, FT_RAM, 4, FT_QD, 5, FT_EMM, 6, FT_SASI, 7, 0

win:
        defb 5, 0+(80-MNT_W)/2, UNITS+6, MNT_W
        defw s_title, draw

; draw: the contents of the panel (IX = the window)
draw:
        ld b,0
dr_unit:
        push bc
        ld d,b
        inc d
        ld e,0
        call API_WIN_GOTO
        ld a,'['                ; "[A] " (the author 2026-11-15: the letters in brackets as the keys of the dialogs)
        call API_PUTC
        ld a,A_REV
        call API_ATTR
        ld hl,keys
        ld c,b
        ld b,0
        add hl,bc
        ld a,(hl)
        call API_PUTC
        ld a,A_NORM
        call API_ATTR
        ld a,']'
        call API_PUTC
        ld a,' '
        call API_PUTC
        ld a,c
        call unit_name
        ld a,c
        cp 4                    ; the RAM disk read-only: its image has the FAT attribute
        jr nz,dr_name
        ld a,(ro)
        or a
        jr z,dr_name
        ld hl,s_ram_ro
dr_name:
        ld b,14
        call API_PUTSN
        pop bc
        push bc
        ld a,b                  ; HL = the path of the unit B
        call path_addr
        ld a,(hl)
        or a
        jr nz,dr_path
        ld hl,s_none
dr_path:
        call API_STRLEN
        ld a,b
        cp SHOW+1
        jr c,dr_show
        ld a,'~'                ; long: the end of it
        call API_PUTC
        ld a,b
        sub SHOW-1
        ld e,a
        ld d,0
        add hl,de
        ld b,SHOW-1
        jr dr_put
dr_show:
        ld b,SHOW
dr_put:
        call API_PUTSN
        pop bc
        inc b
        ld a,b
        cp UNITS
        jr nz,dr_unit
        ld de,0+(UNITS+2)*256   ; (0+: pasmo, no leading bracket)
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,s_help
        call API_PUTS
        ld a,A_NORM
        jp API_ATTR

; ram_ro: ro = 1 when the image of the RAM disk (unit 4) has the attribute read-only (STAT: FILINFO +8 bit 0)
ram_ro:
        xor a
        ld (ro),a
        ld a,4
        call path_addr
        ld a,(hl)
        or a
        ret z
        push hl
        ld a,UC_STAT
        out (UC_CMD),a
        pop hl
        call API_UC_SENDSTR
        call uc_sts
        and 82h
        cp 02h
        jr nz,ro_end
        ld hl,fi
        ld bc,9*256+UC_DATA
        inir
        ld a,(fi+8)
        and 1
        ld (ro),a
ro_end:
        ld a,UC_STORNO          ; the rest of FILINFO away
        out (UC_CMD),a
        ret

; unit_name: HL = the name of the unit A
unit_name:
        add a,a
        ld l,a
        ld h,0
        ld bc,names
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; path_addr: HL = PATHS + A * 100. Keeps BC, DE
path_addr:
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl               ; 4 A
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl               ; 32 A
        push hl
        add hl,hl               ; 64 A
        add hl,de               ; 68 A
        pop de
        add hl,de               ; 100 A
        ld de,PATHS
        add hl,de
        pop de
        ret

; ---- read_all: the paths of all units: MOUNTS on the UC API rev 2, else from their cfg files ----
read_all:
        ld a,(rev2)
        or a
        jr z,ra_cfg
        ld a,UC_MOUNTS          ; lines "j:path" 0Dh for the units 0-7 (docs/api.md)
        out (UC_CMD),a
        call uc_sts
        and 82h
        cp 02h                  ; output, no error
        jr nz,ra_cfg
        xor a
rm_unit:
        push af
        call path_addr
        ex de,hl                ; DE = the target
        in a,(UC_DATA)          ; the unit letter and ':'
        in a,(UC_DATA)
        ld b,PATHMAX
rm_char:
        in a,(UC_DATA)          ; (the next line is ready after the 0Dh; past the output the card gives 00h)
        cp 20h
        jr c,rm_end
        ld c,a
        ld a,b
        or a
        jr z,rm_char            ; longer than shown: the rest is skipped
        ld a,c
        ld (de),a
        inc de
        dec b
        jr rm_char
rm_end:
        xor a
        ld (de),a
        pop af
        inc a
        cp UNITS
        jr nz,rm_unit
        ret
ra_cfg:
        xor a
ra_unit:
        push af
        call path_addr
        ld (hl),0
        ex de,hl                ; DE = the target
        pop af
        push af
        add a,a
        ld l,a
        ld h,0
        ld bc,cfgs
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ; HL = the cfg file's name
        call read_cfg
        pop af
        inc a
        cp UNITS
        jr nz,ra_unit
        ret

; read_cfg: the first line of the file HL (at most PATHMAX characters, up to a byte < 20h) to DE
read_cfg:
        push de
        ld a,UC_OPEN
        out (UC_CMD),a
        ld a,FA_READ
        out (UC_DATA),a
        call API_UC_SENDSTR
        call uc_sts
        pop de
        and 88h
        cp 08h
        jr nz,rc_none           ; no cfg file: nothing mounted
        ld b,PATHMAX            ; (past the end of the file the card reads 00h)
rc_char:
        in a,(UC_DATA)
        cp 20h
        jr c,rc_end
        ld (de),a
        inc de
        djnz rc_char
rc_end:
        xor a
        ld (de),a
        ld a,UC_CLOSE
        out (UC_CMD),a
        ret
rc_none:
        xor a
        ld (de),a
        ld a,UC_STORNO          ; clear the error of the missing file
        out (UC_CMD),a
        ret

; uc_sts: STSR and the 4 status bytes to sts. Out: A = byte 0. Keeps BC, DE, HL
uc_sts:
        push hl
        push bc
        ld a,UC_STSR
        out (UC_CMD),a
        ld hl,sts
        ld bc,4*256+UC_CMD
        inir
        pop bc
        pop hl
        ld a,(sts)
        ret

keys:
        defb 'ABCDRQES'
names:
        defw s_fda, s_fdb, s_fdc, s_fdd, s_ram, s_qd, s_emm, s_sasi
cfgs:
        defw s_cfg_fd0, s_cfg_fd1, s_cfg_fd2, s_cfg_fd3, s_cfg_ram, s_cfg_qd, s_cfg_emm, s_cfg_sasi
s_fda:
        defb 'Floppy A', 0
s_fdb:
        defb 'Floppy B', 0
s_fdc:
        defb 'Floppy C', 0
s_fdd:
        defb 'Floppy D', 0
s_ram:
        defb 'RAM disk', 0
s_qd:
        defb 'Quick disk', 0
s_emm:
        defb 'EMM', 0
s_sasi:
        defb 'SASI disk', 0
s_cfg_fd0:
        defb '/unicard/fd0.cfg', 0
s_cfg_fd1:
        defb '/unicard/fd1.cfg', 0
s_cfg_fd2:
        defb '/unicard/fd2.cfg', 0
s_cfg_fd3:
        defb '/unicard/fd3.cfg', 0
s_cfg_ram:
        defb '/unicard/ramdisc.cfg', 0
s_cfg_qd:
        defb '/unicard/qd.cfg', 0
s_cfg_emm:
        defb '/unicard/emm.cfg', 0
s_cfg_sasi:
        defb '/unicard/sasi.cfg', 0
s_ram_ro:
        defb 'RAM disk R/O', 0
s_title:
        defb 'Mounted images', 0
s_none:
        defb '-', 0
s_help:
        defb 'Letter = eject, ESC = close', 0
s_mount:
        defb 'Mount ', 0
s_as:
        defb ' as ', 0
s_drive:
        defb 0Dh, 'to the floppy drive:', 0
s_abcd:
        defb '[A]  [B]  [C]  [D]     ESC = cancel', 0
s_yrn:
        defb '[Y]es   [R]ead-only   [N]o', 0
s_fail:
        defb 'Mounting failed.', 0
s_qdlong:
        defb 'The path of a Quick disk image must', 0Dh, 'have at most 31 characters (card fw 0.26).', 0
s_long:
        defb 'The path is too long.', 0
s_apps_cfg:
        defb '/unicard/umgr/apps.cfg', 0
s_nocfg:
        defb 'The application is not in /unicard/umgr/apps.cfg.', 0
s_bad:
        defb 'Unknown step in apps.cfg:', 0Dh, 0
s_fail2:
        defb 'Mounting failed:', 0Dh, 0
s_nofile:
        defb 'Image not found:', 0Dh, 0

rev2:       defb 0
ro:         defb 0
unit:       defb 0
path:       defw 0
line:       defw 0
next:       defw 0
kw:         defs KW_MAX+1
txt:        defs 90
fi:         defs 9
sts:        defs 4

mod_end:
