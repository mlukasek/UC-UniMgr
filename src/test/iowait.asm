; IOWAIT: the wait states of the Unicard ports on a real MZ-800 (docs/hw-otazky.md 43).
;
; The card holds the Z80 in WAIT (/EXWAIT, its bus interrupt) on its own I/O ports. Measured before (busload,
; 2026-11-24): about 4 T a read of the data port 51h. This program measures the reads of the status port 50h and
; the writes to 50h and 51h too, against the port 13h (no device: the plain instruction time).
;
; Each case is a loop of 4096 x 16 accesses (IN A,(n) or OUT (n),A, 11 T without wait states) timed by the 8253
; counter 1 (its clock is the HSYNC of the GDG: one tick = one TV line = 227.2 T of the 3.547 MHz Z80). Each case
; twice. On the screen: the ticks of both runs, T an access (with the loop's share, about 1.5 T) and WAIT = T an
; access more than the same loop on the port 13h. The writes to 50h are STSR (03h: the status pointer to 0, no other
; effect), the writes to 51h data without a command (the card ignores them with an error); the card gets RESET
; before and after.
;
; Measured 2026-11-24 (Unicard mk3b fw 0.38b1, MZ-800 PAL), T an access / WAIT: IN 50h 40.5 / 28.0, IN 51h 45.6 /
; 33.1, OUT 50h STSR 15.9 / 3.0, OUT 51h 35.8 / 22.9. The firmware serves STSR in its bus interrupt, the rest in
; its main loop. The emulators: 2.0.7 0.0 everywhere, the fork with uc3 v0.37 4.0 on IN 51h only.
;
; Runs from any loader (Unicard Manager, the monitor, an emulator): an MZF at 2000h, the MZ-700 mode screen. It
; ends in a loop: RESET.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

P_WF        equ 0CCh            ; GDG write format
P_RF        equ 0CDh            ; GDG read format
P_DMD       equ 0CEh            ; GDG display mode: 08h = MZ-700 mode
P_BANK1     equ 0E1h            ; in: CG-ROM and VRAM unmapped (as src/core/run.asm)
P_BANK4     equ 0E4h            ; out: the power-on map (ROM, VRAM at D000h)
M_CT1       equ 0E005h          ; 8253 counter 1 (clock: HSYNC); in the MZ-700 mode only in the memory at E004h-E007h
M_CTC       equ 0E007h          ; 8253 control
P_NONE      equ 13h             ; no device: the plain instruction time
UC_CMD      equ 50h
UC_DATA     equ 51h
UC_RESET    equ 00h
UC_STSR     equ 03h

VCHR        equ 0D000h          ; characters (display codes), 40 x 25
ATTR        equ 71h             ; white on blue
NCASE       equ 6
ROW0        equ 3               ; the first case line
C_RUN1      equ 15              ; columns of a case line
C_RUN2      equ 21
C_TACC      equ 27
C_WAIT      equ 34

        org 2000h

start:
        di
        ld a,08h                ; MZ-700 mode
        out (P_DMD),a
        nop
        ld a,01h                ; WF, RF 01h before any write to the VRAM
        out (P_WF),a
        out (P_RF),a
        out (P_BANK4),a         ; ROM, VRAM at D000h
        in a,(P_BANK1)
        ld sp,2000h
        ld hl,VCHR              ; characters 0, attributes white on blue
        ld de,VCHR+1
        ld bc,0800h
        ld (hl),0
        ldir
        ld bc,07FFh
        ld (hl),ATTR
        ldir

        ld hl,texts             ; the fixed texts: row, column, ASCII, 00h; row FFh ends
tx_next:
        ld a,(hl)
        inc hl
        cp 0FFh
        jr z,tx_done
        ld b,a
        ld c,(hl)
        inc hl
        call cell_addr
        call prstr
        inc hl                  ; past the 00h
        jr tx_next
tx_done:

; ---- the measurement ----
        ld a,74h                ; 8253 counter 1: LSB and MSB, mode 2 (rate generator), binary
        ld (M_CTC),a
        xor a
        ld (M_CT1),a            ; count 0 = 65536: about 4.2 s a turn
        ld (M_CT1),a
        ld a,UC_RESET           ; the card: RESET
        out (UC_CMD),a
        ld b,0                  ; a moment for the counter to load
mw_wait:
        djnz mw_wait
        ld ix,ticks
        ld c,2                  ; two runs
m_run:
        ld hl,cases
        ld b,NCASE
m_case:
        push bc
        ld e,(hl)               ; the case's routine
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ex de,hl
        call measure            ; HL = ticks
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        pop hl
        pop bc
        djnz m_case
        dec c
        jr nz,m_run
        ld a,UC_RESET           ; the card: RESET (the data writes left an error)
        out (UC_CMD),a

; ---- the results: a line a case ----
        ld b,0                  ; the case
r_case:
        push bc
        ld a,b
        call tick_ptr           ; HL = &ticks[run 1][case]
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de                 ; run 1
        ld de,2*NCASE-1
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DE = run 2
        pop hl                  ; HL = run 1
        push de
        push hl
        ld a,b
        add a,ROW0
        ld b,a
        ld c,C_RUN1
        call cell_addr
        pop hl
        call prdec16
        ld c,C_RUN2
        call cell_addr
        pop hl
        call prdec16
        pop bc
        push bc
        ld a,b                  ; T an access: (run 1 + run 2) x 2272 / 2^17 in tenths
        call tick_sum           ; HL = the sum of both runs
        call tenths_of
        push hl
        ld a,b
        add a,ROW0
        ld b,a
        ld c,C_TACC
        call cell_addr
        pop hl
        call prtenths
        pop bc
        push bc
        ld a,b                  ; WAIT: against the same loop on the port 13h (case 0 reads, case 3 writes)
        or a
        jr z,r_next
        cp 3
        jr z,r_next
        call tick_sum
        push hl
        ld a,b
        cp 3
        ld a,0
        jr c,r_base
        ld a,3
r_base: call tick_sum           ; HL = the base's sum
        ex de,hl
        pop hl
        or a
        sbc hl,de               ; the difference (signed)
        ld c,0                  ; C = 1: negative
        bit 7,h
        jr z,r_pos
        ld a,h                  ; HL = -HL
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        inc hl
        ld c,1
r_pos:  call tenths_of          ; (before cell_addr: it uses DE)
        ld a,h                  ; 0.0: no sign (a tick of noise)
        or l
        jr nz,r_sign
        ld c,a
r_sign: push hl
        push bc
        ld a,b
        add a,ROW0
        ld b,a
        ld a,c
        ld c,C_WAIT
        call cell_addr          ; (A kept)
        or a
        jr z,r_nosign
        ld a,2Ah                ; '-' (display code)
        ld (de),a
        inc de
r_nosign:
        pop bc
        pop hl
        call prtenths
r_next:
        pop bc
        inc b
        ld a,b
        cp NCASE
        jp c,r_case
done:   jr done

; ---- measure: HL = the routine; out HL = the ticks of the 8253 counter 1 it took ----
measure:
        push hl
        call ct1_read
        pop hl
        push de                 ; the start count
        call jp_hl
        call ct1_read
        pop hl
        or a
        sbc hl,de               ; it counts down
        ret
jp_hl:  jp (hl)

ct1_read:                       ; DE = counter 1 (latched)
        ld a,40h                ; counter 1 latch
        ld (M_CTC),a
        ld a,(M_CT1)
        ld e,a
        ld a,(M_CT1)
        ld d,a
        ret

; ---- tick_ptr: A = the case; HL = &ticks[run 1][case] ----
tick_ptr:
        add a,a
        ld l,a
        ld h,0
        ld de,ticks
        add hl,de
        ret

; ---- tick_sum: A = the case; HL = the ticks of run 1 + run 2 (B, C kept) ----
tick_sum:
        push bc
        call tick_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld bc,2*NCASE-1
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,de
        pop bc
        ret

; ---- tenths_of: HL = the ticks of two runs (2 x 65536 accesses); HL = tenths of a T an access ----
; One tick is 227.2 T: tenths = ticks x 2272 / 131072, rounded.
tenths_of:
        push bc
        ex de,hl
        ld bc,2272
        call mul16              ; DE:HL = DE x BC
        ld bc,1                 ; + 65536 (half of 131072): rounding
        ex de,hl
        add hl,bc
        srl h                   ; / 131072 = the high word / 2
        rr l
        pop bc
        ret

; ---- mul16: DE:HL = DE x BC ----
mul16:
        ld hl,0
        ld a,16
mu_l:   add hl,hl
        rl e
        rl d
        jr nc,mu_n
        add hl,bc
        jr nc,mu_n
        inc de
mu_n:   dec a
        jr nz,mu_l
        ret

; ---- prtenths: HL (tenths, < 1000) as "dd.d" at DE ----
prtenths:
        push bc
        ld b,0                  ; tens of T
pt_10:  ld a,h                  ; HL >= 100?
        or a
        jr nz,pt_sub
        ld a,l
        cp 100
        jr c,pt_lt
pt_sub: push de
        ld de,100
        or a
        sbc hl,de
        pop de
        inc b
        jr pt_10
pt_lt:  ld c,0                  ; units of T
pt_u:   cp 10
        jr c,pt_out
        sub 10
        inc c
        jr pt_u
pt_out: push af                 ; A = the tenth
        ld a,b
        or a
        jr nz,pt_t
        ld a,0                  ; leading space
        jr pt_t1
pt_t:   add a,20h
pt_t1:  ld (de),a
        inc de
        ld a,c
        add a,20h
        ld (de),a
        inc de
        ld a,2Eh                ; '.'
        ld (de),a
        inc de
        pop af
        add a,20h
        ld (de),a
        inc de
        pop bc
        ret

; ---- prdec16: HL as 5 decimal digits (leading spaces) at DE ----
prdec16:
        push bc
        xor a                   ; no digit printed yet
        ld (pd_any),a
        ld bc,10000
        call pd_digit
        ld bc,1000
        call pd_digit
        ld bc,100
        call pd_digit
        ld bc,10
        call pd_digit
        ld a,l
        add a,20h
        ld (de),a
        inc de
        pop bc
        ret
pd_digit:
        ld a,0FFh
pd_l:   inc a
        or a
        sbc hl,bc
        jr nc,pd_l
        add hl,bc
        or a
        jr nz,pd_num
        ld a,(pd_any)
        or a
        jr nz,pd_zero
        ld (de),a               ; a leading space (A = 0)
        inc de
        ret
pd_zero:
        xor a
pd_num: add a,20h
        ld (de),a
        inc de
        ld a,1
        ld (pd_any),a
        ret

; ---- cell_addr: DE = VCHR + B * 40 + C ----
cell_addr:
        push hl
        ld l,b
        ld h,0
        add hl,hl               ; x 8
        add hl,hl
        add hl,hl
        push hl
        add hl,hl               ; x 32
        add hl,hl
        pop de
        add hl,de               ; x 40
        ld e,c
        ld d,0
        add hl,de
        ld de,VCHR
        add hl,de
        ex de,hl
        pop hl
        ret

; ---- prstr: the ASCII text at HL (20h-5Fh, 00h ends) as display codes at DE ----
prstr:
        ld a,(hl)
        or a
        ret z
        push hl
        sub 20h
        ld hl,asc2dc
        add a,l
        ld l,a
        jr nc,ps_1
        inc h
ps_1:   ld a,(hl)
        pop hl
        ld (de),a
        inc hl
        inc de
        jr prstr

; ---- the cases: reads and writes, each 4096 x 16 accesses; port 13h first (the base) ----
cases:  defw c_in13, c_in50, c_in51, c_out13, c_out50, c_out51

c_in13: ld de,4096
ci13:   rept 16
        in a,(P_NONE)
        endm
        dec de
        ld a,d
        or e
        jp nz,ci13
        ret

c_in50: ld de,4096
ci50:   rept 16
        in a,(UC_CMD)
        endm
        dec de
        ld a,d
        or e
        jp nz,ci50
        ret

c_in51: ld de,4096
ci51:   rept 16
        in a,(UC_DATA)
        endm
        dec de
        ld a,d
        or e
        jp nz,ci51
        ret

c_out13: ld de,4096
co13:   ld a,UC_STSR
        rept 16
        out (P_NONE),a
        endm
        dec de
        ld a,d
        or e
        jp nz,co13
        ret

c_out50: ld de,4096
co50:   ld a,UC_STSR
        rept 16
        out (UC_CMD),a
        endm
        dec de
        ld a,d
        or e
        jp nz,co50
        ret

c_out51: ld de,4096
co51:   ld a,UC_STSR
        rept 16
        out (UC_DATA),a
        endm
        dec de
        ld a,d
        or e
        jp nz,co51
        ret

texts:
        defb 0, 0, 'IOWAIT: WAIT STATES OF THE UNICARD PORTS', 0
        defb 2, 0, 'PORT ACCESS', 0
        defb 2, C_RUN1, 'RUN1', 0
        defb 2, C_RUN2, 'RUN2', 0
        defb 2, C_TACC, 'T/ACC', 0
        defb 2, C_WAIT, 'WAIT', 0
        defb ROW0+0, 0, '13H IN (NONE)', 0
        defb ROW0+1, 0, '50H IN STATUS', 0
        defb ROW0+2, 0, '51H IN DATA', 0
        defb ROW0+3, 0, '13H OUT (NONE)', 0
        defb ROW0+4, 0, '50H OUT STSR', 0
        defb ROW0+5, 0, '51H OUT DATA', 0
        defb 11, 0, 'RUN: TICKS OF THE 8253 COUNTER 1 (HSYNC,', 0
        defb 12, 0, '227.2 T) FOR 65536 ACCESSES', 0
        defb 13, 0, 'T/ACC: T AN ACCESS WITH THE LOOP (+1.5)', 0
        defb 14, 0, 'WAIT: T AN ACCESS MORE THAN ON PORT 13H', 0
        defb 24, 0, 'IOWAIT 1.0 (UC-UNIMGR)      RESET: EXIT', 0
        defb 0FFh

; ASCII 20h-5Fh -> MZ display code (as src/core/run.asm)
asc2dc:
        defb 00h, 61h, 62h, 63h, 64h, 65h, 66h, 67h, 68h, 69h, 6Bh, 6Ah, 2Fh, 2Ah, 2Eh, 2Dh    ; 20h  !"#$%&'()*+,-./
        defb 20h, 21h, 22h, 23h, 24h, 25h, 26h, 27h, 28h, 29h, 4Fh, 2Ch, 51h, 2Bh, 57h, 49h    ; 30h 0-9 :;<=>?
        defb 55h, 01h, 02h, 03h, 04h, 05h, 06h, 07h, 08h, 09h, 0Ah, 0Bh, 0Ch, 0Dh, 0Eh, 0Fh    ; 40h @A-O
        defb 10h, 11h, 12h, 13h, 14h, 15h, 16h, 17h, 18h, 19h, 1Ah, 52h, 59h, 54h, 0BEh, 0BFh  ; 50h P-Z [\]^_

pd_any: defb 0
ticks:  defs 2*2*NCASE          ; [run][case]
