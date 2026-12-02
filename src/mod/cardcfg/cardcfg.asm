; Module CARDCFG: settings of the card in /unicard/unicard.cfg and its switch files (C in the browser, Setup
; menu): VGA output, border colours, Quick disk side change, serial port speed, PS/2 mouse (mouse.cfg), no boot
; from floppy A (fd0disabled.cfg), no USB shell (ushelldisabled.cfg).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; Keys and switch files as the mk3b firmware 0.26 reads them at power-on (..\unicard-mk3b\src\main.c INI_tagval,
; init_periferii). unicard.cfg sections: [MZ] and [MZ800] (the MZ-800 build), lines before any section too.

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_SETUP, 'C', 0
        defw mod_end-MOD_BASE
        defw cc_run, 0
        defw 0
        defb 'Card settings'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 8, 'Card', 0       ; F8 (SHIFT+F3)
        defs MOD_BASE+MH_LEN-$

NINI        equ 5               ; fields kept in unicard.cfg (first), then the switch files
NFIELDS     equ 8

cc_run:
        ld hl,secs
        ld (ini_secs),hl
        ld hl,s_path
        call ini_load
        jp c,cc_big
        ld ix,fields
        ld b,NINI
cc_get:
        push bc
        ld l,(ix+FD_USER)
        ld h,(ix+FD_USER+1)
        ld e,(ix+FD_VALUE)
        ld d,(ix+FD_VALUE+1)
        ld b,(ix+FD_ROOM)
        call ini_get
        ld bc,FD_LEN
        add ix,bc
        pop bc
        djnz cc_get
        ld a,(v_vga)            ; no VGA key: the firmware's default
        or a
        jr nz,cc_flags
        ld hl,vga_default
        ld de,v_vga
        call API_STRCPY
cc_flags:
        ld b,NFIELDS-NINI       ; the switch files: exist?
cc_fget:
        push bc
        push ix
        ld l,(ix+FD_USER)
        ld h,(ix+FD_USER+1)
        call exists
        pop ix
        ld l,(ix+FD_VALUE)
        ld h,(ix+FD_VALUE+1)
        ld (hl),a
        ld bc,FD_LEN
        add ix,bc
        pop bc
        djnz cc_fget
cc_form:
        ld iy,form
        call form_run
        ret c
        ld ix,fields+FD_LEN     ; numbers must be numbers or empty (fields 1-4: border ... speed)
        ld b,NINI-1
cc_check:
        ld l,(ix+FD_VALUE)
        ld h,(ix+FD_VALUE+1)
cc_digit:
        ld a,(hl)
        or a
        jr z,cc_next
        sub '0'
        cp 10
        jr nc,cc_bad
        inc hl
        jr cc_digit
cc_next:
        ld de,FD_LEN
        add ix,de
        djnz cc_check
        ld ix,fields            ; unicard.cfg
        ld b,NINI
cc_set:
        push bc
        ld l,(ix+FD_USER)
        ld h,(ix+FD_USER+1)
        push hl
        call ini_find
        pop hl
        jr nc,cc_set1
        ld e,(ix+FD_VALUE)      ; not in the file and empty: not added
        ld d,(ix+FD_VALUE+1)
        ld a,(de)
        or a
        jr z,cc_set_next
cc_set1:
        ld e,(ix+FD_VALUE)
        ld d,(ix+FD_VALUE+1)
        call ini_set
        pop bc
        jr c,cc_big
        push bc
cc_set_next:
        ld bc,FD_LEN
        add ix,bc
        pop bc
        djnz cc_set
        call ini_save
        jr c,cc_err
        ld b,NFIELDS-NINI       ; the switch files: create or delete
cc_fset:
        push bc
        push ix
        ld l,(ix+FD_VALUE)
        ld h,(ix+FD_VALUE+1)
        ld a,(hl)
        ld l,(ix+FD_USER)
        ld h,(ix+FD_USER+1)
        call set_flag
        pop ix
        ld bc,FD_LEN
        add ix,bc
        pop bc
        jr c,cc_flag_err
        djnz cc_fset
        ld hl,s_saved
        jp API_MSG
cc_bad:
        ld hl,s_bad
        call API_MSG
        jp cc_form
cc_big:
        ld hl,s_big
        jp API_MSG
cc_err:
        ld hl,s_err
        jp API_MSG
cc_flag_err:
        ld hl,s_flag_err
        jp API_MSG

; exists: A = 1 when the file HL exists (STAT), else 0
exists:
        ld a,UC_STAT
        out (UC_CMD),a
        call API_UC_SENDSTR
        call API_UC_STATUS
        and 82h
        cp 02h
        jr nz,ex_no
        ld hl,statbuf
        ld bc,55*256+UC_DATA
        inir
        ld a,1
        ret
ex_no:
        ld a,UC_STORNO
        out (UC_CMD),a
        xor a
        ret

; set_flag: the file HL exists when A = 1 (an empty file is created), else it is deleted
set_flag:
        or a
        jr z,sf_del
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        ret c
        jp API_FCLOSE           ; (CF = 1: the card could not create it)
sf_del:
        ld a,UC_UNLINK          ; (a missing file: an error, no matter)
        out (UC_CMD),a
        call API_UC_SENDSTR
        ld a,UC_STORNO
        out (UC_CMD),a
        or a                    ; CF = 0: no error to report
        ret

        include "form.inc"
        include "ini.inc"

form:
        defw s_title
        defb NFIELDS, 0
        defw fields
fields:
        defb FK_CHOICE, 15
        defw l_vga, v_vga, vga_list, k_vga
        defb FK_NUM, 3
        defw l_border, v_border, 0, k_border
        defb FK_NUM, 3
        defw l_bline, v_bline, 0, k_bline
        defb FK_NUM, 3
        defw l_qd, v_qd, 0, k_qd
        defb FK_NUM, 6
        defw l_uart, v_uart, 0, k_uart
        defb FK_CHECK, 0
        defw l_mouse, v_mouse, 0, f_mouse
        defb FK_CHECK, 0
        defw l_fd0, v_fd0, 0, f_fd0
        defb FK_CHECK, 0
        defw l_shell, v_shell, 0, f_shell

secs:
        defb 'MZ', 0, 'MZ800', 0, 0
s_path:
        defb '/unicard/unicard.cfg', 0
vga_default:
        defb '800x600@60', 0
vga_list:                       ; the VGA modes of the firmware (main.c display[])
        defb '640x400@70', 0, '640x400@85', 0
        defb '640x480@60', 0, '640x480@73', 0, '640x480@75', 0, '640x480@85', 0, '640x480@100', 0
        defb '720x400@85', 0
        defb '768x576@60', 0, '768x576@72', 0, '768x576@75', 0, '768x576@85', 0
        defb '800x600@56', 0, '800x600@60', 0, '800x600@75', 0, '800x600@72', 0
        defb 0
s_title:
        defb 'Card settings (unicard.cfg)', 0
l_vga:
        defb 'VGA output', 0
l_border:
        defb 'Border colour', 0
l_bline:
        defb 'Border line colour', 0
l_qd:
        defb 'QD side change (s)', 0
l_uart:
        defb 'RS-232 speed', 0
l_mouse:
        defb 'PS/2 mouse (port 71h)', 0
l_fd0:
        defb 'No boot from floppy A', 0
l_shell:
        defb 'No USB shell', 0
k_vga:
        defb 'VGA', 0
k_border:
        defb 'BORDER', 0
k_bline:
        defb 'BORDERLINE', 0
k_qd:
        defb 'QD_CHANGE', 0
k_uart:
        defb 'UART', 0
f_mouse:
        defb '/unicard/mouse.cfg', 0
f_fd0:
        defb '/unicard/fd0disabled.cfg', 0
f_shell:
        defb '/unicard/ushelldisabled.cfg', 0
s_saved:
        defb 'Saved. Switch the card off and on to use it.', 0
s_bad:
        defb 'Colours, seconds and speed are numbers.', 0
s_big:
        defb 'unicard.cfg is too big to edit here.', 0
s_err:
        defb 'Cannot write /unicard/unicard.cfg.', 0
s_flag_err:
        defb 'Cannot write a switch file in /unicard.', 0

v_vga:      defs 16
v_border:   defs 4
v_bline:    defs 4
v_qd:       defs 4
v_uart:     defs 8
v_mouse:    defb 0
v_fd0:      defb 0
v_shell:    defb 0
statbuf:    defs 56

mod_end:
