; SHARPASC: the Sharp ASCII codes 20h-FFh as the MZ-800 itself shows them (the MZ-700 mode, the monitor's ?ADCN), to be
; compared with the manager's viewer (SHIFT+A, Sharp ASCII in the machine's font) on /UCTEST/SHARPASC.TXT: the same bytes
; in the same places (the author 2026-12-01: "nemame nejaky vhodny testovaci obraz, ktery by bylo s cim porovnat?").
; Rows 2-15 of the screen: "2X " .. "FX ", then the 16 codes of the row, each followed by a space. The viewer has its own
; copy of the table !ADCN (src/mod/view/view.asm adcn); here the ROM converts, so a wrong place in that copy shows.
; The end: reset.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

P_WF        equ 0CCh            ; GDG write format
P_RF        equ 0CDh            ; GDG read format
P_DMD       equ 0CEh            ; GDG display mode: 08h = MZ-700 mode
P_BANK1     equ 0E1h            ; in: CG-ROM and VRAM unmapped (as src/core/run.asm)
P_BANK4     equ 0E4h            ; out: the power-on map (ROM, VRAM at D000h, the 8255 at E000h)
ADCN        equ 0BB9h           ; the monitor's ?ADCN: A = Sharp ASCII -> A = display code (the table !ADCN, 0A92h)

VCHR        equ 0D000h          ; characters (display codes), 40 x 25
VATR        equ 0D800h          ; their attributes
ATTR        equ 71h             ; white on blue
ATTR_HEAD   equ 17h             ; blue on white: the title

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
        ld sp,10F0h
        ld hl,VCHR              ; the screen: blank, white on blue
        ld de,VCHR+1
        ld bc,1000-1
        ld (hl),0
        ldir
        ld hl,VATR
        ld de,VATR+1
        ld bc,1000-1
        ld (hl),ATTR
        ldir
        ld de,VCHR              ; the title (row 0) and the note (rows 17-21)
        ld hl,s_title
        call puts
        ld hl,VATR
        ld b,40
st_head:
        ld (hl),ATTR_HEAD
        inc hl
        djnz st_head
        ld de,VCHR+17*40
        ld hl,s_note
        call puts
        ld de,VCHR+18*40
        ld hl,s_note2
        call puts
        ld de,VCHR+19*40
        ld hl,s_note3
        call puts
        ld de,VCHR+21*40
        ld hl,s_end
        call puts
        ld c,20h                ; C = the code
        ld hl,VCHR+2*40         ; HL = the row's start
st_row:
        push hl
        ex de,hl
        ld a,c                  ; "2X "
        rrca
        rrca
        rrca
        rrca
        and 0Fh
        call hexdig
        call putc
        ld a,'X'
        call putc
        ld a,' '
        call putc
        ld b,16
st_code:
        ld a,c
        call ADCN
        ld (de),a
        inc de
        inc de                  ; (the space after it: blank already)
        inc c
        djnz st_code
        pop hl
        ld de,40
        add hl,de
        ld a,c
        or a
        jr nz,st_row            ; (to FFh)
        jr $                    ; (the end: reset)

; puts: the 00h-ended ASCII text HL to the screen from DE (through ?ADCN)
puts:
        ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts

; putc: the ASCII A to the screen at DE (through ?ADCN), DE + 1. Keeps BC, HL
putc:
        push bc
        push hl
        call ADCN
        pop hl
        pop bc
        ld (de),a
        inc de
        ret

; hexdig: A (0-15) -> '0'-'9', 'A'-'F'
hexdig:
        add a,'0'
        cp '9'+1
        ret c
        add a,'A'-'9'-1
        ret

s_title:
        defb ' SHARP ASCII 20H-FFH (MONITOR ?ADCN)', 0
s_note:
        defb 'THE SAME BYTES: /UCTEST/SHARPASC.TXT', 0
s_note2:
        defb 'IN THE MANAGER: CR ON IT, THEN SHIFT+A', 0
s_note3:
        defb '(SHARP ASCII IN THE MACHINE', 27h, 'S FONT).', 0
s_end:
        defb 'RESET: THE END   UC-UNIMGR 3.0 TEST', 0
