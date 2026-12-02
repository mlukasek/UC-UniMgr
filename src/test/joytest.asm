; JOYTEST: the joysticks and the mice of the MZ-800 live (the author 2026-11-26: "napiš ho a mohl by ještě testovat i
; myš na joy portu, jako třeba používá hra Lemmings"; all three kinds of mouse).
;
;   JOY1, JOY2   ports F0h, F1h read with the strobe of their port low (8255 PA4, PA5, pin 8 COM) and high: the raw
;                byte and its bits up, down, left, right, fire 1, fire 2 (low = on; shown inverse while on).
;   ATARI        an Atari ST (Amiga) mouse in JOY1 or JOY2 (through an adapter: its +5 V is on pin 7, the MZ has it
;                on 5): quadrature on the direction lines, X = pins 2, 1 (down, up), Y = pins 3, 4 (left, right),
;                the buttons on fire 1 and fire 2. Counted from the strobe-low reads; move it slowly (a turn of the
;                loop is about 1 ms, a missed step is not counted).
;   MSX          an MSX mouse in JOY1 or JOY2 (SPACE: on, off; it toggles the strobe, which a joystick does not mind
;                but the other reads of that port do): after 3 ms quiet (the mouse starts again at its first
;                nibble) 4 edges of pin 8, after each a nibble on the direction lines: X high, X low, Y high,
;                Y low (8-bit deltas since the last read, as MSX: their sign as the mouse gives it), the buttons on
;                fire 1 and fire 2. All four nibbles Fh = no mouse there (nothing is counted).
;   UNICARD      the PS/2 mouse of the Unicard, port 71h (its firmware, interrupt.c iord70: an Atari mouse: bits 0-1
;                X, bits 2-3 Y in Gray code, a step a read towards the PS/2 delta; bits 4-5 the buttons, low = on).
;
; BREAK: the counters to 0. The end: RESET. Runs from any loader (Unicard Manager, the monitor): an MZF at 2000h, the
; MZ-700 mode screen; the 8255 is at E000h in the MZ-700 mode (its I/O ports D0h-D3h only in the MZ-800 mode), the
; joystick ports F0h, F1h answer in both.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

P_WF        equ 0CCh            ; GDG write format
P_RF        equ 0CDh            ; GDG read format
P_DMD       equ 0CEh            ; GDG display mode: 08h = MZ-700 mode
P_BANK1     equ 0E1h            ; in: CG-ROM and VRAM unmapped (as src/core/run.asm)
P_BANK4     equ 0E4h            ; out: the power-on map (ROM, VRAM at D000h, the 8255 at E000h)
P_JOY1      equ 0F0h
P_JOY2      equ 0F1h
P_UCMOUSE   equ 71h             ; Unicard: the PS/2 mouse as an Atari mouse
M_PA        equ 0E000h          ; 8255 PA: bits 0-3 the keyboard column, bit 4 the JOY1 strobe, bit 5 JOY2 (low = on)
M_PB        equ 0E001h          ; 8255 PB: the keyboard row (low = pressed)
PA_IDLE     equ 0FFh            ; the strobes high, no column
PA_JOY      equ 0CFh            ; both strobes low (as the core and the ROM's @JOYIN)
PA_J1       equ 0EFh            ; the JOY1 strobe low only
PA_J2       equ 0DFh            ; the JOY2 strobe low only
PA_BRK      equ 0F8h            ; column 8: BREAK is bit 7
PA_SPC      equ 0F6h            ; column 6: SPACE is bit 4

VCHR        equ 0D000h          ; characters (display codes), 40 x 25
VATR        equ 0D800h          ; their attributes
ATTR        equ 71h             ; white on blue
ATTR_ON     equ 17h             ; blue on white: a line or a button on

R_JOY1      equ 3               ; the rows
R_JOY2      equ 4
R_OFF       equ 5
R_AT1       equ 8
R_AT2       equ 9
R_MSX1      equ 12
R_MSX2      equ 13
R_MSXST     equ 11
R_UC        equ 16
C_BITS      equ 13              ; "UP DN LT RT F1 F2" in the joystick rows
C_X         equ 12              ; the counters' columns in the mouse rows
C_Y         equ 21
C_BTN       equ 30              ; "L R"
C_RAW       equ 35              ; the raw byte(s)

        org 2000h

start:
        di
        ld a,08h                ; MZ-700 mode
        out (P_DMD),a
        nop
        ld a,01h                ; WF, RF 01h before any write to the VRAM
        out (P_WF),a
        out (P_RF),a
        out (P_BANK4),a         ; ROM, VRAM at D000h, the 8255 at E000h
        in a,(P_BANK1)
        ld sp,2000h
        ld a,PA_IDLE
        ld (M_PA),a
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
        call clear
        call msx_text

; ---- the loop ----
loop:
        ld a,(msx_on)           ; the MSX mice first: after 3 ms quiet on pin 8
        or a
        jr z,lp_joy
        call wait3ms
        ld a,PA_J1
        ld ix,msx1
        call msx_read
        ld a,PA_J2
        ld ix,msx2
        call msx_read
lp_joy:
        ld a,PA_JOY             ; the joysticks: the strobes low, then high
        ld (M_PA),a
        nop
        nop
        in a,(P_JOY1)
        ld (joy1),a
        in a,(P_JOY2)
        ld (joy2),a
        ld a,PA_IDLE
        ld (M_PA),a
        nop
        nop
        in a,(P_JOY1)
        ld (off1),a
        in a,(P_JOY2)
        ld (off2),a
        ld a,(joy1)             ; the Atari mice from the strobe-low reads
        ld ix,at1
        call atari
        ld a,(joy2)
        ld ix,at2
        call atari
        ld b,4                  ; the Unicard mouse: a step a read
lp_uc:
        push bc
        in a,(P_UCMOUSE)
        ld (ucraw),a
        ld ix,uc
        call ucmouse
        pop bc
        djnz lp_uc
        call show
        call keys
        jp loop

; ---- keys: BREAK clears the counters, SPACE switches the MSX mice (on its press) ----
keys:
        ld a,PA_BRK
        ld (M_PA),a
        nop
        ld a,(M_PB)
        bit 7,a
        call z,clear
        ld a,PA_SPC
        ld (M_PA),a
        nop
        ld a,(M_PB)
        ld b,a
        ld a,PA_IDLE
        ld (M_PA),a
        ld a,b
        and 10h                 ; 0 = SPACE down
        ld b,a
        ld a,(spc_last)
        cp b
        ret z
        ld a,b
        ld (spc_last),a
        or a
        ret nz                  ; (released)
        ld a,(msx_on)
        xor 1
        ld (msx_on),a
        jp msx_text

clear:
        ld hl,counters
        ld de,counters+1
        ld bc,COUNTERS_LEN-1
        ld (hl),0
        ldir
        ret

; ---- atari: the strobe-low byte A of a port: its quadrature X (bits 1, 0 = pins 2, 1) and Y (bits 2, 3 = pins 3,
;      4) into the mouse IX (+0 X, +2 Y, +4 the last X state, +5 the last Y state) ----
atari:
        ld c,a
        and 03h                 ; X: A = bit 1, B = bit 0
        ld e,(ix+4)
        ld (ix+4),a
        call quad
        ld l,(ix+0)
        ld h,(ix+1)
        add hl,de
        ld (ix+0),l
        ld (ix+1),h
        ld a,c                  ; Y: A = bit 2, B = bit 3
        rrca
        rrca
        and 03h
        ld b,a                  ; (bits 3, 2 as bits 1, 0: swap them, A = pin 3)
        rrca
        and 01h
        ld d,a
        ld a,b
        add a,a
        and 02h
        or d
        ld e,(ix+5)
        ld (ix+5),a
        call quad
        ld l,(ix+2)
        ld h,(ix+3)
        add hl,de
        ld (ix+2),l
        ld (ix+3),h
        ret

; ---- ucmouse: the byte A of the port 71h: X Gray bits 0-1, Y Gray bits 2-3 into the mouse IX ----
ucmouse:
        ld c,a
        and 03h
        ld e,(ix+4)
        ld (ix+4),a
        call quad
        ld l,(ix+0)
        ld h,(ix+1)
        add hl,de
        ld (ix+0),l
        ld (ix+1),h
        ld a,c
        rrca
        rrca
        and 03h
        ld e,(ix+5)
        ld (ix+5),a
        call quad
        ld l,(ix+2)
        ld h,(ix+3)
        add hl,de
        ld (ix+2),l
        ld (ix+3),h
        ret

; ---- quad: DE = the step (+1, -1 or 0) from the state E to the state A (2 bits, Gray: 0 1 3 2 0 = +1) ----
quad:
        push hl
        ld d,a
        ld a,e
        and 03h
        add a,a
        add a,a
        or d
        ld e,a
        ld d,0
        ld hl,qtab
        add hl,de
        ld a,(hl)
        ld e,a
        ld d,0
        or a
        jp p,qd_pos
        dec d
qd_pos:
        pop hl
        ret
qtab:                           ; [old * 4 + new]: 0 1 3 2 0 up (+1), back down (-1), the same or a jump 0
        defb 0, 1, 0FFh, 0
        defb 0FFh, 0, 0, 1
        defb 1, 0, 0, 0FFh
        defb 0, 0FFh, 1, 0

; ---- msx_read: an MSX mouse in the port of the strobe value A (PA_J1, PA_J2) into IX (+0 X, +2 Y, +4 the nibbles
;      XH XL YH YL, +8 the buttons byte). Edges: low, high, low, high, a nibble after each ----
msx_read:
        ld (msx_pa),a
        ld hl,msx_nib
        ld b,2
mr_pair:
        push bc
        ld a,(msx_pa)           ; low
        ld (M_PA),a
        ld b,40                 ; (about 150 us: the first nibble needs the longest)
        call delay
        call msx_in
        ld (hl),a
        inc hl
        ld a,PA_IDLE            ; high
        ld (M_PA),a
        ld b,14                 ; (about 50 us)
        call delay
        call msx_in
        ld (hl),a
        inc hl
        pop bc
        djnz mr_pair
        ld hl,msx_nib           ; to IX+4..7, the buttons from the last read
        ld a,(hl)
        ld (ix+4),a
        inc hl
        ld a,(hl)
        ld (ix+5),a
        inc hl
        ld a,(hl)
        ld (ix+6),a
        inc hl
        ld a,(hl)
        ld (ix+7),a
        ld a,(msx_btn)
        ld (ix+8),a
        ld a,(ix+4)             ; all Fh: no mouse
        and (ix+5)
        and (ix+6)
        and (ix+7)
        cp 0Fh
        ret z
        ld a,(ix+4)             ; dx = XH XL
        add a,a
        add a,a
        add a,a
        add a,a
        or (ix+5)
        call sext
        ld l,(ix+0)
        ld h,(ix+1)
        add hl,de
        ld (ix+0),l
        ld (ix+1),h
        ld a,(ix+6)             ; dy = YH YL
        add a,a
        add a,a
        add a,a
        add a,a
        or (ix+7)
        call sext
        ld l,(ix+2)
        ld h,(ix+3)
        add hl,de
        ld (ix+2),l
        ld (ix+3),h
        ret
; msx_in: A = the nibble on the direction lines of the port (msx_pa), msx_btn = the whole byte
msx_in:
        ld a,(msx_pa)
        cp PA_J1
        jr nz,mi_2
        in a,(P_JOY1)
        jr mi_got
mi_2:
        in a,(P_JOY2)
mi_got:
        ld (msx_btn),a
        and 0Fh
        ret
; sext: DE = A sign-extended
sext:
        ld e,a
        ld d,0
        or a
        ret p
        dec d
        ret

; ---- delays (3.547 MHz): B x 13 T; wait3ms: 3 ms ----
delay:
        djnz delay
        ret
wait3ms:
        ld c,4
w3_c:
        ld b,0
w3_b:
        djnz w3_b               ; 256 x 13 T = 0.94 ms
        dec c
        jr nz,w3_c
        ret

; ---- show: the values to the screen ----
show:
        ld b,R_JOY1             ; the joysticks: raw, the bits inverse while on (low)
        ld c,9
        ld a,(joy1)
        call put_hex
        ld b,R_JOY1
        ld a,(joy1)
        call put_bits
        ld b,R_JOY2
        ld c,9
        ld a,(joy2)
        call put_hex
        ld b,R_JOY2
        ld a,(joy2)
        call put_bits
        ld b,R_OFF
        ld c,16
        ld a,(off1)
        call put_hex
        ld b,R_OFF
        ld c,23
        ld a,(off2)
        call put_hex
        ld b,R_AT1              ; the Atari mice: counters, the buttons of the strobe-low byte
        ld ix,at1
        ld a,(joy1)
        call put_mouse
        ld b,R_AT2
        ld ix,at2
        ld a,(joy2)
        call put_mouse
        ld a,(msx_on)
        or a
        jr z,sh_uc
        ld b,R_MSX1             ; the MSX mice: counters, buttons, the nibbles
        ld ix,msx1
        ld a,(ix+8)
        call put_mouse
        ld b,R_MSX1
        ld ix,msx1
        call put_nib
        ld b,R_MSX2
        ld ix,msx2
        ld a,(ix+8)
        call put_mouse
        ld b,R_MSX2
        ld ix,msx2
        call put_nib
sh_uc:
        ld b,R_UC               ; the Unicard mouse: counters, its buttons (bits 4, 5 as fire 1, 2), its raw byte
        ld ix,uc
        ld a,(ucraw)
        call put_mouse
        ld b,R_UC
        ld c,C_RAW+1
        ld a,(ucraw)
        jp put_hex

; put_mouse: row B: the counters of IX at C_X, C_Y; L and R inverse while bit 4 / bit 5 of A are low
put_mouse:
        push af
        push bc
        ld c,C_X
        call cell_addr
        ld l,(ix+0)
        ld h,(ix+1)
        call prsig
        pop bc
        push bc
        ld c,C_Y
        call cell_addr
        ld l,(ix+2)
        ld h,(ix+3)
        call prsig
        pop bc
        pop af
        ld c,C_BTN              ; L
        push af
        and 10h
        call put_on
        pop af
        ld c,C_BTN+2            ; R
        and 20h
        jp put_on

; put_nib: row B: the four nibbles of the MSX mouse IX at C_RAW ("XH XL YH YL" as 4 hex digits)
put_nib:
        ld c,C_RAW
        call cell_addr
        ld a,(ix+4)
        call hexdig
        ld a,(ix+5)
        call hexdig
        ld a,(ix+6)
        call hexdig
        ld a,(ix+7)
        jp hexdig

; put_bits: row B: the six labels from C_BITS (3 cells each) inverse while their bit of A is low
put_bits:
        ld c,C_BITS
        ld d,6
pb_bit:
        push af
        push de
        and 01h
        call put_on2
        pop de
        pop af
        rrca
        inc c
        inc c
        inc c
        dec d
        jr nz,pb_bit
        ret

; put_on: the cell B, C inverse when Z (the bit is low = on); put_on2: two cells
put_on:
        push af
        call cell_addr
        pop af
        ld a,ATTR
        jr nz,po_one
        ld a,ATTR_ON
po_one:
        ld hl,0800h
        add hl,de
        ld (hl),a
        ret
put_on2:
        push af
        call cell_addr
        pop af
        ld a,ATTR
        jr nz,po_two
        ld a,ATTR_ON
po_two:
        ld hl,0800h
        add hl,de
        ld (hl),a
        inc hl
        ld (hl),a
        ret

; put_hex: A as two hex digits at the row B, column C
put_hex:
        push af
        call cell_addr
        pop af
        push af
        rrca
        rrca
        rrca
        rrca
        call hexdig
        pop af
; hexdig: the low nibble of A as a hex digit (display code) to (DE)+
hexdig:
        and 0Fh
        cp 10
        jr nc,hd_af
        add a,20h               ; 0-9: 20h-29h
        jr hd_put
hd_af:
        sub 9                   ; A-F: 01h-06h
hd_put:
        ld (de),a
        inc de
        ret

; prsig: HL as a sign and 5 digits (display codes) at DE
prsig:
        ld a,h
        or a
        ld a,6Ah                ; '+' (display code)
        jp p,ps_plus
        ld a,h                  ; HL = -HL
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        inc hl
        ld a,2Ah                ; '-' (display code)
ps_plus:
        ld (de),a
        inc de
        ld bc,10000
        call ps_dig
        ld bc,1000
        call ps_dig
        ld bc,100
        call ps_dig
        ld bc,10
        call ps_dig
        ld a,l
        add a,20h
        ld (de),a
        inc de
        ret
ps_dig:
        ld a,20h-1
ps_sub:
        inc a
        or a
        sbc hl,bc
        jr nc,ps_sub
        add hl,bc
        ld (de),a
        inc de
        ret

; msx_text: "SPACE: MSX ON" or "OFF" at its row
msx_text:
        ld b,R_MSXST
        ld c,0
        call cell_addr
        ld hl,s_msxoff
        ld a,(msx_on)
        or a
        jr z,mt_put
        ld hl,s_msxon
mt_put:
        jp prstr

; ---- cell_addr: DE = VCHR + row B x 40 + column C ----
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

texts:
        defb 0, 0, 'JOYTEST: JOYSTICKS AND MICE, MZ-800', 0
        defb 1, 0, 'BREAK: COUNTERS TO 0  RESET: THE END', 0
        defb R_JOY1, 0, 'JOY1 F0H=', 0
        defb R_JOY1, C_BITS, 'UP DN LT RT F1 F2', 0
        defb R_JOY2, 0, 'JOY2 F1H=', 0
        defb R_JOY2, C_BITS, 'UP DN LT RT F1 F2', 0
        defb R_OFF, 0, 'STROBE HIGH F0H=', 0
        defb R_OFF, 19, 'F1H=', 0
        defb 7, 0, 'ATARI MOUSE X        Y        BTN', 0
        defb R_AT1, 0, 'IN JOY1', 0
        defb R_AT1, C_BTN, 'L R', 0
        defb R_AT2, 0, 'IN JOY2', 0
        defb R_AT2, C_BTN, 'L R', 0
        defb R_MSX1, 0, 'MSX IN JOY1', 0
        defb R_MSX1, C_BTN, 'L R', 0
        defb R_MSX2, 0, 'MSX IN JOY2', 0
        defb R_MSX2, C_BTN, 'L R', 0
        defb 15, 0, 'UNICARD MOUSE (PS/2, PORT 71H)     RAW', 0
        defb R_UC, 0, 'PORT 71H', 0
        defb R_UC, C_BTN, 'L R', 0
        defb 18, 0, 'ATARI: QUADRATURE ON THE JOY LINES,', 0
        defb 19, 0, ' X PIN 2 1, Y PIN 3 4 (MOVE SLOWLY)', 0
        defb 20, 0, 'MSX: STROBE PIN 8, 4 NIBBLES XH XL YH', 0
        defb 21, 0, ' YL (RAW AT RIGHT); FFFF = NO MOUSE', 0
        defb 22, 0, 'UNICARD: THE PS/2 MOUSE OF THE CARD', 0
        defb 24, 0, 'UC-UNIMGR 3.0 TEST, GPL-3.0', 0
        defb 0FFh
s_msxon:
        defb 'MSX MICE (SPACE: OFF)              NIBS', 0
s_msxoff:
        defb 'MSX OFF (SPACE: ON; IT TOGGLES PIN 8)  ', 0

asc2dc:
        defb 00h, 61h, 62h, 63h, 64h, 65h, 66h, 67h, 68h, 69h, 6Bh, 6Ah, 2Fh, 2Ah, 2Eh, 2Dh    ; 20h  !"#$%&'()*+,-./
        defb 20h, 21h, 22h, 23h, 24h, 25h, 26h, 27h, 28h, 29h, 4Fh, 2Ch, 51h, 2Bh, 57h, 49h    ; 30h 0-9 :;<=>?
        defb 55h, 01h, 02h, 03h, 04h, 05h, 06h, 07h, 08h, 09h, 0Ah, 0Bh, 0Ch, 0Dh, 0Eh, 0Fh    ; 40h @A-O
        defb 10h, 11h, 12h, 13h, 14h, 15h, 16h, 17h, 18h, 19h, 1Ah, 52h, 59h, 54h, 0BEh, 0BFh  ; 50h P-Z [\]^_

msx_on:     defb 0
spc_last:   defb 10h
msx_pa:     defb 0
msx_btn:    defb 0FFh
msx_nib:    defs 4
joy1:       defb 0FFh
joy2:       defb 0FFh
off1:       defb 0FFh
off2:       defb 0FFh
ucraw:      defb 0FFh
counters:                       ; each mouse: X, Y (2 B each), its last X, Y states / the MSX nibbles, the buttons
at1:        defs 9
at2:        defs 9
msx1:       defs 9
msx2:       defs 9
uc:         defs 9
COUNTERS_LEN equ $-counters
