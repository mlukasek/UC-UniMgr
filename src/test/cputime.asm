; CPUTIME: how long OpenCPU code (ARM, Cortex-M4) runs on the Unicard mk3b, against the emulator (docs/hw-otazky.md 46).
;
; Uploads src/test/cputime_arm.bin (kernels with known loops: ALU, memory, FPU, divide, compiled code; built by
; tools/cputime_arm.py) into SRAM3 of the card (CAh, CBh), then for each kernel writes its loop count to PARAM and
; calls it (CDh): the card runs the code in its main loop, the data port 51h reads CDh until it returns. The time
; from the call to the first other value in ticks of the 8253 counter 1 (its clock is the HSYNC of the GDG: one tick
; = one TV line = 64 us). Each kernel twice in the MZ-700 mode (the card draws text on its VGA) and twice in the
; 320 x 200 16-colour mode of UniDoom (DMD 02h; the screen shows the VRAM meanwhile). EMPTY is the call alone.
; The same program in the emulator shows its estimate. The card's cycles at 168 MHz an iteration =
; (ticks - EMPTY) * 64 us * 168 MHz / loops.
;
; Runs from any loader: an MZF at 2000h, the MZ-700 mode screen. Ends in a loop: RESET.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "cputime_arm.inc"

P_WF        equ 0CCh
P_RF        equ 0CDh
P_DMD       equ 0CEh            ; 08h = MZ-700 mode, 02h = 320 x 200 16 colours
P_BANK1     equ 0E1h
P_BANK4     equ 0E4h
M_CT1       equ 0E005h          ; 8253 in the MZ-700 mode: memory E004h-E007h
M_CTC       equ 0E007h
P_CT1       equ 0D5h            ; 8253 in the MZ-800 mode: ports D4h-D7h
P_CTC       equ 0D7h
UC_CMD      equ 50h
UC_DATA     equ 51h
UC_RESET    equ 00h
UC_STSR     equ 03h
UC_CPUADDR  equ 0CAh
UC_CPUWRITE equ 0CBh
UC_CPUCALL  equ 0CDh

VCHR        equ 0D000h
ATTR        equ 71h
NK          equ 6               ; kernels
ROW0        equ 4
C_A1        equ 11              ; columns: MZ-700 mode run 1, run 2; 320 x 200 run 1, run 2
C_A2        equ 18
C_B1        equ 25
C_B2        equ 32

        org 2000h

start:
        di
        ld sp,2000h
        call screen700
        ld hl,texts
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
        inc hl
        jr tx_next
tx_done:

        ld a,74h                ; 8253 counter 1: mode 2, count 0 = 65536, free running (MZ-700 mode: memory)
        ld (M_CTC),a
        xor a
        ld (M_CT1),a
        ld (M_CT1),a
        ld a,UC_RESET
        out (UC_CMD),a
        ld hl,CT_ARM_BASE_LO    ; upload the kernels
        ld de,CT_ARM_BASE_HI
        call cpu_addr
        call status
        bit 7,a
        jp nz,no_opencpu
        ld hl,arm_bin
        ld bc,CT_ARM_SIZE
up_loop:
        ld a,UC_CPUWRITE
        out (UC_CMD),a
        ld a,(hl)
        out (UC_DATA),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,up_loop

        ld ix,ticks             ; [mode][run][kernel]
        xor a                   ; the MZ-700 mode
        ld (mode),a
        call run_set
        call run_set
        ld a,02h                ; 320 x 200, 16 colours (the screen shows the VRAM meanwhile)
        out (P_DMD),a
        ld a,1
        ld (mode),a
        call run_set
        call run_set
        call screen_back

        ld b,0                  ; the results: a line a kernel
r_line:
        push bc
        ld c,0                  ; the column set: A1 A2 B1 B2
r_col:
        push bc
        ld l,c                  ; HL = &ticks[c][b] = ticks + (c * NK + b) * 2
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de               ; c * 3
        add hl,hl               ; c * 6 (NK)
        ld e,b
        ld d,0
        add hl,de
        add hl,hl
        ld de,ticks
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push hl                 ; the ticks
        ld a,b                  ; the cell: row ROW0 + b, column cols[c]
        add a,ROW0
        ld b,a
        ld a,c
        add a,a
        ld e,a
        ld d,0
        ld hl,cols
        add hl,de
        ld c,(hl)
        call cell_addr
        pop hl
        call prdec16
        pop bc
        inc c
        ld a,c
        cp 4
        jr c,r_col
        pop bc
        inc b
        ld a,b
        cp NK
        jr c,r_line
done:   jr done

no_opencpu:
        ld b,ROW0
        ld c,0
        call cell_addr
        ld hl,s_noocpu
        call prstr
        jr done

; ---- screen ----
screen700:
        ld a,08h                ; MZ-700 mode
        out (P_DMD),a
        nop
        ld a,01h
        out (P_WF),a
        out (P_RF),a
        out (P_BANK4),a         ; ROM, VRAM at D000h
        in a,(P_BANK1)
        ld hl,VCHR
        ld de,VCHR+1
        ld bc,0800h
        ld (hl),0
        ldir
        ld bc,07FFh
        ld (hl),ATTR
        ldir
        ret

screen_back:
        ld a,08h
        out (P_DMD),a
        nop
        ld a,01h
        out (P_WF),a
        out (P_RF),a
        ret

; ---- the card ----
status:                         ; A = status byte 0
        ld a,UC_STSR
        out (UC_CMD),a
        in a,(UC_CMD)
        ret

cpu_addr:                       ; CAh: the address DE:HL
        ld a,UC_CPUADDR
        out (UC_CMD),a
        ld a,l
        out (UC_DATA),a
        ld a,h
        out (UC_DATA),a
        ld a,e
        out (UC_DATA),a
        ld a,d
        out (UC_DATA),a
        ret

; one set: every kernel once, ticks to (IX) onwards
run_set:
        ld hl,kernels
        ld b,NK
rs_next:
        push bc
        push hl
        ld e,(hl)               ; the loop count (32 bits) into PARAM
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        ld hl,0FF00h
        ld de,2002h
        call cpu_addr
        pop de
        ld a,UC_CPUWRITE
        out (UC_CMD),a
        ld a,e
        out (UC_DATA),a
        ld a,UC_CPUWRITE
        out (UC_CMD),a
        ld a,d
        out (UC_DATA),a
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,UC_CPUWRITE
        out (UC_CMD),a
        ld a,e
        out (UC_DATA),a
        ld a,UC_CPUWRITE
        out (UC_CMD),a
        ld a,d
        out (UC_DATA),a
        ld e,(hl)               ; the entry DE:HL
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,e
        ld e,a
        ld a,h
        ld h,d
        ld d,a
        push hl
        push de
        call ct_start
        pop de
        pop hl
        ld a,UC_CPUCALL
        out (UC_CMD),a
        ld a,l
        out (UC_DATA),a
        ld a,h
        out (UC_DATA),a
        ld a,e
        out (UC_DATA),a
        ld a,d
        out (UC_DATA),a
rs_poll:
        in a,(UC_DATA)
        cp 0CDh
        jr z,rs_poll
        call ct_read
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        pop hl
        ld de,8                 ; next kernel record
        add hl,de
        pop bc
        djnz rs_next
        ret

; the 8253 counter 1 runs freely (65536 ticks, 4.2 s a turn): a time = the difference of two readings
ct_start:
        call ct_raw
        ld (ct0),hl
        ret

ct_read:                        ; HL = ticks since ct_start (it counts down)
        call ct_raw
        ex de,hl
        ld hl,(ct0)
        or a
        sbc hl,de
        ret

ct_raw:                         ; HL = counter 1 (latched)
        ld a,(mode)
        or a
        jr nz,ctr_io
        ld a,40h
        ld (M_CTC),a
        ld a,(M_CT1)
        ld l,a
        ld a,(M_CT1)
        ld h,a
        ret
ctr_io: ld a,40h
        out (P_CTC),a
        in a,(P_CT1)
        ld l,a
        in a,(P_CT1)
        ld h,a
        ret

; ---- printing (as src/test/iowait.asm) ----
prdec16:
        push bc
        xor a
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
        ld (de),a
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

cell_addr:                      ; DE = VCHR + B * 40 + C
        push hl
        ld l,b
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        add hl,hl
        add hl,hl
        pop de
        add hl,de
        ld e,c
        ld d,0
        add hl,de
        ld de,VCHR
        add hl,de
        ex de,hl
        pop hl
        ret

prstr:                          ; ASCII at HL (20h-5Fh, 00h ends) as display codes at DE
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

; ---- data ----
; a kernel: the loop count (32 bits), the entry (32 bits, Thumb)
kernels:
        defw 1, 0, K_EMPTY_LO, K_EMPTY_HI
        defw 16960, 15, K_ALU_LO, K_ALU_HI          ; 1 000 000
        defw 41248, 7, K_MEM_LO, K_MEM_HI           ; 500 000
        defw 41248, 7, K_FPU_LO, K_FPU_HI           ; 500 000
        defw 37856, 4, K_DIV_LO, K_DIV_HI           ; 300 000
        defw 300, 0, K_MIX_LO, K_MIX_HI             ; 300 x armtest_run

cols:   defw C_A1, C_A2, C_B1, C_B2

texts:
        defb 0, 0, 'CPUTIME: OPENCPU (ARM) TIME ON THE CARD', 0
        defb 1, 0, 'TICKS OF 64 US (8253 ON HSYNC)', 0
        defb 2, 9, 'MZ-700 MODE   320X200 16C', 0
        defb 3, 0, 'KERNEL', 0
        defb 3, 12, 'RUN1   RUN2   RUN1   RUN2', 0
        defb ROW0+0, 0, 'EMPTY', 0
        defb ROW0+1, 0, 'ALU 1M', 0
        defb ROW0+2, 0, 'MEM 500K', 0
        defb ROW0+3, 0, 'FPU 500K', 0
        defb ROW0+4, 0, 'DIV 300K', 0
        defb ROW0+5, 0, 'MIX 300', 0
        defb 11, 0, 'ALU: 6 INSTR, MEM: 8 (3 LOADS 2 STORES)', 0
        defb 12, 0, 'FPU: VMLA VADD VMUL VSUB + 2, DIV: UDIV', 0
        defb 13, 0, 'SDIV + 3, MIX: COMPILED (ARMTEST_RUN)', 0
        defb 24, 0, 'CPUTIME 1.0 (UC-UNIMGR)     RESET: EXIT', 0
        defb 0FFh

s_noocpu: defb 'NO OPENCPU ON THIS CARD (CAH: ERROR)', 0

asc2dc:
        defb 00h, 61h, 62h, 63h, 64h, 65h, 66h, 67h, 68h, 69h, 6Bh, 6Ah, 2Fh, 2Ah, 2Eh, 2Dh
        defb 20h, 21h, 22h, 23h, 24h, 25h, 26h, 27h, 28h, 29h, 4Fh, 2Ch, 51h, 2Bh, 57h, 49h
        defb 55h, 01h, 02h, 03h, 04h, 05h, 06h, 07h, 08h, 09h, 0Ah, 0Bh, 0Ch, 0Dh, 0Eh, 0Fh
        defb 10h, 11h, 12h, 13h, 14h, 15h, 16h, 17h, 18h, 19h, 1Ah, 52h, 59h, 54h, 0BEh, 0BFh

pd_any: defb 0
mode:   defb 0
ct0:    defw 0
ticks:  defs 2*4*NK

arm_bin:
        incbin "cputime_arm.bin"
