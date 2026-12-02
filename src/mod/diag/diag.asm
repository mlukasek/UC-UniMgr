; Module DIAG: the diagnostic screen (CTRL+D in the browser, Help menu): the display mode, the attributes, the whole
; font and the code of the last key; M, Q, E open a message, a question, an input line (the core's dialogs), P a window
; of progress bars (API_PBAR: 0, 7, 50, 99 and 100 %).
; Out of the core since 2026-11-13 (its room below 6000h).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

GRID_ROW    equ 6
GRID_COL    equ 6
KEY_ROW     equ 23
TXT         equ 6000h           ; the key line (work area)

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_NONE, 04h, 0       ; the key 04h = CTRL+D; in no menu (the author 2026-12-01: a development tool)
        defw mod_end-MOD_BASE
        defw dg_run, 0
        defw 0
        defb 'Diagnostics'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

; ---- dg_run: the screen, then keys until ESC ----
dg_run:
        ld hl,dg_repaint
        call API_BASE
        call dg_repaint
dg_loop:
        call API_GETKEY
        jr c,dg_shown
        cp 1Bh
        ret z                   ; ESC: back to the browser
        cp 'm'
        jr z,dg_msg
        cp 'q'
        jr z,dg_ask
        cp 'e'
        jr z,dg_edit
        cp 'p'
        jr z,dg_bars
        or a                    ; CF = 0: a character
dg_shown:
        call dg_show
        jr dg_loop

dg_msg:
        ld hl,s_msg
        call API_MSG            ; Out: the key that closed it
        jr dg_shown
dg_ask:
        ld hl,s_ask
        call API_YESNO
        ld a,'Y'
        jr nc,dg_shown
        ld a,'N'
        or a                    ; CF = 0: shown as a character
        jr dg_shown
dg_bars:
        ld ix,pb_win
        call API_WIN_OPEN
        call API_GETKEY
        call API_WIN_CLOSE
        ld a,'P'
        or a
        jr dg_shown

PB_W        equ 44
pb_win:
        defb 8, 0+(80-PB_W)/2, 8, PB_W
        defw s_pb_t, pb_draw
pb_draw:                        ; IX = the window: a bar a row
        ld hl,pb_vals
        ld d,1
pbd_row:
        push hl
        push de
        ld e,0                  ; (win_goto: inside the frame and its space)
        call API_WIN_GOTO
        pop de
        pop hl
        ld a,(hl)
        inc hl
        push hl
        push de
        ld b,PB_W-4
        call API_PBAR
        pop de
        pop hl
        inc d
        ld a,d
        cp 6
        jr c,pbd_row
        ret
pb_vals:
        defb 0, 7, 50, 99, 100

dg_edit:
        ld de,KEY_ROW*256+40
        ld hl,edbuf
        ld bc,30*256+20
        call API_INPUT
        ld a,'+'
        jr nc,dg_shown
        ld a,'-'
        or a
        jr dg_shown

; ---- dg_show: "Key: 61 'a'" (CF = 0) or "Key: special 12" (CF = 1, the code A) on the key row ----
dg_show:
        ld de,TXT
        push af
        ld hl,s_key
        jr nc,dsh_char
        ld hl,s_special
dsh_char:
        call API_STRCPY
        pop af
        push af
        call API_HEX2
        pop af
        jr c,dsh_end
        cp ' '
        jr c,dsh_end
        ex de,hl
        ld (hl),' '
        inc hl
        ld (hl),27h
        inc hl
        ld (hl),a
        inc hl
        ld (hl),27h
        inc hl
        ex de,hl
dsh_end:
        xor a
        ld (de),a
        ld de,KEY_ROW*256+1
        call API_GOTO
        ld hl,TXT
        ld b,30
        jp API_PUTSN

; ---- dg_repaint: the whole screen (API_BASE) ----
dg_repaint:
        call API_CLS
        ld a,A_REV              ; the header (the clock at its end) and the keys
        call API_ATTR
        ld de,0
        call API_GOTO
        ld hl,s_head
        ld b,72
        call API_PUTSN
        ld de,24*256
        call API_GOTO
        ld hl,s_status
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        call API_CLOCK
        ld de,4*256+1           ; the display mode
        call API_GOTO
        ld hl,s_disp
        call API_PUTS
        call API_INFO
        ld de,CI_COLOR
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        or a
        ld hl,s_mono
        jr z,dr_disp
        ld hl,s_color
dr_disp:
        call API_PUTS
        ld de,4*256+50          ; the attribute samples
        call API_GOTO
        ld bc,4*256+A_NORM
dr_attr:
        ld a,c
        call API_ATTR
        ld hl,s_attr
        call API_PUTS
        inc c
        djnz dr_attr
        ld a,A_NORM
        call API_ATTR
        ld de,0+(GRID_ROW-1)*256+GRID_COL   ; the grid's header 0 1 ... F (0+: pasmo, no leading bracket)
        call API_GOTO
        ld c,0
dr_head:
        ld a,c
        call dg_digit
        ld a,' '
        call API_PUTC
        inc c
        ld a,c
        cp 16
        jr nz,dr_head
        ld c,0                  ; 16 rows of 16 glyphs: "Nx  " and the glyphs
dr_row:
        ld a,c
        add a,GRID_ROW
        ld d,a
        ld e,GRID_COL-4
        call API_GOTO
        ld a,c
        call dg_digit
        ld a,'x'
        call API_PUTC
        ld a,' '
        call API_PUTC
        ld a,' '
        call API_PUTC
        ld a,c
        rlca
        rlca
        rlca
        rlca
        ld e,a                  ; the row's first code
        ld b,16
dr_glyph:
        ld a,e
        call API_PUTC
        ld a,' '
        call API_PUTC
        inc e
        djnz dr_glyph
        inc c
        ld a,c
        cp 16
        jr nz,dr_row
        ret

; dg_digit: the hex digit of A (0-15). Keeps BC, DE, HL
dg_digit:
        add a,'0'
        cp '9'+1
        jr c,dd_put
        add a,'A'-'9'-1
dd_put:
        jp API_PUTC

s_head:
        defb ' Diagnostics: font and keyboard', 0
s_status:
        defb ' M message, Q question, E input line, P progress bars, ESC back', 0
s_disp:
        defb 'Display: ', 0
s_mono:
        defb '640x200 mono', 0
s_color:
        defb '640x200 4 colours (VRAM extension)', 0
s_attr:
        defb ' Attr ', 0
s_key:
        defb 'Key: ', 0
s_special:
        defb 'Key: special ', 0
s_msg:
        defb 'Unicard Manager 3.0', 0Dh, 'Message box test.', 0Dh, 'Press any key.', 0
s_ask:
        defb 'Really?', 0
s_pb_t:
        defb 'Progress', 0
edbuf:
        defb '192.168.1.10', 0
        defs 20

mod_end:
