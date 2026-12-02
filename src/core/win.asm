; Windows and dialogs.
;
; A window is a frame with a title over the screen, cleared inside. The screen below is not saved (no memory for
; it): closing a window repaints the base screen (ui_base, set by its owner, e.g. the file browser) and the
; windows still open, in order (win_repaint). A window is described by 8 bytes in the caller's memory:
;   +0 row, +1 column, +2 height, +3 width (frame included), +4 title (00h-ended, 0 = none),
;   +6 routine that draws the contents (0 = none; called with IX = the descriptor)

WIN_MAX     equ 4
W_ROW       equ 0
W_COL       equ 1
W_H         equ 2
W_W         equ 3
W_TITLE     equ 4
W_DRAW      equ 6

; box characters (CP852, glyphs from the CG-ROM / data/glyphs.txt)
BX_H        equ 0C4h            ; single
BX_V        equ 0B3h
BX_TL       equ 0DAh
BX_TR       equ 0BFh
BX_BL       equ 0C0h
BX_BR       equ 0D9h
BX_DH       equ 0CDh            ; double
BX_DV       equ 0BAh
BX_DTL      equ 0C9h
BX_DTR      equ 0BBh
BX_DBL      equ 0C8h
BX_DBR      equ 0BCh

; ---- ui_getkey: wait for a key, running the idle tasks (clock) meanwhile. Out: A, CF as kbd_poll ----
ui_getkey:
        call frame_wait
        call kbd_scan
        call clock_tick
        call fx_step
        call kbd_poll
        jr z,ui_getkey
        ret

; ---- ui_key: one frame, then the key if one was pressed. Out: Z = no key, else A and CF as ui_getkey.
;      Without the clock: it asks the card, which may be busy with a command in the background (COPY) ----
ui_key:
        call frame_wait
        call kbd_scan
        jp kbd_poll

; ---- win_open: open the window IX (draw it, push it on the window stack). CF = 1: too many windows ----
win_open:
        ld a,(win_cnt)
        cp WIN_MAX
        ccf
        ret c
        ld l,a
        ld h,0
        add hl,hl
        ld de,win_stack
        add hl,de
        push ix
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc a
        ld (win_cnt),a
        call win_draw
        or a
        ret

; wc_clear: the place of the window IX cleared, only it: what the module left beside it stays (2026-12-02: the
; module fav switching its lists cleared the whole rows, the browser beside its window went blank)
wc_clear:
        ld a,(scr_attr)
        push af
        ld a,A_NORM
        ld (scr_attr),a
        ld d,(ix+W_ROW)
        ld c,(ix+W_H)
wcc_row:
        ld e,(ix+W_COL)
        call scr_goto
        ld b,(ix+W_W)
        call scr_spaces
        inc d
        dec c
        jr nz,wcc_row
        pop af
        ld (scr_attr),a
        ret

; ---- win_close: close the top window and repaint the screen below. Over the browser (or the blank screen of a
;      module) only the rows the window covered, and only the windows still open that reach into them; over
;      another base screen all of it ----
win_close:
        ld a,(win_cnt)
        or a
        ret z
        dec a
        ld (win_cnt),a
        add a,a                 ; the closed window: its rows D..E
        ld l,a
        ld h,0
        ld de,win_stack
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        pop ix
        ld a,(ix+W_ROW)
        ld d,a
        add a,(ix+W_H)
        dec a
        ld e,a
        ld (wr_rows),de
        ld hl,(ui_base)
        push hl
        ld bc,br_repaint
        or a
        sbc hl,bc
        pop hl
        jr z,wc_browser
        ld bc,mod_blank
        or a
        sbc hl,bc
        jr nz,wr_base           ; a module's screen: its routine with the rows D..E
        call wc_clear           ; the blank screen of a module: the window's place cleared
        jr wc_windows
wc_browser:
        call br_repaint_rows
wc_windows:
        ld a,(win_cnt)          ; the windows still open that reach into the rows
        or a
        ret z
        ld b,a
        ld hl,win_stack
wc_next:
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        pop ix
        ld de,(wr_rows)         ; E = last, D = first
        ld a,(ix+W_ROW)
        cp e
        jr z,wc_draw
        jr nc,wc_skip           ; below the rows
        add a,(ix+W_H)
        dec a
        cp d
        jr c,wc_skip            ; above them
wc_draw:
        call win_draw
wc_skip:
        pop hl
        pop bc
        djnz wc_next
        ret

; ---- win_repaint: base screen (ui_base) and all open windows. The base screen's routine gets the rows D..E to
;      draw (all: 0..24; after a window closed: its rows; it may draw more) ----
win_repaint:
        ld de,ROWS-1
wr_base:
        ld hl,(ui_base)
        ld a,h
        or l
        call nz,call_hl
        ld a,(win_cnt)
        or a
        ret z
        ld b,a
        ld hl,win_stack
wr_next:
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        pop ix
        call win_draw
        pop hl
        pop bc
        djnz wr_next
        ret

call_hl:
        jp (hl)

; ---- win_draw: frame (double lines), title, cleared inside, then the contents routine ----
win_draw:
        ld a,(scr_attr)
        push af
        ld a,A_NORM
        ld (scr_attr),a
        ld d,(ix+W_ROW)
        ld e,(ix+W_COL)
        call scr_goto
        ld b,(ix+W_W)           ; top line
        dec b
        dec b
        ld hl,BX_DTL*256+BX_DTR
        ld a,BX_DH
        call put_edge
        ld c,(ix+W_H)           ; middle lines
        dec c
        dec c
wd_mid:
        inc d
        call scr_goto
        ld b,(ix+W_W)
        dec b
        dec b
        ld hl,BX_DV*256+BX_DV
        ld a,' '
        call put_edge
        dec c
        jr nz,wd_mid
        inc d                   ; bottom line
        call scr_goto
        ld b,(ix+W_W)
        dec b
        dec b
        ld hl,BX_DBL*256+BX_DBR
        ld a,BX_DH
        call put_edge
        ld l,(ix+W_TITLE)       ; title in the top line: " title "
        ld h,(ix+W_TITLE+1)
        ld a,h
        or l
        jr z,wd_contents
        ld d,(ix+W_ROW)
        ld e,(ix+W_COL)
        inc e
        inc e
        call scr_goto
        ld a,A_HI
        ld (scr_attr),a
        ld a,' '
        call scr_putc
        call scr_puts
        ld a,' '
        call scr_putc
        ld a,A_NORM
        ld (scr_attr),a
wd_contents:
        ld l,(ix+W_DRAW)
        ld h,(ix+W_DRAW+1)
        ld a,h
        or l
        call nz,call_hl
        pop af
        ld (scr_attr),a
        ret

; ---- put_rep: B (0-80) times the character A at the cursor, one pass of scr_draw. Keeps A, C, DE, HL ----
put_rep:
        inc b
        dec b
        ret z
        push hl
        push de
        push bc
        ld hl,linebuf
pr_fill:
        ld (hl),a
        inc hl
        djnz pr_fill
        pop bc
        push bc
        push af
        ld hl,linebuf
        call scr_draw
        pop af
        pop bc
        pop de
        pop hl
        ret

; ---- put_edge: the character H, B (0-78) times A, the character L at the cursor in one pass (a frame line).
;      Keeps C, DE ----
put_edge:
        push de
        push bc
        ld de,linebuf
        ld c,a
        ld a,h
        ld (de),a
        inc de
        ld a,b
        or a
        jr z,pe_right
        ld a,c
pe_fill:
        ld (de),a
        inc de
        djnz pe_fill
pe_right:
        ld a,l
        ld (de),a
        pop bc
        push bc
        inc b
        inc b
        ld hl,linebuf
        call scr_draw
        pop bc
        pop de
        ret

; ---- win_goto: cursor to row D, column E inside the window IX (0, 0 = first cell inside the frame) ----
win_goto:
        ld a,d
        add a,(ix+W_ROW)
        inc a
        ld d,a
        ld a,e
        add a,(ix+W_COL)
        inc a
        inc a                   ; one space after the frame
        ld e,a
        jp scr_goto

; ---- dlg_msg: message box with the text HL (lines ended by 0Dh, the text by 00h), waits for a key.
;      Out: A, CF = the key ----
dlg_msg:
        ld de,0
        call dlg_open
dm_key:
        call ui_getkey
        push af
        call win_close
        pop af
        ret

; ---- dlg_yesno: the text HL and "Y/N". Out: CF = 0 Yes (Y, CR on Yes), CF = 1 No (N, ESC, CR on No) ----
dlg_yesno:
        ld de,s_yesno
        call dlg_open
        call dlg_choose
        push af
        call win_close
        pop af
        cp 'Y'                  ; (Z: CF = 0)
        ret z
        scf
        ret

; ---- dlg_choose: after dlg_open with a bottom line of buttons "[x]..." (each to two spaces or the line's end): the
;      first one marked (inverse), LEFT and RIGHT (UP, DOWN too: a joystick) mark another, CR (fire 1) takes it, the
;      letter of a button takes that one, ESC (fire 2) 1Bh. Out: A = the letter (upper case) or 1Bh. Without buttons
;      the first key as it is (the author 2026-11-26: "naznačit default výběr a mít možnost ho třeba šipkami změnit,
;      to samé by pak mohlo jít i klávesnicí - default volba by šla na CR") ----
dlg_choose:
        call ch_find
        ld a,(ch_n)
        or a
        jr nz,ch_marked
ch_plain:
        call ui_getkey
        call ui_letter
        jr c,ch_plain
        cp 1Bh
        ret z
        and 0DFh
        ret
ch_marked:
        xor a
        ld (ch_sel),a
        call ch_mark
ch_key:
        call ui_getkey
        call ui_letter
        jr nc,ch_char
        cp K_LEFT
        jr z,ch_prev
        cp K_UP
        jr z,ch_prev
        cp K_RIGHT
        jr z,ch_next
        cp K_DOWN
        jr nz,ch_key
ch_next:
        call ch_mark            ; (off)
        ld a,(ch_n)
        ld b,a
        ld a,(ch_sel)
        inc a
        cp b
        jr c,ch_set
        xor a
        jr ch_set
ch_prev:
        call ch_mark
        ld a,(ch_sel)
        or a
        jr nz,ch_dec
        ld a,(ch_n)
ch_dec:
        dec a
ch_set:
        ld (ch_sel),a
        call ch_mark
        jr ch_key
ch_char:
        cp 1Bh
        ret z
        cp 0Dh
        jr nz,ch_letter
        ld a,(ch_sel)           ; CR: the marked one
        ld e,a
        ld d,0
        ld hl,ch_letters
        add hl,de
        ld a,(hl)
        ret
ch_letter:
        and 0DFh
        ld c,a
        ld hl,ch_letters        ; a letter of a button
        ld a,(ch_n)
        ld b,a
ch_find_key:
        ld a,(hl)
        inc hl
        cp c
        ret z
        djnz ch_find_key
        jr ch_key

; ch_mark: the button ch_sel inverse (again: back)
ch_mark:
        ld a,(ch_sel)
        ld e,a
        ld d,0
        ld hl,ch_col
        add hl,de
        ld c,(hl)
        ld hl,ch_len
        add hl,de
        ld b,(hl)
        ld ix,dlg_win
        ld a,(dlg_frow)
        add a,(ix+W_ROW)
        inc a
        ld d,a
        ld a,c
        add a,(ix+W_COL)
        inc a
        inc a
        ld e,a
        jp scr_invert

; ch_find: the buttons of the bottom line's first line: ch_n, ch_col, ch_len, ch_letters (6 at most)
ch_find:
        xor a
        ld (ch_n),a
        ld hl,(dlg_foot)
        ld de,(dlg_text)
        or a
        sbc hl,de
        ret z                   ; (no bottom line)
        ld hl,(dlg_foot)
        ld c,0                  ; C = the column
cf_scan:
        ld a,(hl)
        or a
        ret z
        cp 0Dh
        ret z
        cp '['
        jr nz,cf_next
        inc hl
        inc hl
        ld a,(hl)
        dec hl
        dec hl
        cp ']'
        jr nz,cf_next
        ld a,(ch_n)             ; a button at C
        cp 6
        ret nc
        ld e,a
        ld d,0
        inc a
        ld (ch_n),a
        push hl
        ld hl,ch_col
        add hl,de
        ld (hl),c
        pop hl
        inc hl                  ; its letter
        ld a,(hl)
        dec hl
        and 0DFh
        push hl
        ld hl,ch_letters
        add hl,de
        ld (hl),a
        pop hl
        ld b,0                  ; its length: to two spaces or the end
cf_len:
        ld a,(hl)
        or a
        jr z,cf_lend
        cp 0Dh
        jr z,cf_lend
        cp ' '
        jr nz,cf_lchar
        inc hl
        ld a,(hl)
        dec hl
        cp ' '
        jr z,cf_lend
cf_lchar:
        inc hl
        inc c
        inc b
        jr cf_len
cf_lend:
        push hl
        ld hl,ch_len
        add hl,de
        ld (hl),b
        pop hl
        jr cf_scan
cf_next:
        inc hl
        inc c
        jr cf_scan

; ---- ui_letter: after ui_getkey: SHIFT+letter or ALPHA+letter (K_ALT + n, CF = 1) as the letter 'A'-'Z',
;      CF = 0 (an answer by a letter); other keys as they are ----
ui_letter:
        ret nc
        sub K_ALT
        jr c,ul_no
        cp 26
        jr nc,ul_no
        add a,'A'               ; (CF = 0)
        ret
ul_no:
        add a,K_ALT
        scf
        ret

; ---- dlg_open: open a centred dialog with the text HL and the bottom line DE (0 = none) ----
dlg_open:
        ld (dlg_text),hl
        ld (dlg_foot),hl        ; foot = text: none
        ld a,d
        or e
        jr z,do_nofoot
        ld (dlg_foot),de
do_nofoot:
        ld bc,0                 ; B = lines, C = longest line
        call text_size
        ld hl,(dlg_foot)
        ld de,(dlg_text)
        or a
        sbc hl,de
        jr z,do_size
        ld hl,(dlg_foot)        ; the bottom line: one more line after an empty one, may be the longest
        push bc
        ld bc,0
        call text_size
        ld a,c
        pop bc
        cp c
        jr c,do_foot1
        ld c,a
do_foot1:
        inc b
        inc b
do_size:
        ld ix,dlg_win
        ld a,b                  ; height = lines + 4 (frame, empty line above and below)
        add a,4
        ld (ix+W_H),a
        ld a,c                  ; width = longest + 6 (frame, two spaces each side)
        add a,6
        ld (ix+W_W),a
        ld b,a                  ; centred
        ld a,COLS
        sub b
        srl a
        ld (ix+W_COL),a
        ld a,ROWS
        sub (ix+W_H)
        srl a
        ld (ix+W_ROW),a
        xor a
        ld (ix+W_TITLE),a
        ld (ix+W_TITLE+1),a
        ld hl,dlg_draw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        jp win_open

; contents of a dialog: the text from row 1, the bottom line after an empty line
dlg_draw:
        ld hl,(dlg_text)
        ld de,1*256+0
        call put_lines          ; D = row of the last line
        push de
        ld hl,(dlg_foot)
        ld de,(dlg_text)
        or a
        sbc hl,de
        pop de
        ret z
        ld hl,(dlg_foot)
        inc d
        inc d
        ld a,d
        ld (dlg_frow),a
        ld a,A_HI
        ld (scr_attr),a
        push de
        call put_lines
        pop de
        ld hl,(dlg_foot)
        call keys_rev
        ld a,A_NORM
        ld (scr_attr),a
        ret

; keys_rev: the letters of "[x]" in the text HL (the window IX, from row D) again in the key attribute: the key to
; press inverse (the author 2026-11-15; colour: black on yellow, A_EDIT; mono: reverse)
keys_rev:
        ld e,0
kr_loop:
        ld a,(hl)
        or a
        ret z
        inc hl
        cp 0Dh
        jr nz,kr_char
        inc d
        ld e,0
        jr kr_loop
kr_char:
        inc e                   ; E = the column of the next character
        cp '['
        jr nz,kr_loop
        inc hl
        ld a,(hl)               ; "[x]"?
        dec hl
        cp ']'
        jr nz,kr_loop
        push de
        push hl
        call win_goto
        ld a,(scr_color)
        or a
        ld a,A_REV
        jr z,kr_attr
        ld a,A_EDIT
kr_attr:
        ld (scr_attr),a
        pop hl
        push hl
        ld a,(hl)
        call scr_putc
        ld a,A_HI
        ld (scr_attr),a
        pop hl
        pop de
        jr kr_loop

; put_lines: the lines of the text HL inside the window IX from row D, column E; D ends on the last line
;            (each line in one pass of scr_draw). Out: HL past the 00h
put_lines:
        push de
        call win_goto
        pop de
        push hl
        ld b,0                  ; the line's length
pl_len:
        ld a,(hl)
        or a
        jr z,pl_draw
        cp 0Dh
        jr z,pl_draw
        inc hl
        inc b
        jr pl_len
pl_draw:
        ex (sp),hl              ; HL = the line, (SP) = its end
        call scr_putsn
        pop hl
        ld a,(hl)
        inc hl
        or a
        ret z
        inc d                   ; 0Dh: the next line
        jr put_lines

; text_size: count the lines (B += lines) and the longest line (C = max) of the text HL
text_size:
        inc b
        ld e,0
ts_char:
        ld a,(hl)
        inc hl
        or a
        jr z,ts_end
        cp 0Dh
        jr z,ts_line
        inc e
        jr ts_char
ts_line:
        ld a,e
        cp c
        jr c,text_size
        ld c,a
        jr text_size
ts_end:
        ld a,e
        cp c
        ret c
        ld c,a
        ret

s_yesno:
        defb '[Y]es   [N]o', 0
