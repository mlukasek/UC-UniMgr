; Forms of the setting modules: a window with fields, UP / DOWN choose a field, CR changes it (a check box SPACE
; too, the habit: the author 2026-12-02), S saves, ESC cancels. The module checks the values itself after S.
;
; Field (FD_LEN bytes, in a table):
;   +0 kind (FK_*), +1 room of the value (text) or 0, +2 label, +4 value (a string; FK_CHECK: a byte 0/1),
;   +6 choices (FK_CHOICE: names ended by 00h, the list by another 00h), +8 free for the module (key ...)
; Form (FM_LEN bytes): +0 title, +2 number of fields, +3 0, +4 the field table.

FK_TEXT     equ 0
FK_IP       equ 1
FK_NUM      equ 2
FK_CHOICE   equ 3
FK_CHECK    equ 4
FD_LEN      equ 10
FD_KIND     equ 0
FD_ROOM     equ 1
FD_LABEL    equ 2
FD_VALUE    equ 4
FD_LIST     equ 6
FD_USER     equ 8
FORM_W      equ 66              ; window width
LABEL_W     equ 22              ; label column
VALUE_W     equ FORM_W-LABEL_W-6

; ---- form_run: the form IY. Out: CF = 0 S (save), CF = 1 ESC ----
form_run:
        ld (fm_form),iy
        xor a
        ld (fm_sel),a
        ld ix,fm_win
        ld a,(iy+2)             ; height: fields + 6
        add a,6
        ld (ix+W_H),a
        ld b,a
        ld a,25
        sub b
        srl a
        ld (ix+W_ROW),a
        ld (ix+W_COL),0+(80-FORM_W)/2   ; (0+: pasmo)
        ld (ix+W_W),FORM_W
        ld a,(iy+0)
        ld (ix+W_TITLE),a
        ld a,(iy+1)
        ld (ix+W_TITLE+1),a
        ld hl,fm_draw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        call API_WIN_OPEN
fr_key:
        call API_GETKEY
        jr c,fr_special
        cp 1Bh
        jr z,fr_cancel
        cp 0Dh
        jr z,fr_change
        cp ' '                  ; SPACE: a check box changes, another field nothing
        jr nz,fr_key
        call fm_field
        ld a,(iy+FD_KIND)
        cp FK_CHECK
        jp z,fr_check
        jr fr_key
fr_save:                        ; ALPHA+S
        call API_WIN_CLOSE
        or a
        ret
fr_cancel:
        call API_WIN_CLOSE
        scf
        ret
fr_special:
        cp K_ALT+'S'-'A'
        jr z,fr_save
        cp K_UP
        jr z,fr_up
        cp K_DOWN
        jr nz,fr_key
        ld iy,(fm_form)
        ld a,(fm_sel)
        inc a
        cp (iy+2)
        jr nc,fr_key
        jr fr_sel
fr_up:
        ld a,(fm_sel)
        or a
        jr z,fr_key
        dec a
fr_sel:
        push af                 ; the bar off the old value, on the new one (API_INVERT, no text drawn)
        ld a,(fm_sel)
        call fm_invert
        pop af
        ld (fm_sel),a
        call fm_invert
        jp fr_key

; fm_invert: the value of field A inverted (the bar on or off)
fm_invert:
        ld ix,fm_win
        add a,(ix+W_ROW)
        add a,2
        ld d,a
        ld a,(ix+W_COL)
        add a,LABEL_W+2
        ld e,a
        ld b,VALUE_W
        jp API_INVERT
fr_change:
        call fm_field           ; IY = the field
        ld a,(iy+FD_KIND)
        cp FK_CHECK
        jr z,fr_check
        cp FK_CHOICE
        jr z,fr_choice
        ld l,(iy+FD_VALUE)      ; text, IP, number: edit in place (a copy restores it on ESC)
        ld h,(iy+FD_VALUE+1)
        push hl
        ld de,fm_old
        call API_STRCPY
        ld a,(fm_sel)           ; row of the field
        ld ix,fm_win
        add a,(ix+W_ROW)
        add a,2
        ld d,a
        ld a,(ix+W_COL)
        add a,LABEL_W+2
        ld e,a
        ld b,(iy+FD_ROOM)
        ld c,VALUE_W
        pop hl
        push hl
        call API_INPUT
        pop de
        jr nc,fr_redraw
        ld hl,fm_old            ; ESC: back to the old value
        call API_STRCPY
        jr fr_redraw
fr_check:
        ld l,(iy+FD_VALUE)
        ld h,(iy+FD_VALUE+1)
        ld a,(hl)
        xor 1
        ld (hl),a
        jr fr_redraw
fr_choice:
        call fm_choose
fr_redraw:
        ld ix,fm_win
        call fm_draw
        jp fr_key

; fm_field: IY = field fm_sel of the form
fm_field:
        ld iy,(fm_form)
        ld l,(iy+4)
        ld h,(iy+5)
        ld a,(fm_sel)
        ld b,a
        ld de,FD_LEN
        inc b
ff_loop:
        dec b
        jr z,ff_end
        add hl,de
        jr ff_loop
ff_end:
        push hl
        pop iy
        ret

; fm_draw: the fields in the window IX (a label, the value; the selected one as a bar), the keys
fm_draw:
        ld a,(fm_sel)
        push af
        ld iy,(fm_form)
        ld a,(iy+2)
        ld b,0
fd_field:
        push bc
        ld a,b
        ld (fm_sel),a
        call fm_field
        pop bc
        push bc
        ld d,b
        inc d
        ld e,0
        call API_WIN_GOTO
        ld l,(iy+FD_LABEL)
        ld h,(iy+FD_LABEL+1)
        ld b,LABEL_W
        call API_PUTSN
        pop bc
        pop af                  ; the selected one: the bar
        push af
        cp b
        ld a,A_NORM
        jr nz,fd_attr
        ld a,A_BAR
fd_attr:
        push bc
        call API_ATTR
        call fm_value_text      ; HL = the value as text
        ld b,VALUE_W
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        ld iy,(fm_form)
        ld a,b
        cp (iy+2)
        jr c,fd_field
        pop af
        ld (fm_sel),a
        ld iy,(fm_form)         ; the keys
        ld a,(iy+2)
        add a,2
        ld d,a
        ld e,0
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,s_form_keys
        call API_PUTS
        ld a,A_NORM
        jp API_ATTR

; fm_value_text: HL = text of the value of the field IY
fm_value_text:
        ld l,(iy+FD_VALUE)
        ld h,(iy+FD_VALUE+1)
        ld a,(iy+FD_KIND)
        cp FK_CHECK
        ret nz
        ld a,(hl)
        or a
        ld hl,s_check_no
        ret z
        ld hl,s_check_yes
        ret

; fm_choose: a list of the choices of the field IY; CR copies the chosen name to its value
fm_choose:
        ld l,(iy+FD_LIST)       ; count the choices, find the current one
        ld h,(iy+FD_LIST+1)
        ld (fm_list),hl
        ld e,(iy+FD_VALUE)
        ld d,(iy+FD_VALUE+1)
        ld (fm_val),de
        ld b,0
        ld c,0                  ; the current one (0 when not found)
fc_count:
        ld a,(hl)
        or a
        jr z,fc_counted
        push hl
        push bc
        ld de,(fm_val)
        call fm_streq
        pop bc
        pop hl
        jr nz,fc_skip
        ld c,b
fc_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,fc_skip
        inc b
        jr fc_count
fc_counted:
        ld a,b
        ld (fm_n),a
        ld a,c
        ld (fm_csel),a
        ld ix,fm_cwin           ; the window right of the label
        ld a,(fm_n)
        add a,2
        ld (ix+W_H),a
        ld b,a
        ld a,25
        sub b
        srl a
        ld (ix+W_ROW),a
        ld (ix+W_COL),0+(80-FORM_W)/2+LABEL_W
        ld (ix+W_W),24
        xor a
        ld (ix+W_TITLE),a
        ld (ix+W_TITLE+1),a
        ld hl,fm_cdraw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        call API_WIN_OPEN
fcl_key:
        call API_GETKEY
        jr c,fcl_special
        cp 1Bh
        jr z,fcl_close
        cp 0Dh
        jr nz,fcl_key
        ld a,(fm_csel)          ; the chosen name -> the value
        call fm_choice_name
        ld de,(fm_val)
        call API_STRCPY
fcl_close:
        jp API_WIN_CLOSE
fcl_special:
        ld c,a
        ld a,(fm_csel)
        ld b,a                  ; B = the old choice
        ld a,c
        cp K_UP
        jr nz,fcl_down
        ld a,b
        or a
        jr z,fcl_key
        dec a
        jr fcl_move
fcl_down:
        cp K_DOWN
        jr nz,fcl_key
        ld a,(fm_n)
        dec a
        cp b
        jr z,fcl_key
        ld a,b
        inc a
fcl_move:
        push af                 ; the bar off the old choice, on the new one
        ld a,b
        call fc_invert
        pop af
        ld (fm_csel),a
        call fc_invert
        jr fcl_key

; fc_invert: the row of choice A inverted
fc_invert:
        ld ix,fm_cwin
        add a,(ix+W_ROW)
        inc a
        ld d,a
        ld a,(ix+W_COL)
        inc a
        ld e,a
        ld b,22
        jp API_INVERT

; fm_cdraw: the choices (IX = their window)
fm_cdraw:
        ld b,0
fcd_item:
        ld a,(fm_n)
        cp b
        ret z
        push bc
        ld d,b
        ld a,(ix+W_ROW)
        inc a
        add a,d
        ld d,a
        ld a,(ix+W_COL)
        inc a
        ld e,a
        call API_GOTO
        ld a,(fm_csel)
        cp b
        ld a,A_NORM
        jr nz,fcd_attr
        ld a,A_BAR
fcd_attr:
        call API_ATTR
        ld a,b
        call fm_choice_name
        ld a,' '
        call API_PUTC
        ld b,21
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        jr fcd_item

; fm_choice_name: HL = name A of fm_list
fm_choice_name:
        ld hl,(fm_list)
        ld b,a
        inc b
fcn_loop:
        dec b
        ret z
fcn_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,fcn_skip
        jr fcn_loop

; fm_streq: Z when the strings HL and DE are equal
fm_streq:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr fm_streq

; ---- form_ip_ok: CF = 0 when the string HL is an IP address a.b.c.d (0-255) or empty ----
form_ip_ok:
        ld a,(hl)
        or a
        ret z
        ld c,4                  ; groups
fio_group:
        ld de,0                 ; value, digits
        ld b,0
fio_digit:
        ld a,(hl)
        sub '0'
        jr c,fio_end
        cp 10
        jr nc,fio_end
        push hl                 ; DE = DE * 10 + digit (the string pointer stays in HL)
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        ld e,a
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        inc hl
        inc b
        ld a,d                  ; over 255
        or a
        jr nz,fio_bad
        jr fio_digit
fio_end:
        ld a,b
        or a
        jr z,fio_bad            ; no digit
        dec c
        jr z,fio_last
        ld a,(hl)
        cp '.'
        jr nz,fio_bad
        inc hl
        jr fio_group
fio_last:
        ld a,(hl)
        or a
        ret z
fio_bad:
        scf
        ret

s_form_keys:
        defb 'UP/DOWN choose, CR change, SHIFT+S save, ESC cancel', 0
s_check_yes:
        defb '[x] yes', 0
s_check_no:
        defb '[ ] no', 0

fm_form:    defw 0
fm_sel:     defb 0
fm_win:     defs 8
fm_cwin:    defs 8
fm_list:    defw 0
fm_val:     defw 0
fm_n:       defb 0
fm_csel:    defb 0
fm_old:     defs 82
