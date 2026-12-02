; Input line: edit a string in a field of the screen. While editing, the field is highlighted (A_EDIT: black on
; yellow in colour, the cursor white on red; plain in mono, where a selected field was a bar) and the cursor cell
; blinks (inverted every IN_BLINK frames), so entering the editing shows at once.

IN_BLINK    equ 16              ; frames the cursor stays on or off

; ---- ui_input: edit the string at HL (00h-ended, room for B characters + 00h) in the field at row D,
;      column E, C characters wide (2-80). The field scrolls when the text is longer.
;      Keys: characters (20h-7Eh), LEFT, RIGHT, SHIFT+LEFT / HOME (start), SHIFT+RIGHT (end), DEL = backspace,
;      SHIFT+INST = delete forward, CR = done, ESC = cancel.
;      Out: CF = 0 CR, CF = 1 ESC (the string is left as edited; the caller keeps a copy if it needs one) ----
ui_input:                       ; (text is typed: SHIFT + letter a capital; kbd_text as before afterwards)
        ld a,(kbd_text)
        push af
        ld a,1
        ld (kbd_text),a
        call ui_in
        ex (sp),hl              ; H = kbd_text before
        push af
        ld a,h
        ld (kbd_text),a
        pop af
        pop hl
        ret
ui_in:
        ld (in_buf),hl
        ld a,b
        ld (in_max),a
        ld a,c
        ld (in_w),a
        ld (in_col),de          ; in_col, in_row
        xor a                   ; length
        ld b,a
ui_len:
        ld a,(hl)
        or a
        jp z,ui_len_end
        inc hl
        inc b
        jp ui_len
ui_len_end:
        ld a,b
        ld (in_len),a
        ld (in_pos),a           ; cursor at the end
        xor a
        ld (in_first),a
ui_loop:
        call in_draw            ; the field, the cursor on
        ld a,IN_BLINK
        ld (in_bt),a
ui_wait:                        ; ui_getkey with the cursor blinking
        call frame_wait
        call kbd_scan
        call clock_tick
        call fx_step
        call kbd_poll
        jr nz,ui_gotkey
        ld hl,in_bt
        dec (hl)
        jr nz,ui_wait
        ld (hl),IN_BLINK
        call in_cur_xor
        jr ui_wait
ui_gotkey:
        jp c,ui_special
        cp 0Dh
        jp z,ui_done
        cp 1Bh
        jp z,ui_cancel
        cp 08h
        jp z,ui_bs
        cp ' '
        jp c,ui_loop
        cp 7Fh
        jp nc,ui_loop
        ; insert the character at the cursor
        ld c,a
        ld a,(in_max)
        ld b,a
        ld a,(in_len)
        cp b
        jp nc,ui_loop           ; full
        call in_ptr_end         ; move the tail one right: from the 00h back to the cursor
        ld a,(in_pos)
        ld b,a
        ld a,(in_len)
        sub b
        inc a                   ; tail + 00h
        ld b,a
ui_ins_mv:
        ld a,(hl)
        inc hl
        ld (hl),a
        dec hl
        dec hl
        djnz ui_ins_mv
        inc hl
        ld (hl),c
        ld hl,in_len
        inc (hl)
        ld hl,in_pos
        inc (hl)
        jp ui_loop
ui_bs:
        ld a,(in_pos)
        or a
        jp z,ui_loop
        dec a
        ld (in_pos),a
        jp ui_delete
ui_special:
        cp K_LEFT
        jp z,ui_left
        cp K_RIGHT
        jp z,ui_right
        cp K_LHOME
        jp z,ui_home
        cp K_HOME
        jp z,ui_home
        cp K_LEND
        jp z,ui_end
        cp K_DEL
        jp z,ui_delete
        jp ui_loop
ui_left:
        ld a,(in_pos)
        or a
        jp z,ui_loop
        dec a
        ld (in_pos),a
        jp ui_loop
ui_right:
        ld a,(in_len)
        ld b,a
        ld a,(in_pos)
        cp b
        jp nc,ui_loop
        inc a
        ld (in_pos),a
        jp ui_loop
ui_home:
        xor a
        ld (in_pos),a
        jp ui_loop
ui_end:
        ld a,(in_len)
        ld (in_pos),a
        jp ui_loop
ui_delete:                      ; remove the character at the cursor
        ld a,(in_len)
        ld b,a
        ld a,(in_pos)
        cp b
        jp nc,ui_loop
        call in_ptr_pos
        ld a,(in_pos)
        ld c,a
        ld a,b
        sub c                   ; characters from the cursor to the end (>= 1), moved with the 00h
        ld b,a
ui_del_mv:
        inc hl
        ld a,(hl)
        dec hl
        ld (hl),a
        inc hl
        djnz ui_del_mv
        ld hl,in_len
        dec (hl)
        jp ui_loop
ui_done:
        call in_draw_plain
        or a
        ret
ui_cancel:
        call in_draw_plain
        scf
        ret

; in_ptr_pos: HL = address of the character at the cursor; in_ptr_end: HL = address of the 00h
in_ptr_pos:
        ld a,(in_pos)
        jr in_ptr
in_ptr_end:
        ld a,(in_len)
in_ptr:
        ld hl,(in_buf)
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; in_draw: the visible part of the text in the field, the cursor cell reversed
in_draw:
        ld a,(in_w)             ; scroll: the cursor must lie in [first, first + w - 1]
        ld c,a
        ld a,(in_first)
        ld b,a
        ld a,(in_pos)
        cp b
        jr nc,id_right
        ld (in_first),a         ; cursor left of the field
        jr id_go
id_right:
        sub b
        cp c
        jr c,id_go
        ld a,(in_pos)           ; cursor right of the field: first = pos - w + 1
        sub c
        inc a
        ld (in_first),a
id_go:
        ld a,A_EDIT             ; the field highlighted (black on yellow, plain in mono), the cursor inverted
        ld (scr_attr),a
        call id_text
        ld a,A_NORM
        ld (scr_attr),a
        ; fall through

; in_cur_xor: the cursor cell inverted (on, or off again: it blinks)
in_cur_xor:
        ld a,(in_first)
        ld b,a
        ld a,(in_pos)
        sub b
        ld de,(in_col)
        add a,e
        ld e,a
        ld b,1
        jp scr_invert

; in_draw_plain: the field without the cursor, normal attribute (after the editing)
in_draw_plain:
        ld a,A_NORM
        ld (scr_attr),a
id_text:
        ld de,(in_col)
        call scr_goto
        ld a,(in_first)
        ld hl,(in_buf)
        add a,l
        ld l,a
        jr nc,idt_1
        inc h
idt_1:
        ld a,(in_w)
        ld b,a
        jp scr_putsn
