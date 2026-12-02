; Small helpers: number formatting, frame wait.

; ---- frame_wait: wait for the start of the vertical blanking (VBLN, IN (CEh) bit 6 = 0), count the frame ----
frame_wait:
        in a,(P_DMD)            ; still in the blanking of the last frame: wait for its end
        bit VBLN_BIT,a
        jr z,frame_wait
fw_wait:
        in a,(P_DMD)
        bit VBLN_BIT,a
        jr nz,fw_wait
        ld hl,(frame_cnt)
        inc hl
        ld (frame_cnt),hl
        ret

; ---- fmt_dec2: A (0-99) as two digits to (DE), DE += 2. Keeps BC, HL ----
fmt_dec2:
        push bc
        ld b,'0'-1
fd2_10:
        inc b
        sub 10
        jr nc,fd2_10
        add a,'0'+10
        ex de,hl
        ld (hl),b
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        pop bc
        ret

; ---- fmt_hex2: A as two hex digits to (DE), DE += 2. Keeps BC, HL ----
fmt_hex2:
        push af
        rrca
        rrca
        rrca
        rrca
        call fh_nib
        pop af
fh_nib:
        and 0Fh
        add a,'0'
        cp '9'+1
        jr c,fh_put
        add a,'A'-'9'-1
fh_put:
        ld (de),a
        inc de
        ret

; ---- fmt_dec16: HL (0-65535) in decimal without leading zeros to (DE), DE past the last digit. Keeps BC ----
fmt_dec16:
        push bc
        xor a                   ; fd_lead = 1 once a digit was written (zeros count from then on)
        ld (fd_lead),a
        ld bc,10000
        call fdx_digit
        ld bc,1000
        call fdx_digit
        ld bc,100
        call fdx_digit
        ld bc,10
        call fdx_digit
        ld a,l
        add a,'0'
        ld (de),a
        inc de
        pop bc
        ret
; one digit: HL / BC, rest in HL; leading zeros skipped (flag in fd_lead)
fdx_digit:
        ld a,'0'-1
fdx_sub:
        inc a
        or a
        sbc hl,bc
        jr nc,fdx_sub
        add hl,bc
        cp '0'
        jr nz,fdx_put
        push af
        ld a,(fd_lead)
        or a
        jr nz,fdx_zero
        pop af
        ret
fdx_zero:
        pop af
fdx_put:
        ld (de),a
        inc de
        ld a,1
        ld (fd_lead),a
        ret

; ---- fmt_dec32: the 32-bit number at (HL) in decimal without leading zeros to (DE), DE past it. Keeps BC ----
fmt_dec32:
        inc hl                  ; below 65536 (most files of the MZ): fmt_dec16, 3 times faster
        inc hl
        ld a,(hl)
        inc hl
        or (hl)
        dec hl
        dec hl
        dec hl
        jr nz,fd32_big
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jr fmt_dec16
fd32_big:
        push bc
        push de
        ld de,num32
        ld bc,4
        ldir
        pop de
        xor a
        ld (fd_lead),a
        ld hl,pow10_tab
        ld b,9
fd32_pow:
        push bc
        ld c,'0'-1
fd32_sub:
        inc c
        call sub32
        jr nc,fd32_sub
        ld a,c
        cp '0'
        jr nz,fd32_put
        ld a,(fd_lead)
        or a
        jr z,fd32_skip
        ld a,c
fd32_put:
        ld (de),a
        inc de
        ld a,1
        ld (fd_lead),a
fd32_skip:
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz fd32_pow
        ld a,(num32)
        add a,'0'
        ld (de),a
        inc de
        pop bc
        ret

; sub32: num32 -= (HL); on a borrow num32 is restored and CF = 1. Keeps BC, DE, HL
sub32:
        push hl
        push de
        ld de,num32
        ld a,(de)
        sub (hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        jr nc,s32_ok
        pop de
        pop hl
        push hl
        push de
        ld de,num32
        ld a,(de)
        add a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        adc a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        adc a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(de)
        adc a,(hl)
        ld (de),a
        scf
s32_ok:
        pop de
        pop hl
        ret

pow10_tab:
        defw 0CA00h, 3B9Ah      ; 1 000 000 000
        defw 0E100h, 05F5h      ; 100 000 000
        defw 9680h, 0098h       ; 10 000 000
        defw 4240h, 000Fh       ; 1 000 000
        defw 86A0h, 0001h       ; 100 000
        defw 2710h, 0000h       ; 10 000
        defw 03E8h, 0000h       ; 1 000
        defw 0064h, 0000h       ; 100
        defw 000Ah, 0000h       ; 10

; ---- div8: HL = HL / C (C 1-255), A = the remainder. Keeps DE ----
div8:
        xor a
        ld b,16
d8_loop:
        add hl,hl
        rla
        jr c,d8_sub             ; over 255: more than C
        cp c
        jr c,d8_next
d8_sub:
        sub c
        inc l
d8_next:
        djnz d8_loop
        ret

; ---- str_len: B = length of the string at HL (00h-ended, at most 255). Keeps DE, HL ----
str_len:
        push hl
        ld b,0
sl_loop:
        ld a,(hl)
        or a
        jr z,sl_end
        inc hl
        inc b
        jr sl_loop
sl_end:
        pop hl
        ret
