; Module CLOCK: date and time of the card's RTC (T in the browser, Setup menu).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; A card with the UC API rev 2 shows the state of its clock from NTP in the title (GETCONFIG STATUS, key NTP:
; OFF without TIMEZONE in network.cfg, WAIT, FAIL, SET, KEPT, BAD TIMEZONE; docs/api.md).

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_SETUP, 'T', 0
        defw mod_end-MOD_BASE
        defw ck_run, 0
        defw 0
        defb 'Date and time'
        defs MOD_BASE+MH_EXTS-$
        ; (no F-key since 2026-11-25: F9 is Mount; SHIFT+T, F5 Tools)
        defs MOD_BASE+MH_LEN-$

ck_run:
        ld a,UC_RTCGETD         ; the date: day, month, year - 1980
        call ck_get3
        jp c,ck_err
        ld de,v_date
        ld a,(buf3)
        call dec2
        ld a,'.'
        ld (de),a
        inc de
        ld a,(buf3+1)
        call dec2
        ld a,'.'
        ld (de),a
        inc de
        ld a,(buf3+2)
        ld l,a
        ld h,0
        ld bc,1980
        add hl,bc
        call API_DEC16
        xor a
        ld (de),a
        ld a,UC_RTCGETT         ; the time: hours, minutes, seconds
        call ck_get3
        jp c,ck_err
        ld de,v_time
        ld a,(buf3)
        call dec2
        ld a,':'
        ld (de),a
        inc de
        ld a,(buf3+1)
        call dec2
        ld a,':'
        ld (de),a
        inc de
        ld a,(buf3+2)
        call dec2
        xor a
        ld (de),a
        call st_rev2            ; the NTP state in the title
        jr z,ck_form
        ld hl,k_ntp
        ld de,v_ntp
        call st_value
        ld a,(v_ntp)
        or a
        jr z,ck_form
        ld hl,s_title
        ld de,tbuf
        call API_STRCPY
        ld hl,s_ntp
        call API_STRCPY
        ld hl,v_ntp
        call API_STRCPY
        ld a,')'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,tbuf
        ld (form),hl
ck_form:
        ld iy,form
        call form_run
        ret c                   ; ESC
        ld hl,v_date            ; DD.MM.YYYY
        call num                ; day
        jp c,ck_bad
        ld (set_d),a
        call dot
        jp nz,ck_bad
        call num                ; month
        jr c,ck_bad
        ld (set_d+1),a
        call dot
        jr nz,ck_bad
        call num16              ; year 2000-2099 (the firmware takes no other)
        jr c,ck_bad
        ld de,2000
        or a
        sbc hl,de
        jr c,ck_bad
        ld a,h
        or a
        jr nz,ck_bad
        ld a,l
        cp 100
        jr nc,ck_bad
        add a,20                ; year - 1980
        ld (set_d+2),a
        ld a,(set_d)
        dec a
        cp 31
        jr nc,ck_bad
        ld a,(set_d+1)
        dec a
        cp 12
        jr nc,ck_bad
        ld hl,v_time            ; HH:MM:SS
        call num
        jr c,ck_bad
        cp 24
        jr nc,ck_bad
        ld (set_t),a
        call colon
        jr nz,ck_bad
        call num
        jr c,ck_bad
        cp 60
        jr nc,ck_bad
        ld (set_t+1),a
        call colon
        jr nz,ck_bad
        call num
        jr c,ck_bad
        cp 60
        jr nc,ck_bad
        ld (set_t+2),a
        ld a,UC_RTCSETD
        ld hl,set_d
        call ck_set3
        jr c,ck_refused
        ld a,UC_RTCSETT
        ld hl,set_t
        call ck_set3
        jr c,ck_refused
        ld hl,s_done
        jp API_MSG
ck_bad:
        ld hl,s_bad
        call API_MSG
        jp ck_form
ck_err:
        ld hl,s_err
        jp API_MSG
ck_refused:
        ld hl,s_refused
        jp API_MSG

; ck_get3: command A, its 3 bytes to buf3. Out: CF = 1 on an error
ck_get3:
        out (UC_CMD),a
        call API_UC_STATUS
        and 82h
        cp 02h
        scf
        ret nz
        ld hl,buf3
        ld bc,3*256+UC_DATA
        inir
        or a
        ret

; ck_set3: command A with the 3 bytes at HL. Out: CF = 1 when the card reported an error
ck_set3:
        out (UC_CMD),a
        ld bc,3*256+UC_DATA
        otir
        call API_UC_STATUS
        rlca
        ret

; dec2: A as two digits to DE
dec2:
        ld b,'0'-1
d2_10:
        inc b
        sub 10
        jr nc,d2_10
        add a,'0'+10
        ex de,hl
        ld (hl),b
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        ret

; num: a number of 1-2 digits at HL -> A (HL past it). CF = 1 no digit
num:
        call num16
        ret c
        ld a,h
        or a
        scf
        ret nz
        ld a,l
        or a                    ; (CF = 0)
        ret
; num16: digits at (HL) -> HL value, the pointer kept in num_p. CF = 1 no digit
num16:
        ld de,0
        ld b,0
n16_loop:
        ld a,(hl)
        sub '0'
        jr c,n16_end
        cp 10
        jr nc,n16_end
        push hl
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
        jr n16_loop
n16_end:
        ld (num_p),hl
        ex de,hl
        ld a,b
        or a
        scf
        ret z
        or a
        ret
dot:
        ld hl,(num_p)
        ld a,(hl)
        inc hl
        cp '.'
        ret
colon:
        ld hl,(num_p)
        ld a,(hl)
        inc hl
        cp ':'
        ret

        include "form.inc"
        include "status.inc"

form:
        defw s_title
        defb 2, 0
        defw fields
fields:
        defb FK_TEXT, 10
        defw l_date, v_date, 0, 0
        defb FK_TEXT, 8
        defw l_time, v_time, 0, 0

s_title:
        defb 'Date and time of the card', 0
s_ntp:
        defb ' (NTP: ', 0
k_ntp:
        defb 'NTP', 0
l_date:
        defb 'Date (DD.MM.YYYY)', 0
l_time:
        defb 'Time (HH:MM:SS)', 0
s_done:
        defb 'Date and time set.', 0
s_bad:
        defb 'Wrong date or time.', 0Dh, 'Date DD.MM.YYYY (year 2000-2099), time HH:MM:SS.', 0
s_err:
        defb 'Cannot read the clock of the card.', 0
s_refused:
        defb 'The card did not take the date or time.', 0

v_date:     defs 12
v_time:     defs 10
buf3:       defs 3
set_d:      defs 3
set_t:      defs 3
num_p:      defw 0
v_ntp:      defs 16
tbuf:       defs 48

mod_end:
