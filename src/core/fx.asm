; Title effects as in Unicard Manager V2.11b: the red MZ-800 logo slides in from the right to the top left
; corner, the Sharp logo slides down the right edge to the bottom right corner, then the name of the program
; is typed with a blinking cursor. The logos are in plane III (red), so they exist only with the VRAM extension (V2.11b
; did not show them without it either); text in plane I stays untouched, where both meet it is yellow.
;
; A state machine stepped once per frame (fx_step from the main loop and ui_getkey): the browser can be used
; while the effects run. Every step draws the whole logo again at its new place, so text drawn meanwhile (the
; clock) cannot leave holes in it. tb_flags TBF_NOFX: no animation, the final picture at once.
; They wait while a window or a module is over the browser; its closing repaints the browser, which finishes them
; (fx_static).
; The logos slide in only at the start (the author 2026-11-14). After FX_AGAIN frames without a key in the browser
; (br_idle), by turns: the MZ-800 logo waves (as mz800_text_go_up_efect of V2.11b: the columns go up one after
; another, left to right; here they come back) or the boat rows its oars (V2.11b for the MZ-700). A key ends it at
; once (br_key: fx_anim_stop), so it never slows anything; a window or a module ends it too (their repaint draws
; the logos).

FX_DONE     equ 0
FX_LOGO     equ 1
FX_TITLE    equ 2
FX_SHARP    equ 3
LOGO_STEP   equ 4               ; columns per frame
SHARP_STEP  equ 4               ; lines per frame
SHARP_COL   equ COLS-LOGO_SHARP_W
SHARP_LINE  equ 200-LOGO_SHARP_H
TW_RATE     equ 3               ; frames per typed character
FX_AGAIN    equ 15*50           ; frames without a key before an animation (the wave or the oars, by turns)
WAVE_RATE   equ 3               ; frames a step of the wave (a column a step)
WAVE_W      equ 7               ; columns of the wave (wave_bump)
WAVE_STEPS  equ LOGO_MZ800_W+WAVE_W
OAR_STROKES equ 3               ; the pictures of the oars (LOGO_OARS_N, each oar_rate frames) this many times
OAR_LINE    equ SHARP_LINE+LOGO_OARS_ROW0
BLINK_RATE  equ 15              ; frames per half blink

; ---- fx_start: after the first drawing of the screen ----
fx_start:
        xor a
        ld (fx_state),a
        ld a,(scr_color)
        or a
        ret z                   ; mono: no logos
        ld a,(tb_flags)
        bit TBF_NOFX,a
        jr nz,fx_final
        ld a,FX_LOGO
        ld (fx_state),a
        ld a,COLS-LOGO_MZ800_W
        ld (fx_pos),a
        ld de,TITLE_ROW*256+TITLE_COL+2 ; only '>' stays, the name is typed later
        call scr_goto
        ld b,TITLE_W
        jp scr_spaces

; ---- fx_anim_start: FX_AGAIN frames without a key in the browser: the next animation (the start effects over, the
;      logos shown: colour; not with TBF_NOFX) ----
fx_anim_start:
        ld a,(fx_shown)
        or a
        ret z
        ld a,(fx_state)
        or a
        ret nz
        ld a,(tb_flags)
        bit TBF_NOFX,a
        ret nz
        ld a,(fx_anim_next)     ; the wave first, then the oars, by turns
        ld b,a
        xor 1
        ld (fx_anim_next),a
        ld a,b
        inc a                   ; 1 the wave, 2 the oars
        ld (fx_anim),a
        xor a
        ld (fx_anim_t),a
        ld (fx_anim_tm),a
        ret

; ---- fx_anim_stop: an animation running ends, the logos drawn at rest (a key in the browser). Keeps nothing ----
fx_anim_stop:
        ld a,(fx_anim)
        or a
        ret z
        xor a
        ld (fx_anim),a
        jr fx_draw_logos

; ---- fx_static: from a repaint (after scr_cls): effects still running are finished, the logos drawn ----
fx_static:
        ld a,(scr_color)
        or a
        ret z
        ld a,(fx_state)
        or a
        jr nz,fx_final
        ld a,(fx_shown)
        or a
        ret z
        jr fx_draw_logos
fx_final:
        xor a
        ld (fx_state),a
        inc a
        ld (fx_shown),a
        ld hl,title_buf         ; the full title (the effect may have stopped half way)
        ld de,TITLE_ROW*256+TITLE_COL+2
        call scr_goto
        ld b,TITLE_W
        call scr_putsn
fx_draw_logos:
        xor a
        call logo_draw
        ld a,SHARP_LINE
        jp sharp_draw

; ---- fx_sharp_fix: the Sharp logo again after text was drawn over its place (rows 21-24) ----
fx_sharp_fix:
        ld a,(fx_shown)
        or a
        ret z
        ld a,SHARP_LINE
        jp sharp_draw

; ---- fx_step: one frame of the effects ----
fx_step:
        ld a,(fx_anim)
        or a
        jp nz,fx_anim_step
        ld a,(fx_state)
        or a
        ret z
        ld a,(win_cnt)          ; a window or a module over the browser: wait (its end repaints and finishes them)
        or a
        ret nz
        ld hl,(ui_base)
        ld de,br_repaint
        or a
        sbc hl,de
        ret nz
        ld a,(fx_state)
        dec a
        jr z,fx_logo
        dec a
        jr z,fx_title
        ; FX_SHARP
        ld a,(fx_pos)
        call sharp_draw
        ld a,(fx_pos)
        cp SHARP_LINE
        jr z,fxs_done
        add a,SHARP_STEP
        cp SHARP_LINE
        jr c,fxs_1
        ld a,SHARP_LINE
fxs_1:
        ld (fx_pos),a
        ret
fxs_done:
        ld a,FX_TITLE
        ld (fx_state),a
        xor a
        ld (fx_tw),a
        ld (fx_timer),a
        ld a,7                  ; blinks before the text (ends with the cursor on)
        ld (fx_blink),a
        ret

fx_logo:
        ld a,(fx_pos)
        call logo_draw
        ld a,(fx_pos)
        or a
        jr z,fxl_done
        sub LOGO_STEP
        jr nc,fxl_1
        xor a
fxl_1:
        ld (fx_pos),a
        ret
fxl_done:
        ld a,FX_SHARP
        ld (fx_state),a
        xor a
        ld (fx_pos),a
        ret

fx_title:
        ld hl,fx_timer
        ld a,(hl)
        or a
        jr z,fxt_go
        dec (hl)
        ret
fxt_go:
        ld a,(fx_blink)
        or a
        jr z,fxt_type
        dec a                   ; blink: cursor on (even) / off (odd) after the typed text
        ld (fx_blink),a
        ld c,' '
        jr z,fxt_last
        rra
        jr c,fxt_cur
        ld c,GL_CURSOR
        jr fxt_cur
fxt_last:                       ; the last one: before the text on (typing goes on), after it off (the author)
        ld a,(title_len)
        ld b,a
        ld a,(fx_tw)
        cp b
        jr z,fxt_cur
        ld c,GL_CURSOR
fxt_cur:
        ld a,BLINK_RATE
        ld (fx_timer),a
        call fxt_put_cur
        ld a,(fx_blink)
        or a
        ret nz
        ld a,(title_len)        ; blinking after the text done: all done
        ld b,a
        ld a,(fx_tw)
        cp b
        ret nz
        xor a
        ld (fx_state),a
        inc a
        ld (fx_shown),a
        ret
fxt_type:
        ld a,(fx_tw)            ; next character
        ld e,a
        ld d,0
        ld hl,title_buf
        add hl,de
        ld a,e
        add a,TITLE_COL+2
        ld e,a
        ld d,TITLE_ROW
        call scr_goto
        ld a,(hl)
        call scr_putc
        ld hl,fx_tw
        inc (hl)
        ld c,GL_CURSOR
        call fxt_put_cur
        ld a,TW_RATE
        ld (fx_timer),a
        ld a,(title_len)
        ld b,a
        ld a,(fx_tw)
        cp b
        ret nz
        ld a,9                  ; 4 blinks after the text, then off
        ld (fx_blink),a
        ret

; fx_anim_step: a frame of the animation now and then
fx_anim_step:
        ld a,(win_cnt)          ; a window or a module: it ends (their repaint draws the logos at rest)
        or a
        jr nz,fas_off
        ld hl,(ui_base)
        ld de,br_repaint
        or a
        sbc hl,de
        jr nz,fas_off
        ld hl,fx_anim_tm
        ld a,(hl)
        or a
        jr z,fas_go
        dec (hl)
        ret
fas_off:
        xor a
        ld (fx_anim),a
        ret
fas_go:
        ld a,(fx_anim)
        dec a
        jr nz,fas_oars
        ld (hl),WAVE_RATE-1
        ld a,(fx_anim_t)
        cp WAVE_STEPS+1
        jp nc,fx_anim_stop
        call wave_draw
        jr fas_next
fas_oars:
        ld a,(fx_anim_t)
        cp LOGO_OARS_N*OAR_STROKES
        jp nc,fx_anim_stop
fo_mod:
        cp LOGO_OARS_N          ; the picture: the step modulo LOGO_OARS_N
        jr c,fo_pic
        sub LOGO_OARS_N
        jr fo_mod
fo_pic:
        push af
        ld e,a                  ; its frames
        ld d,0
        ld hl,oar_rate
        add hl,de
        ld a,(hl)
        dec a
        ld (fx_anim_tm),a
        pop af
        call oars_draw
fas_next:
        ld hl,fx_anim_t
        inc (hl)
        ret

; wave_draw: step A of the wave: each column of the MZ-800 logo up by wave_bump[A - column] lines (0 outside it;
; the top lines go over the top of the screen, the bottom ones are cleared)
wave_draw:
        ld (wv_t),a
        call vram_on
        ld a,WF_SINGLE+PL_III
        out (P_WF),a
        ld c,0                  ; the column
wd_col:
        ld a,(wv_t)
        sub c
        ld b,0
        jr c,wd_have
        cp WAVE_W
        jr nc,wd_have
        ld e,a
        ld d,0
        ld hl,wave_bump
        add hl,de
        ld b,(hl)
wd_have:
        push bc                 ; B = lines up, C = the column
        ld hl,logo_mz800
        ld e,c
        ld d,0
        add hl,de
        ld de,LOGO_MZ800_W
        ld a,b
        or a
        jr z,wd_dst
wd_mul:
        add hl,de
        djnz wd_mul
wd_dst:
        pop bc
        push bc
        ex de,hl                ; DE = the source
        ld hl,VRAM
        ld a,c
        add a,l
        ld l,a
        jr nc,wd_dst1
        inc h
wd_dst1:
        ex de,hl                ; HL = the source, DE = VRAM of line 0
        ld a,LOGO_MZ800_H
        sub b
        ld c,b                  ; C = lines cleared at the bottom
        ld b,a                  ; B = lines copied
wd_copy:
        ld a,(hl)
        ld (de),a
        push bc
        ld bc,LOGO_MZ800_W
        add hl,bc
        ex de,hl
        ld bc,COLS
        add hl,bc
        ex de,hl
        pop bc
        djnz wd_copy
        ld a,c
        or a
        jr z,wd_next
        ld b,a
        ex de,hl
        ld de,COLS
        xor a
wd_zero:
        ld (hl),a
        add hl,de
        djnz wd_zero
wd_next:
        pop bc
        inc c
        ld a,c
        cp LOGO_MZ800_W
        jr c,wd_col
        jp vram_off
wave_bump:
        defb 1, 2, 3, 4, 3, 2, 1

; oars_draw: picture A of the oars (logo_oars, half width: every pixel doubled) in the bottom rows of the boat
oars_draw:
        ld hl,logo_oars
        ld de,LOGO_OARS_H*LOGO_OARS_W
        or a
        jr z,od_src
        ld b,a
od_mul:
        add hl,de
        djnz od_mul
od_src:
        ex de,hl                ; DE = the picture
        call vram_on
        ld a,WF_SINGLE+PL_III
        out (P_WF),a
        ld a,OAR_LINE
od_line:
        ld (wv_t),a
        call line_addr          ; HL = VRAM of the line
        ld b,LOGO_OARS_W
        call dbl_bytes
        ld a,(wv_t)
        inc a
        cp OAR_LINE+LOGO_OARS_H
        jr c,od_line
        jp vram_off

; dbl_bytes: B bytes from DE at half width, every pixel twice, to 2*B bytes at HL (the oars; sharp_init at start).
; DE and HL advance; AF, BC changed
dbl_bytes:
        push bc
        ld a,(de)
        inc de
        ld c,a
        push hl                 ; the target
        ld b,8
db_bit:                         ; the pixels from bit 0 (left), each twice into the top of HL: the first ends in bit 0
        rr c
        push af
        rr h
        rr l
        pop af
        rr h
        rr l
        djnz db_bit
        ex de,hl                ; DE = the two bytes, HL = the source
        ex (sp),hl              ; HL = the target, the source on the stack
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        pop de                  ; DE = the source
        pop bc
        djnz dbl_bytes
        ret

; fxt_put_cur: character C right after the typed part of the title
fxt_put_cur:
        ld a,(fx_tw)
        add a,TITLE_COL+2
        ld e,a
        ld d,TITLE_ROW
        call scr_goto
        ld a,c
        jp scr_putc

; ---- logo_draw: the MZ-800 logo at column A (lines 0-18, plane III); up to LOGO_STEP columns right of it
;      cleared (the trail of the last step) ----
logo_draw:
        ld c,a
        ld a,COLS-LOGO_MZ800_W
        sub c                   ; room right of the logo
        cp LOGO_STEP
        jr c,ld_trail
        ld a,LOGO_STEP
ld_trail:
        ld (fx_trail),a
        ld e,c
        ld d,0
        ld hl,VRAM
        add hl,de
        ex de,hl                ; DE = VRAM of line 0, column A
        call vram_on
        ld a,WF_SINGLE+PL_III
        out (P_WF),a
        ld hl,logo_mz800
        ld b,LOGO_MZ800_H
ld_line:
        push bc
        push de
        ld bc,LOGO_MZ800_W
        ldir
        ld a,(fx_trail)
        or a
        jr z,ld_next
        ld b,a
        xor a
ld_clear:
        ld (de),a
        inc de
        djnz ld_clear
ld_next:
        pop de
        ex de,hl
        ld bc,COLS
        add hl,bc
        ex de,hl
        pop bc
        djnz ld_line
        jp vram_off

; ---- sharp_draw: the Sharp logo from line A at columns SHARP_COL-79 (plane III); SHARP_STEP lines above it
;      cleared ----
sharp_draw:
        sub SHARP_STEP          ; first line to clear (may be "negative": skip those)
        ld c,a
        call vram_on
        ld a,WF_SINGLE+PL_III
        out (P_WF),a
        ld b,SHARP_STEP
sd_clear:
        ld a,c
        cp 200
        jr nc,sd_clear_next     ; above the screen (wrapped below 0)
        call line_addr
        push bc
        ld b,LOGO_SHARP_W
        xor a
sd_clear1:
        ld (hl),a
        inc hl
        djnz sd_clear1
        pop bc
sd_clear_next:
        inc c
        djnz sd_clear
        ld de,sharp_buf         ; the logo from line C (sharp_init doubled it there)
        ld b,LOGO_SHARP_H
sd_line:
        ld a,c
        cp 200
        jr nc,sd_end
        call line_addr
        push bc
        ex de,hl
        ld bc,LOGO_SHARP_W
        ldir
        ex de,hl
        pop bc
        inc c
        djnz sd_line
sd_end:
        jp vram_off

; line_addr: HL = VRAM address of pixel line A, column SHARP_COL. Keeps BC, DE
line_addr:
        push de
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; * 5
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; * 80
        ld de,VRAM+SHARP_COL
        add hl,de
        pop de
        ret
