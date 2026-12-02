; Module VIEW: the viewing of a file (the author 2026-11-25: one viewing, the manager knows the file). V and F3 in the
; browser, View, View as text, View as hex in the context menu, CR on TXT, CFG, INI and ASM files. A special viewer
; of the file's extension (a module with MF_VIEW: the images, the programs, Markdown) gets the file at once
; (viewer.inc); else this module shows it as text (CP852, optionally Sharp ASCII) or hex, guessed from its first
; 512 bytes. TAB: text, hex, the special viewer (if any), text again.
; SHIFT+A (the author 2026-11-25: "Písmo SHARP ASCII a Japonské je dobrý nápad"): Sharp ASCII in the machine's own
; font (its CG-ROM, API_CGROM), then in the Japanese font of the SD card (/unicard/umgr/fonts/japan.cgf), then CP852
; again. The code c shows the glyph of its display code (the table !ADCN of the MZ-800 monitor), the lines end with
; CR (LF skipped), as the MZ writes them; the hex dump too (its digits and letters are the same in Sharp ASCII).
; SHIFT+F finds a text (any case of a-z) from the top of the screen, SHIFT+N the next one (the author 2026-11-25:
; "zkus to vyhledávání"): the file is read on from there in parts of 4 KB (SEEK or the bytes before read and dropped,
; open_at), not through the window; ESC stops it. The line found is shown, the text in it inverted.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; The file is read through a window of BUF_SIZE bytes at the file offset base (6000h-BFFFh: the module uses the
; directory area, MF_DIRAREA). Moving out of the window reloads it: the file is opened again, a card with the
; UC API rev 2 SEEKs to the window, an older one has the bytes before the window read and dropped (SEEK does not
; work in the mk3b firmware 0.26). Offsets are 32-bit.
; Reloads are kept rare (docs/rozhodnuti.md, WAIT): the last text page, which needs the end of the file, is only
; looked for when the window reaches the end of the file.

        include "umx.inc"

BUF         equ 6000h
BUF_SIZE    equ 6000h           ; 24 KB
MARGIN      equ 2048            ; bytes needed after the top of the screen (a full text page)
BACK        equ 8192            ; a reload puts the top this far into the window (scrolling back stays inside)
BACKMIN     equ 512             ; prev_line needs this much before the top (longer lines are cut there)
ROWS_V      equ 23              ; rows of the file (1-23)
SH_EU       equ 1               ; sharp: Sharp ASCII in the machine's font
SH_JP       equ 2               ; in the Japanese font
SCAN        equ BUF             ; the search reads the file here (the window is read again afterwards)
CHUNK       equ 4096
PATMAX      equ 31
HEX_PAGE    equ ROWS_V*16

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_DIRAREA, MENU_NONE, 'V', 0
        defw mod_end-MOD_BASE
        defw v_run, v_run
        defw 0
        defb 'View'
        defs MOD_BASE+MH_EXTS-$
        defb 'TXT', 'CFG', 'INI', 'ASM'
        defb 3, 'View', 0       ; F3
        defs MOD_BASE+MH_LEN-$

; ---- v_run: HL = full path, A = type, B = flags ----
v_run:
        bit 0,b
        jr z,v_file
        ld hl,s_nofile
        jp API_MSG
v_file:
        ld (path),hl
        call vw_special         ; the special viewer of this extension (TAB goes there from hex): its number + 1
        jr nc,v_spec
        ld a,0FFh
v_spec:
        inc a
        ld (special),a
        call vw_arg
        ld (varg),a
        and 7Fh                 ; the best view (V, F3, CR): a special viewer gets the file at once
        jr nz,v_open
        ld a,(special)
        or a
        jr z,v_open
        dec a
        ld c,VA_BEST
        jp vw_hand
v_open:
        ld hl,(path)
        ld a,FA_READ            ; size
        call API_FOPEN
        jp c,v_err
        ld hl,fsize
        call API_FSIZE
        call v_guess            ; text or hex (the argument, else the first gn bytes into BUF)
        ld hl,(fsize+2)         ; the rest of the first window in the same open: a file of cloud: or ftp: is
        ld a,h                  ; downloaded at each open (blen = min(BUF_SIZE, fsize))
        or l
        ld hl,BUF_SIZE
        jr nz,vo_len
        ld hl,(fsize)
        ld de,BUF_SIZE
        or a
        sbc hl,de
        add hl,de
        jr c,vo_len
        ld hl,BUF_SIZE
vo_len:
        ld (blen),hl
        ld de,(gn)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,BUF
        add hl,de
        call API_FREAD
        call API_FCLOSE
        call API_INFO           ; SEEK with the UC API rev 2
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ld (seekok),a
        ld a,1                  ; (the first window loaded)
        ld (nload),a
        ld hl,v_repaint
        call API_BASE
        ld a,(gmode)            ; text or hex (v_guess)
        ld (mode),a
        xor a
        ld (sharp),a
        ld (lt_ok),a
        ld (sf_made),a
        call set_eol
        ld hl,zero32
        ld de,top
        call cpy32
        ld hl,zero32            ; the window at 0
        ld de,base
        call cpy32
        call ensure
        jp c,v_err
        call v_repaint
v_loop:
        call API_GETKEY
        jr c,v_special
        cp 1Bh
        ret z
        cp 09h                  ; TAB: text / hex
        jp z,v_tab
        jr v_loop
v_sharp:                        ; SHIFT+A: CP852, Sharp ASCII, Japanese by turns
        ld a,(sharp)
        inc a
        cp SH_JP+1
        jr c,vs_set
        xor a
vs_set:
        ld (sharp),a
        or a
        jr z,vs_eol
        call sf_build
        jr nc,vs_eol
        xor a                   ; no Japanese font on the card: CP852 again
        ld (sharp),a
vs_eol:
        call set_eol
        ld a,(mode)             ; text: the top at the start of its line by the new line ends
        or a
        call z,line_start
        xor a                   ; the last text page again
        ld (lt_ok),a
        jp v_redraw
v_special:
        cp K_STAB               ; SHIFT+TAB: as TAB
        jp z,v_tab
        cp K_ALT+'A'-'A'
        jr z,v_sharp
        cp K_ALT+'F'-'A'
        jp z,v_find
        cp K_ALT+'N'-'A'
        jp z,v_next
        cp K_DOWN
        jp z,v_down
        cp K_UP
        jp z,v_up
        cp K_PGDN
        jp z,v_pgdn
        cp K_PGUP
        jp z,v_pgup
        cp K_LHOME
        jp z,v_home
        cp K_HOME
        jp z,v_home
        cp K_LEND
        jp z,v_end
        jr v_loop
; v_draw: show the file from top. One row down or up from the screen shown: HW scroll and one new row
; (rowst: the offsets where the rows start, the 24th where the last one ends), else the whole page
v_redraw:
        xor a                   ; the content changes in place (Sharp ASCII, text / hex)
        ld (drawn),a
v_draw:
        call ensure
        ld a,(drawn)
        or a
        jr z,vd_full
        ld hl,top
        ld de,rowst+4
        call eq32_de
        jr z,vd_down1
        ld de,rowst
        call eq32_de
        jr z,vd_head            ; not moved (e.g. at the end already)
        ld de,cur               ; one row up: the row from top ends where the screen starts
        call cpy32
        call fmt_row
        ld hl,cur
        ld de,rowst
        call eq32_de
        jr nz,vd_full
        ld hl,rowst+ROWS_V*4-1  ; rowst[1..23] = rowst[0..22] (from the last byte), rowst[0] = top
        ld de,rowst+ROWS_V*4+3
        ld bc,ROWS_V*4
        lddr
        ld hl,top
        ld de,rowst
        call cpy32
        ld a,0FFh
        call API_SCROLL
        ld a,0FFh
        call rw_scroll
        ld d,1
        jr vd_row
vd_down1:
        ld hl,rowst+4           ; rowst[0..22] = rowst[1..23]
        ld de,rowst
        ld bc,ROWS_V*4
        ldir
        ld a,1
        call API_SCROLL
        ld a,1
        call rw_scroll
        ld hl,rowst+(ROWS_V-1)*4 ; the new last row from where the old one ended
        ld de,cur
        call cpy32
        call fmt_row
        ld hl,cur
        ld de,rowst+ROWS_V*4
        call cpy32
        ld d,ROWS_V
vd_row:
        ld hl,line              ; only as far as the old or the new text reaches
        call rw_put_sf
        jr vd_head
vd_full:
        call v_body
vd_head:
        call v_head
        call mark_found         ; (a text just found: inverted)
        jp v_loop
v_err:
        ld hl,s_err
        jp API_MSG

; ---- moving ----
v_down:
        ld a,(mode)
        or a
        jr nz,vd_hex
        call next_line          ; text: the next display line, if the screen does not show the end already
        jp clamp_down
vd_hex:
        ld hl,16
        call add_top_hl
        call last_top_hex
        jp v_set_top_min
v_pgdn:
        ld a,(mode)
        or a
        jr nz,vpd_hex
        ld b,ROWS_V
vpd_text:
        push bc
        call next_line
        ld hl,newtop
        ld de,top
        call cpy32
        call ensure
        pop bc
        djnz vpd_text
        jp clamp_down
vpd_hex:
        ld hl,HEX_PAGE
        call add_top_hl
        call last_top_hex
        jp v_set_top_min
v_up:
        ld a,(mode)
        or a
        jr nz,vu_hex
        call prev_line
        jp v_draw
vu_hex:
        ld hl,16
        call sub_top_hl
        jp v_draw
v_pgup:
        ld a,(mode)
        or a
        jr nz,vpu_hex
        ld b,ROWS_V
vpu_text:
        push bc
        call prev_line
        call ensure
        pop bc
        djnz vpu_text
        jp v_draw
vpu_hex:
        ld hl,HEX_PAGE
        call sub_top_hl
        jp v_draw
v_home:
        ld hl,zero32
        ld de,top
        call cpy32
        jp v_draw
v_end:
        ld a,(mode)             ; from the end of the file: the last page
        or a
        jr nz,ve_hex
        ld hl,fsize
        ld de,top
        call cpy32
        ld b,ROWS_V
ve_text:
        push bc
        call ensure
        call prev_line
        pop bc
        djnz ve_text
        jp v_draw
ve_hex:
        call last_top_hex
        ld hl,lasttop
        ld de,top
        call cpy32
        jp v_draw

; clamp_down: top = newtop, but not past the last text page. While the window does not reach the end of the
; file, ensure keeps MARGIN bytes after top in it, more than a page of display lines (at most 82 bytes each):
; the last page lies further. Only a window up to the end looks for it, in RAM (last_top_text, no reload)
clamp_down:
        ld hl,newtop
        ld de,top
        call cpy32
        call ensure
        call win_end            ; CF = 1: the window does not reach the end
        jp c,v_draw
        ld a,(lt_ok)            ; the last text page: counted once (a file, a mode), not on every step
        or a
        call z,last_top_text
        ; fall through
; v_set_top_min: top = min(newtop, lasttop)
v_set_top_min:
        ld hl,newtop
        ld de,lasttop
        call cmp32              ; CF = newtop < lasttop
        ld hl,newtop
        jr c,vstm_set
        ld hl,lasttop
vstm_set:
        ld de,top
        call cpy32
        jp v_draw

v_tab:                          ; text -> hex -> the special viewer (if any) -> text
        ld a,(mode)
        or a
        jr z,vt_flip
        ld a,(special)
        or a
        jr z,vt_flip
        dec a
        ld c,VA_BEST
        jp vw_hand              ; (and back to the core: it calls the special viewer)
vt_flip:
        xor a                   ; the last text page again
        ld (lt_ok),a
        ld a,(mode)
        xor 1
        ld (mode),a
        ld a,(top)              ; both: start of a 16-byte line (hex) / of the text line holding it
        and 0F0h
        ld (top),a
        ld a,(mode)
        or a
        jp nz,v_redraw
        call ensure             ; text: back to the start of the line
        call line_start
        jp v_redraw

; add_top_hl / sub_top_hl: newtop = top + HL / top = top - HL (not below 0)
add_top_hl:
        ld (tmp32),hl
        ld hl,0
        ld (tmp32+2),hl
        ld hl,top
        ld de,newtop
        call cpy32
        ld hl,tmp32
        ld de,newtop
        jp add32
sub_top_hl:
        ld (tmp32),hl
        ld hl,0
        ld (tmp32+2),hl
        ld hl,top
        ld de,tmp32
        call cmp32              ; top < HL: 0
        jr nc,sth_sub
        ld hl,zero32
        ld de,top
        jp cpy32
sth_sub:
        ld hl,tmp32
        ld de,top
        jp sub32

; last_top_hex: lasttop = the top of the last hex page: max(0, (fsize + 15) & ~15 - HEX_PAGE)
last_top_hex:
        ld hl,fsize
        ld de,lasttop
        call cpy32
        ld hl,c15
        ld de,lasttop
        call add32
        ld a,(lasttop)
        and 0F0h
        ld (lasttop),a
        ld hl,cpage
        ld de,lasttop
        call cmp32_de_hl        ; lasttop < HEX_PAGE: 0
        jr nc,lth_sub
        ld hl,zero32
        ld de,lasttop
        jp cpy32
lth_sub:
        ld hl,cpage
        ld de,lasttop
        jp sub32

; last_top_text: lasttop = top of the last text page (ROWS_V display lines back from the end), keeps top
last_top_text:
        ld hl,top
        ld de,savetop
        call cpy32
        ld hl,newtop
        ld de,savenew
        call cpy32
        ld hl,fsize
        ld de,top
        call cpy32
        ld b,ROWS_V
ltt_back:
        push bc
        call ensure
        call prev_line
        pop bc
        djnz ltt_back
        ld hl,top
        ld de,lasttop
        call cpy32
        ld hl,savetop
        ld de,top
        call cpy32
        ld hl,savenew
        ld de,newtop
        call cpy32
        ld a,1
        ld (lt_ok),a
        jp ensure

; ---- the window ----
; ensure: the window holds top .. top + MARGIN (or up to the end of the file). Out: CF = 1 on a read error
ensure:
        ld hl,top               ; top < base: reload
        ld de,base
        call cmp32
        jr c,en_load
        call win_end            ; the window reaches the end of the file: enough
        jr nc,en_ok
        ld hl,top               ; else top + MARGIN must lie in it
        ld de,tmp2
        call cpy32
        ld hl,cmargin
        ld de,tmp2
        call add32
        ld hl,wend
        ld de,tmp2
        call cmp32
        jr c,en_load
en_ok:
        or a
        ret
en_load:
        ld hl,top               ; base = max(0, top - BACK)
        ld de,base
        call cpy32
        ld hl,cback
        ld de,top
        call cmp32_de_hl        ; top < BACK: 0
        jr nc,en_sub
        ld hl,zero32
        ld de,base
        call cpy32
        jr en_read
en_sub:
        ld hl,cback
        ld de,base
        call sub32
en_read:
        ld hl,nload
        inc (hl)
        ld hl,base
        call open_at
        ret c
        jr en_skipped

; open_at: the file open at the offset (HL: 4 bytes): SEEK with the UC API rev 2, else the bytes before it read and
; dropped (the firmware 0.26: SEEK does not move the data). CF = 1 an error (the file closed)
open_at:
        ld (oa_off),hl
        ld hl,(path)
        ld a,FA_READ
        call API_FOPEN
        ret c
        ld a,(seekok)
        or a
        jr z,en_noseek
        ld a,UC_SEEK            ; SEEK from the start
        out (UC_CMD),a
        xor a
        out (UC_DATA),a
        ld hl,(oa_off)
        ld bc,4*256+UC_DATA
        otir
        call API_UC_STATUS
        rlca
        ret nc
        call API_FCLOSE
        scf
        ret
en_noseek:
        ld hl,(oa_off)          ; skip its bytes
        ld de,tmp32
        call cpy32
en_skip:
        ld hl,(tmp32+2)
        ld a,h
        or l
        jr nz,en_skip256
        ld hl,(tmp32)
        ld a,h
        or a
        jr nz,en_skip256
        ld a,l
        or a
        jr z,oa_skipped
        ld c,a                  ; the last < 256 bytes (API_FREAD: a byte every 42 T, INIR made the card's VGA wave)
        ld b,0
        ld hl,scratch
        call API_FREAD
        or a
        ret
en_skip256:
        ld hl,scratch
        ld bc,256
        call API_FREAD
        ld hl,(tmp32+1)         ; tmp32 -= 256
        dec hl
        ld (tmp32+1),hl
        ld a,h
        and l
        inc a
        jr nz,en_skip
        ld a,(tmp32+3)
        dec a
        ld (tmp32+3),a
        jr en_skip
oa_skipped:
        or a
        ret
en_skipped:
        ld hl,fsize             ; blen = min(BUF_SIZE, fsize - base)
        ld de,tmp32
        call cpy32
        ld hl,base
        ld de,tmp32
        call sub32
        ld hl,(tmp32+2)
        ld a,h
        or l
        ld hl,BUF_SIZE
        jr nz,en_len
        ld hl,(tmp32)
        ld de,BUF_SIZE
        or a
        sbc hl,de
        add hl,de
        jr c,en_len
        ld hl,BUF_SIZE
en_len:
        ld (blen),hl
        ld b,h
        ld c,l
        ld hl,BUF
        call API_FREAD
        call API_FCLOSE
        or a
        ret

; win_end: wend = base + blen. CF = 1 when the window does not reach the end of the file
win_end:
        ld hl,base
        ld de,wend
        call cpy32
        ld hl,(blen)
        ld (tmp2),hl
        ld hl,0
        ld (tmp2+2),hl
        ld hl,tmp2
        ld de,wend
        call add32
        ld hl,wend
        ld de,fsize
        jp cmp32

; ptr: HL = address of the byte at the 32-bit offset (DE) in the window (the offset must lie in it). Keeps BC
ptr:
        push bc
        ex de,hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DE = the offset (low 16 bits)
        ld hl,(base)
        ex de,hl
        or a
        sbc hl,de
        ld de,BUF
        add hl,de
        pop bc
        ret

; at_end: CF = 1 when the offset (DE) is at or past the end of the file
at_end:
        ld hl,fsize
        ex de,hl
        call cmp32              ; offset < fsize: CF = 1
        ccf
        ret

; ---- text lines ----
; next_line: newtop = start of the display line after top
next_line:
        ld hl,top
        ld de,newtop
        call cpy32
        ld de,top
        call bytes_at           ; HL = the byte at top, BC = the bytes to the end of the file
        push bc
        ld e,0                  ; column
nl_char:
        ld a,b
        or c
        jr z,nl_done
        ld a,(hl)
        inc hl
        dec bc
        push hl
        ld hl,eol
        cp (hl)                 ; the line end (LF, Sharp CR)
        inc hl
        jr z,nl_eol
        cp (hl)                 ; the other one: skipped
        pop hl
        jr z,nl_char
        cp 09h
        jr nz,nl_col
        ld a,e                  ; TAB: to the next multiple of 8
        or 7
        ld e,a
nl_col:
        ld a,e
        cp 79
        jr nc,nl_done           ; the 80th column filled: the next byte starts a new display line
        inc e
        jr nl_char
nl_eol:
        pop hl
nl_done:
        pop hl                  ; newtop += the bytes taken
        or a
        sbc hl,bc
        ld de,newtop
        jp add_hl32

; bytes_at: HL = the byte at the offset (DE) in the window, BC = the bytes from it to the end of the file (at most
; 65535; a display line takes far fewer)
bytes_at:
        push de
        ld hl,fsize
        ex de,hl                ; DE = fsize, HL = the offset
        ld a,(de)
        sub (hl)
        ld c,a
        inc de
        inc hl
        ld a,(de)
        sbc a,(hl)
        ld b,a
        inc de
        inc hl
        ld a,(de)
        sbc a,(hl)
        ld (ba_hi),a
        inc de
        inc hl
        ld a,(de)
        sbc a,(hl)
        jr c,ba_none            ; past the end
        ld hl,ba_hi
        or (hl)
        jr z,ba_ptr
        ld bc,0FFFFh
        jr ba_ptr
ba_none:
        ld bc,0
ba_ptr:
        pop de
        jp ptr                  ; (keeps BC)

; add_hl32: (DE) += HL (32 bits)
add_hl32:
        ex de,hl
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        ret

inc_newtop:
        ld hl,newtop
inc32:
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; prev_line: top = start of the display line before top (top stays 0 at the start)
prev_line:
        ld hl,top
        call is_zero32
        ret z
        ld hl,base              ; less than BACKMIN bytes before top in the window, and the window does not
        call is_zero32          ; start at the start of the file: the window back first (a line start
        jr z,pl_in              ; is searched backwards and must not be cut by the window start)
        ld hl,(top)
        ld de,(base)
        or a
        sbc hl,de               ; (top - base fits 16 bits: the window has 24 KB)
        ld de,BACKMIN
        or a
        sbc hl,de
        jr nc,pl_in
        ld hl,0FFFFh
        ld (base),hl
        ld (base+2),hl
        call ensure
pl_in:
        ld hl,top               ; the logical line holding top - 1
        ld de,tmp3
        call cpy32
        ld hl,tmp3
        call dec32
        ld de,tmp3
        call line_start_of      ; tmp3 = start of that line
        ld hl,tmp3              ; walk its display lines up to the last one before top
        ld de,cand
        call cpy32
pl_walk:
        ld hl,top
        ld de,savetop2
        call cpy32
        ld hl,cand
        ld de,top
        call cpy32
        call next_line          ; newtop = the display line after cand
        ld hl,savetop2
        ld de,top
        call cpy32
        ld hl,newtop
        ld de,top
        call cmp32              ; newtop < top: go on
        jr nc,pl_done
        ld hl,newtop
        ld de,cand
        call cpy32
        jr pl_walk
pl_done:
        ld hl,cand
        ld de,top
        jp cpy32

; line_start: top = start of the logical line holding top
line_start:
        ld de,top
        ; fall through
; line_start_of: (DE) = start of the logical line holding the offset (DE); stops at the start of the window
line_start_of:
        push de
        call ptr                ; HL = its byte
        pop de
lso_back:
        push hl
        ld hl,base              ; at the window start: stop
        call eq32_de
        pop hl
        ret z
        dec hl
        ld a,(hl)
        push hl
        ld hl,eol
        cp (hl)                 ; the line end of the mode
        pop hl
        ret z
        push hl
        ex de,hl
        call dec32              ; the offset - 1 (dec32 keeps HL)
        ex de,hl
        pop hl
        jr lso_back

; ---- the search (SHIFT+F, SHIFT+N) ----
v_find:
        call find_ask           ; the text (CF = 1 ESC or empty)
        jp c,v_loop
        ld hl,top               ; from the top of the screen
        jr vf_from
v_next:
        ld a,(patlen)
        or a
        jr z,v_find
        ld a,(fvalid)           ; after the one found, else from the top of the screen
        or a
        ld hl,top
        jr z,vf_from
        ld hl,foff
        ld de,fstart
        call cpy32
        ld hl,fstart
        call inc32
        jr vf_go
vf_from:
        ld de,fstart
        call cpy32
vf_go:
        ld ix,swin              ; "Searching ..." over the screen (closed when the window holds data again)
        call API_WIN_OPEN
        call scan
        push af
        ld hl,0FFFFh            ; the window used for the search: read again
        ld (base),hl
        ld (base+2),hl
        pop af
        jr nc,vf_found
        call ensure             ; (the screen as it was)
        call API_WIN_CLOSE
        ld a,(fstop)
        or a
        jp nz,v_loop            ; ESC
        ld hl,fstart            ; not found from the start: nothing more
        call is_zero32
        jr z,vf_none
        ld hl,s_nfq             ; "not found to the end. Search from the start?"
        call nf_text
        call API_YESNO
        jp c,v_loop
        ld hl,zero32
        jr vf_from
vf_none:
        ld hl,s_nf
        call nf_text
        call API_MSG
        jp v_loop
vf_found:
        ld a,1
        ld (fvalid),a
        ld (fmark),a
        ld hl,foff              ; the screen from the line of it
        ld de,top
        call cpy32
        ld a,(mode)
        or a
        jr z,vf_text
        ld a,(top)              ; hex: its row of 16 bytes
        and 0F0h
        ld (top),a
        jr vf_show
vf_text:
        call ensure
        call line_start
        ld hl,foff              ; a long line: from the text found
        ld de,tmp2
        call cpy32
        ld hl,top
        ld de,tmp2
        call sub32              ; tmp2 = foff - top
        ld hl,(tmp2+2)
        ld a,h
        or l
        jr nz,vf_attext
        ld hl,(tmp2)
        ld de,1500
        or a
        sbc hl,de
        jr c,vf_show
vf_attext:
        ld hl,foff
        ld de,top
        call cpy32
vf_show:
        call ensure
        call API_WIN_CLOSE
        xor a
        ld (lt_ok),a
        jp v_redraw

; nf_text: qbuf = "TEXT" + the string HL. HL = qbuf
nf_text:
        push hl
        ld de,qbuf
        ld a,'"'
        ld (de),a
        inc de
        ld hl,pat
        call API_STRCPY
        ld a,'"'
        ld (de),a
        inc de
        pop hl
        call API_STRCPY
        ld hl,qbuf
        ret

; find_ask: the text to find (pat, its upper case patu, patlen). CF = 1 ESC or empty
find_ask:
        ld ix,fwin
        call API_WIN_OPEN
        ld a,(ix+W_ROW)
        add a,3
        ld d,a
        ld a,(ix+W_COL)
        add a,3
        ld e,a
        ld hl,pat
        ld b,PATMAX
        ld c,FW_W-6
        call API_INPUT
        push af
        call API_WIN_CLOSE
        pop af
        ret c
        ld hl,pat               ; upper case, the length
        ld de,patu
        ld b,0
fa_upper:
        ld a,(hl)
        or a
        jr z,fa_end
        call upper
        ld (de),a
        inc hl
        inc de
        inc b
        jr fa_upper
fa_end:
        ld a,b
        ld (patlen),a
        xor a
        ld (fvalid),a
        ld a,b
        or a
        ret nz                  ; (CF = 0)
        scf
        ret

; scan: the text patu from fstart on. CF = 0 found at foff; CF = 1 not found, fstop = 1 when ESC stopped it
scan:
        xor a
        ld (fstop),a
        ld (carry),a
        dec a
        ld (lastpct),a
        ld a,(patu)             ; the first character: a letter compared as (byte OR 20h) = its small one (only
        ld e,0                  ; the two cases of it give that), another one as it is
        cp 'A'
        jr c,sc_key
        cp 'Z'+1
        jr nc,sc_key
        ld e,20h
        or e
sc_key:
        ld d,a
        ld (sckey),de
        ld hl,fstart
        call open_at
        ret c
        ld hl,fstart            ; spos = the offset of SCAN + carry
        ld de,spos
        call cpy32
sc_chunk:
        call sc_progress
        ld hl,fsize             ; n = min(CHUNK, fsize - spos)
        ld de,tmp2
        call cpy32
        ld hl,spos
        ld de,tmp2
        call sub32
        ld hl,(tmp2+2)
        ld a,h
        or l
        ld bc,CHUNK
        jr nz,sc_read
        ld hl,(tmp2)
        ld a,h
        or l
        jp z,sc_none            ; the end of the file
        or a
        sbc hl,bc
        jr nc,sc_read
        ld bc,(tmp2)
sc_read:
        ld (nread),bc
        ld a,(carry)
        ld e,a
        ld d,0
        ld hl,SCAN
        add hl,de
        call API_FREAD
        ld hl,(nread)           ; total = carry + n; the positions = total - m + 1
        ld a,(carry)
        ld e,a
        ld d,0
        add hl,de
        ld (ntotal),hl
        ld a,(patlen)
        ld e,a
        or a
        sbc hl,de
        jp c,sc_keep            ; (shorter than the text)
        inc hl                  ; HL positions: B the low byte (0 = 256), C the passes of DJNZ
        ld b,l
        ld c,h
        ld a,l
        or a
        jr z,sc_count
        inc c
sc_count:
        ld hl,SCAN
        ld de,(sckey)
sc_loop:
        ld a,(hl)
        or e
        cp d
        jr z,sc_maybe
sc_adv:
        inc hl
        djnz sc_loop
        dec c
        jr nz,sc_loop
        jp sc_keep
sc_maybe:
        push hl
        push bc
        ld a,(patlen)
        dec a
        jr z,sc_hit
        ld b,a
        inc hl
        ld de,patu+1
sc_rest:
        ld a,(hl)
        call upper
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,sc_miss
        inc hl
        inc de
        djnz sc_rest
sc_hit:
        pop bc
        pop hl                  ; foff = spos - carry + (HL - SCAN)
        ld de,SCAN
        or a
        sbc hl,de
        push hl
        ld hl,spos
        ld de,foff
        call cpy32
        ld a,(carry)
        ld l,a
        ld h,0
        ld (tmp2),hl
        ld l,h
        ld (tmp2+2),hl
        ld hl,tmp2
        ld de,foff
        call sub32
        pop hl
        ld de,foff
        call add_hl32
        call API_FCLOSE
        or a
        ret
sc_miss:
        pop bc
        pop hl
        ld de,(sckey)
        jr sc_adv

; sc_progress: the bar of the search: spos of fsize in percent (both shifted right until the size is below 640, so
; that 100 times fits 16 bits), drawn when it changes
sc_progress:
        ld hl,spos
        ld de,tmp32
        call cpy32
        ld hl,fsize
        ld de,pg_f
        call cpy32
pg_norm:
        ld hl,(pg_f+2)
        ld a,h
        or l
        jr nz,pg_shift
        ld hl,(pg_f)
        ld de,640
        or a
        sbc hl,de
        jr c,pg_div
pg_shift:
        ld hl,pg_f+3
        call shr32
        ld hl,tmp32+3
        call shr32
        jr pg_norm
pg_div:
        ld de,(pg_f)
        ld a,d
        or e
        ret z                   ; (an empty file)
        ld hl,(tmp32)           ; (spos <= fsize: below 640 too)
        add hl,hl               ; x 100 = 64 + 32 + 4
        add hl,hl
        push hl
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        add hl,hl
        pop bc
        add hl,bc
        pop bc
        add hl,bc
        ld b,0
pg_sub:
        or a
        sbc hl,de
        jr c,pg_pct
        inc b
        jr pg_sub
pg_pct:
        ld a,b
        cp 101
        jr c,pg_draw
        ld a,100
pg_draw:
        ld hl,lastpct
        cp (hl)
        ret z
        ld (hl),a
        jp sw_bar

; shr32: the 32-bit number ending at HL (its high byte) shifted right by one
shr32:
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        ret
sc_keep:                        ; the last m - 1 bytes to the start (a text across the parts)
        ld a,(patlen)
        dec a
        ld e,a
        ld d,0
        ld hl,(ntotal)
        or a
        sbc hl,de
        jr nc,sc_tail
        ld hl,0                 ; (fewer: all of them)
        ld de,(ntotal)
sc_tail:
        ld a,e
        ld (carry),a
        ld bc,SCAN
        add hl,bc
        ld b,d
        ld c,e
        ld de,SCAN
        ld a,b
        or c
        jr z,sc_moved
        ldir
sc_moved:
        ld hl,(nread)           ; spos += n (spos is the offset of SCAN + carry again)
        ld de,spos
        call add_hl32
        call API_BREAK
        jp z,sc_chunk
        ld a,1
        ld (fstop),a
sc_none:
        call API_FCLOSE
        scf
        ret

; mark_found: the text just found inverted (fmark), on the screen
mark_found:
        ld a,(fmark)
        or a
        ret z
        xor a
        ld (fmark),a
        ld b,0                  ; its row: rowst[r] <= foff < rowst[r + 1]
        ld hl,rowst
mf_row:
        ld a,b
        cp ROWS_V
        ret nc
        push hl
        push bc
        ld de,4
        add hl,de
        ld de,foff
        call cmp32_de_hl        ; CF = foff < rowst[r + 1]
        pop bc
        pop hl
        jr c,mf_in
        ld de,4
        add hl,de
        inc b
        jr mf_row
mf_in:
        ld (mf_rowp),hl
        ld a,b
        inc a                   ; (row 0: the header)
        ld (mf_y),a
        ld hl,foff              ; k = foff - rowst[r] (within a row)
        ld de,tmp2
        call cpy32
        ld hl,(mf_rowp)
        ld de,tmp2
        call sub32
        ld a,(mode)
        or a
        jr nz,mf_hex
        ld hl,(mf_rowp)         ; text: its column (TAB to the next multiple of 8, the skipped line end nothing)
        ex de,hl
        call ptr                ; HL = the row's first byte
        ld bc,(tmp2)
        ld e,0
mf_col:
        ld a,b
        or c
        jr z,mf_text
        ld a,(hl)
        inc hl
        dec bc
        cp 09h
        jr z,mf_tab
        push hl
        ld hl,eol+1
        cp (hl)
        pop hl
        jr z,mf_col
        inc e
        jr mf_col
mf_tab:
        ld a,e
        or 7
        inc a
        ld e,a
        jr mf_col
mf_text:
        ld a,e
        cp 80
        ret nc
        ld b,a                  ; cells: the text's length, at most to column 80
        ld a,80
        sub b
        ld c,a
        ld a,(patlen)
        cp c
        jr c,mf_cells
        ld a,c
mf_cells:
        ld b,a
        ld a,(mf_y)
        ld d,a
        jp API_INVERT
mf_hex:
        ld a,(tmp2)             ; byte k of the row: hex at 8 + 3k, the character at 57 + k
        ld c,a
        ld a,16                 ; the bytes in this row
        sub c
        ld b,a
        ld a,(patlen)
        cp b
        jr nc,mf_hn
        ld b,a
mf_hn:
        push bc
        ld a,c
        add a,a
        add a,c
        add a,8
        ld e,a
        ld a,b
        add a,a
        add a,b
        dec a
        ld b,a
        ld a,(mf_y)
        ld d,a
        call API_INVERT
        pop bc
        ld a,c
        add a,57
        ld e,a
        jp API_INVERT

upper:
        cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

FW_W        equ 60
fwin:
        defb 9, 0+(80-FW_W)/2, 6, FW_W
        defw s_ftitle, fw_draw
fw_draw:
        ld de,1*256+1
        call API_WIN_GOTO
        ld hl,s_fask
        jp API_PUTS
swin:
        defb 10, 0+(80-FW_W)/2, 4, FW_W
        defw s_ftitle, sw_draw
sw_draw:
        ld de,0*256+1
        call API_WIN_GOTO
        ld hl,s_fsearch
        call API_PUTS
        ld hl,pat
        ld b,FW_W-27            ; (to the column before the frame: the text at 1, "Searching, ESC stops: " 22)
        call API_PUTSN
        ld a,(lastpct)
        cp 0FFh
        ret z
; sw_bar: the progress bar of the search (A percent of the file) on the window's second row
sw_bar:
        push ix
        push af
        ld ix,swin
        ld de,1*256+1
        call API_WIN_GOTO
        pop af
        ld b,FW_W-6
        call API_PBAR
        pop ix
        ret

; ---- drawing ----
v_repaint:
        call API_CLS            ; (no scroll)
        ld de,1*256+ROWS_V      ; the rows of the file scroll
        call API_SCROLL_AREA
        call hd_reset
        call rw_reset
        call v_head
        call v_body
        ld de,24*256            ; keys
        call API_GOTO
        ld a,A_REV
        call API_ATTR
        ld hl,s_keys
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

v_head:
        ld de,line              ; " path   TEXT  offset / size ", left of the clock (columns 72-79)
        ld a,' '
        ld (de),a
        inc de
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 35
        jr c,vh_path
        ld c,a
        ld b,0
        add hl,bc
vh_path:
        call API_STRCPY
        ld hl,s_text
        ld a,(mode)
        or a
        jr z,vh_mode
        ld hl,s_hex
vh_mode:
        call API_STRCPY
        ld a,(sharp)
        or a
        jr z,vh_off
        ld hl,s_sharp
        cp SH_JP
        jr nz,vh_sharp
        ld hl,s_sharpjp
vh_sharp:
        call API_STRCPY
vh_off:
        ld a,' '
        ld (de),a
        inc de
        ld hl,top
        call API_DEC32
        ld a,'/'
        ld (de),a
        inc de
        ld hl,fsize
        call API_DEC32
        xor a
        ld (de),a
        ld hl,line
        jp hd_draw              ; only where it changed

; v_body: the whole page from top; rowst gets the row starts and the end
v_body:
        ld hl,top
        ld de,cur
        call cpy32
        ld b,1
vb_row:
        push bc
        ld a,b                  ; rowst[row - 1] = cur
        dec a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,rowst
        add hl,de
        ex de,hl
        ld hl,cur
        call cpy32
        call fmt_row
        pop bc
        push bc
        ld d,b
        ld hl,line              ; only as far as the old or the new text reaches
        call rw_put_sf
        pop bc
        inc b
        ld a,b
        cp ROWS_V+1
        jr c,vb_row
        ld hl,cur
        ld de,rowst+ROWS_V*4
        call cpy32
        ld a,1
        ld (drawn),a
        ret

; fmt_row: one screen row from cur into line (text or hex), cur moves on
fmt_row:
        ld a,(mode)
        or a
        jp z,fmt_text
        jp fmt_hex

; fmt_text: one display line from cur into line (00h-ended), cur moves on. One pass with a pointer and a 16-bit
; count, as next_line (the same line breaks)
fmt_text:
        ld de,cur
        call bytes_at
        push bc
        ld de,line
ft_char:
        ld a,b
        or c
        jr z,ft_end
        ld a,(hl)
        inc hl
        dec bc
        push hl
        ld hl,eol
        cp (hl)                 ; the line end (LF, Sharp CR)
        inc hl
        jr z,ft_eol
        cp (hl)                 ; the other one: skipped
        pop hl
        jr z,ft_char
        cp 09h
        jr z,ft_tab
        push bc
        call conv
        pop bc
        ld (de),a
        inc de
ft_col:
        ld a,e                  ; the column: line is shorter than 256 bytes
        sub low line
        cp 80
        jr c,ft_char
        db 0FEh                 ; (cp n: skips the pop below)
ft_eol:
        pop hl
ft_end:
        xor a
        ld (de),a
        pop hl                  ; cur += the bytes taken
        or a
        sbc hl,bc
        ld de,cur
        jp add_hl32
ft_tab:
        ld a,' '                ; spaces to the next multiple of 8 (or column 80)
        ld (de),a
        inc de
        ld a,e
        sub low line
        cp 80
        jr nc,ft_end
        and 7
        jr nz,ft_tab
        jr ft_char

; fmt_hex: "OOOOOO: xx xx ... xx  cccccccccccccccc" for 16 bytes from cur into line, cur += 16
fmt_hex:
        ld de,line
        ld hl,cur
        call at_end_hl
        jr nc,fh_go
        xor a
        ld (de),a
        ret
fh_go:
        ld a,(cur+2)
        call API_HEX2
        ld a,(cur+1)
        call API_HEX2
        ld a,(cur)
        call API_HEX2
        ld a,':'
        ld (de),a
        inc de
        push de
        ld de,cur
        call ptr
        ld (lp),hl
        pop de
        ld b,16
fh_hex:
        push bc
        ld a,' '
        ld (de),a
        inc de
        push de
        ld de,cur
        call at_end
        pop de
        jr c,fh_none
        ld hl,(lp)
        ld a,(hl)
        call API_HEX2
        jr fh_hex_next
fh_none:
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
fh_hex_next:
        ld hl,cur
        call inc32
        ld hl,(lp)
        inc hl
        ld (lp),hl
        pop bc
        djnz fh_hex
        ld a,' '                ; the characters: cur back by 16
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld hl,c16
        push de
        ld de,cur
        call sub32
        ld de,cur
        call ptr
        ld (lp),hl
        pop de
        ld b,16
fh_chr:
        push bc
        push de
        ld de,cur
        call at_end
        pop de
        ld a,' '
        jr c,fh_chr_put
        ld hl,(lp)
        ld a,(hl)
        cp 20h
        jr nc,fh_chr_conv
        ld a,'.'
        jr fh_chr_put
fh_chr_conv:
        call conv
fh_chr_put:
        ld (de),a
        inc de
        ld hl,cur
        call inc32
        ld hl,(lp)
        inc hl
        ld (lp),hl
        pop bc
        djnz fh_chr
        xor a
        ld (de),a
        ret

at_end_hl:
        push de
        ex de,hl
        call at_end
        pop de
        ret

; conv: character A to show: control characters as '.' (Sharp ASCII: the font of the mode shows the codes)
conv:
        cp 20h
        ret nc
        ld a,'.'
        ret

; rw_put_sf: rw_put (the row D, the text HL) in the font of the mode (Sharp ASCII: sf_tab), then the core's font
; again (the clock, the icons and the dialogs of the core)
rw_put_sf:
        push hl
        ld hl,0
        ld a,(sharp)
        or a
        jr z,rps_font
        ld hl,sf_tab
rps_font:
        push de
        call API_FONT
        pop de
        pop hl
        call rw_put
        ld hl,0
        jp API_FONT

; set_eol: the line end of the mode: LF (CR skipped), in Sharp ASCII CR (LF skipped); a file with CR and no LF in its
; first 512 bytes (cr_only, v_guess: a text of the MZ) CR in CP852 too (the author 2026-12-01; as the editor)
set_eol:
        ld hl,0A0Dh             ; eol 0Dh, then 0Ah
        ld a,(sharp)
        or a
        jr nz,se_set
        ld a,(cr_only)
        or a
        jr nz,se_set
        ld hl,0D0Ah             ; eol 0Ah, then 0Dh
se_set:
        ld (eol),hl
        ret

; sf_build: the font of the mode (sharp: SH_EU the machine's CG-ROM, SH_JP the Japanese font of the card) as 8 pages
; at SF_HI * 256: the Sharp ASCII code c shows the glyph of its display code (adcn; Japanese: 6Ch, 6Dh as E9h, EAh),
; "no character" (F0h) is blank. Only when the mode changed. CF = 1: no Japanese font on the card
sf_build:
        ld a,(sharp)
        ld hl,sf_made
        cp (hl)
        ret z                   ; (CF = 0)
        cp SH_JP
        jr z,sfb_jp
        ld de,CGBUF
        call API_CGROM
        jr sfb_make
sfb_jp:
        ld hl,s_jfont
        ld a,FA_READ
        call API_FOPEN
        jr c,sfb_none
        ld hl,CGBUF
        ld bc,1000h
        call API_FREAD
        call API_FCLOSE
sfb_make:
        ld a,(sharp)
        ld (sf_made),a
        ld hl,sf_tab            ; the pages for API_FONT
        ld a,SF_HI
        ld b,8
sfb_tab:
        ld (hl),a
        inc hl
        inc a
        djnz sfb_tab
        ld c,0                  ; C = the Sharp ASCII code
sfb_code:
        ld a,c                  ; Japanese: 6Ch, 6Dh as E9h, EAh (the CG-ROM of the MZ-1500)
        sub 6Ch
        cp 2
        jr nc,sfb_adcn
        ld b,a
        ld a,(sharp)
        cp SH_JP
        jr nz,sfb_adcn
        ld a,b
        add a,0E9h
        jr sfb_dc
sfb_adcn:
        ld hl,adcn
        ld b,0
        add hl,bc
        ld a,(hl)
sfb_dc:
        ld hl,zero8             ; F0h: no character
        cp 0F0h
        jr z,sfb_glyph
        ld l,a                  ; HL = CGBUF + display code * 8
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,CGBUF
        add hl,de
sfb_glyph:
        ld d,SF_HI
        ld e,c
        ld b,8
sfb_line:
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz sfb_line
        inc c
        jr nz,sfb_code
        or a
        ret
sfb_none:
        ld a,UC_STORNO          ; the error of the missing file away
        out (UC_CMD),a
        scf
        ret

; ---- 32-bit helpers (little endian, 4 bytes) ----
cpy32:                          ; (DE) = (HL)
        ld bc,4
        ldir
        ret
add32:                          ; (DE) += (HL)
        ld a,(de)
        add a,(hl)
        ld (de),a
        ld b,3
a32_loop:
        inc hl
        inc de
        ld a,(de)
        adc a,(hl)
        ld (de),a
        djnz a32_loop
        ret
sub32:                          ; (DE) -= (HL)
        ld a,(de)
        sub (hl)
        ld (de),a
        ld b,3
s32_loop:
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        djnz s32_loop
        ret
cmp32:                          ; CF = (HL) < (DE)
        push hl
        push de
        ld a,(hl)
        ex de,hl
        sub (hl)
        ld b,3
c32_loop:
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        djnz c32_loop
        pop de
        pop hl
        ret
cmp32_de_hl:                    ; CF = (DE) < (HL)
        ex de,hl
        call cmp32
        ex de,hl
        ret
dec32:                          ; (HL) -= 1. Keeps HL
        push hl
        ld a,(hl)
        sub 1
        ld (hl),a
        jr nc,d32_end
        inc hl
        ld a,(hl)
        sbc a,0
        ld (hl),a
        jr nc,d32_end
        inc hl
        ld a,(hl)
        sbc a,0
        ld (hl),a
        jr nc,d32_end
        inc hl
        dec (hl)
d32_end:
        pop hl
        ret
is_zero32:                      ; Z = (HL) is 0
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        ret
eq32_de:                        ; Z = (HL) == (DE). Keeps DE, HL
        push hl
        push de
        ld b,4
e32_loop:
        ld a,(de)
        cp (hl)
        jr nz,e32_end
        inc hl
        inc de
        djnz e32_loop
e32_end:
        pop de
        pop hl
        ret

zero32:
        defb 0, 0, 0, 0
c15:
        defb 15, 0, 0, 0
c16:
        defb 16, 0, 0, 0
cpage:
        defw HEX_PAGE, 0
cmargin:
        defw MARGIN, 0
cback:
        defw BACK, 0

; adcn: Sharp ASCII -> display code, the table !ADCN of the MZ-800 monitor (0A92h; checked against the ROM in the
; emulator 2.0.7, the same as sharpmz_adcn_eu of mz800emu); F0h: no character
adcn:
        defb 0F0h, 0F0h, 0F0h, 0F3h, 0F0h, 0F5h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h    ; 00h
        defb 0F0h, 0C1h, 0C2h, 0C3h, 0C4h, 0C5h, 0C6h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h, 0F0h    ; 10h
        defb 00h, 61h, 62h, 63h, 64h, 65h, 66h, 67h, 68h, 69h, 6Bh, 6Ah, 2Fh, 2Ah, 2Eh, 2Dh    ; 20h
        defb 20h, 21h, 22h, 23h, 24h, 25h, 26h, 27h, 28h, 29h, 4Fh, 2Ch, 51h, 2Bh, 57h, 49h    ; 30h
        defb 55h, 01h, 02h, 03h, 04h, 05h, 06h, 07h, 08h, 09h, 0Ah, 0Bh, 0Ch, 0Dh, 0Eh, 0Fh    ; 40h
        defb 10h, 11h, 12h, 13h, 14h, 15h, 16h, 17h, 18h, 19h, 1Ah, 52h, 59h, 54h, 50h, 45h    ; 50h
        defb 0C7h, 0C8h, 0C9h, 0CAh, 0CBh, 0CCh, 0CDh, 0CEh, 0CFh, 0DFh, 0E7h, 0E8h, 0E5h, 0E9h, 0ECh, 0EDh    ; 60h
        defb 0D0h, 0D1h, 0D2h, 0D3h, 0D4h, 0D5h, 0D6h, 0D7h, 0D8h, 0D9h, 0DAh, 0DBh, 0DCh, 0DDh, 0DEh, 0C0h    ; 70h
        defb 80h, 0BDh, 9Dh, 0B1h, 0B5h, 0B9h, 0B4h, 9Eh, 0B2h, 0B6h, 0BAh, 0BEh, 9Fh, 0B3h, 0B7h, 0BBh    ; 80h
        defb 0BFh, 0A3h, 85h, 0A4h, 0A5h, 0A6h, 94h, 87h, 88h, 9Ch, 82h, 98h, 84h, 92h, 90h, 83h    ; 90h
        defb 91h, 81h, 9Ah, 97h, 93h, 95h, 89h, 0A1h, 0AFh, 8Bh, 86h, 96h, 0A2h, 0ABh, 0AAh, 8Ah    ; A0h
        defb 8Eh, 0B0h, 0ADh, 8Dh, 0A7h, 0A8h, 0A9h, 8Fh, 8Ch, 0AEh, 0ACh, 9Bh, 0A0h, 99h, 0BCh, 0B8h    ; B0h
        defb 40h, 3Bh, 3Ah, 70h, 3Ch, 71h, 5Ah, 3Dh, 43h, 56h, 3Fh, 1Eh, 4Ah, 1Ch, 5Dh, 3Eh    ; C0h
        defb 5Ch, 1Fh, 5Fh, 5Eh, 37h, 7Bh, 7Fh, 36h, 7Ah, 7Eh, 33h, 4Bh, 4Ch, 1Dh, 6Ch, 5Bh    ; D0h
        defb 78h, 41h, 35h, 34h, 74h, 30h, 38h, 75h, 39h, 4Dh, 6Fh, 6Eh, 32h, 77h, 76h, 72h    ; E0h
        defb 73h, 47h, 7Ch, 53h, 31h, 4Eh, 6Dh, 48h, 46h, 7Dh, 44h, 1Bh, 58h, 79h, 42h, 60h    ; F0h

; v_guess: gmode = 0 text, 1 hex: by the argument (View as text / hex), else by the first 512 bytes of the open file
; (more than 1/8 control codes other than TAB, LF, CR, EOF 1Ah: hex); cr_only = 1 when they have CR and no LF (the line
; ends of the MZ, set_eol). Reads them (gn bytes) to BUF
v_guess:
        xor a
        ld (cr_only),a
        ld (lf_seen),a
        ld hl,(fsize+2)         ; n = the size, at most 512
        ld a,h
        or l
        ld bc,512
        jr nz,vg_n
        ld hl,(fsize)
        or a
        sbc hl,bc
        jr nc,vg_n
        ld bc,(fsize)
vg_n:
        ld (gn),bc
        ld hl,BUF
        call API_FREAD
        ld hl,BUF
        ld bc,(gn)
        ld de,0                 ; the control codes
vg_loop:
        ld a,b
        or c
        jr z,vg_done
        ld a,(hl)
        inc hl
        dec bc
        cp 20h
        jr nc,vg_loop
        cp 09h
        jr z,vg_loop
        cp 0Ah
        jr z,vg_lf
        cp 0Dh
        jr z,vg_cr
        cp 1Ah
        jr z,vg_loop
        inc de
        jr vg_loop
vg_lf:
        ld (lf_seen),a
        jr vg_loop
vg_cr:
        ld (cr_only),a
        jr vg_loop
vg_done:
        ld a,(lf_seen)          ; CR and no LF: the line ends of the MZ
        or a
        jr z,vg_eol
        xor a
        ld (cr_only),a
vg_eol:
        ld a,(varg)             ; the argument decides (View as text / hex)
        ld c,0
        cp VA_TEXT
        jr z,vg_set
        inc c
        cp VA_HEX
        jr z,vg_set
        ex de,hl                ; 8 * the control codes > n: hex
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(gn)
        ld c,0
        or a
        sbc hl,de
        jr z,vg_set
        jr c,vg_set
        inc c
vg_set:
        ld a,c
        ld (gmode),a
        ret

s_nofile:
        defb 'Select a file to view.', 0
s_err:
        defb 'Cannot read the file.', 0
        include "viewer.inc"
        include "head.inc"
RW_FIRST    equ 1
RW_LAST     equ ROWS_V
        include "rows.inc"

s_text:
        defb '   TEXT', 0
s_hex:
        defb '   HEX', 0
s_sharp:
        defb ' SHARP', 0
s_sharpjp:
        defb ' SHARP JP', 0
s_jfont:
        defb '/unicard/umgr/fonts/japan.cgf', 0
s_keys:
        defb ' ESC back  TAB text/hex  SHIFT+A Sharp/JP  SHIFT+F find, N next  SHIFT+arrows', 0
s_ftitle:
        defb 'Find', 0
s_fask:
        defb 'Find the text (any case):', 0
s_fsearch:
        defb 'Searching, ESC stops: ', 0
s_nf:
        defb ' not found.', 0
s_nfq:
        defb ' not found to the end.', 0Dh
        defb 'Search from the start?', 0

; ---- variables ----
path:       defw 0
fsize:      defs 4
base:       defs 4
blen:       defw 0
top:        defs 4
newtop:     defs 4
lasttop:    defs 4
lt_ok:      defb 0              ; 1 = lasttop holds the last text page
ba_hi:      defb 0
savetop:    defs 4
savenew:    defs 4
savetop2:   defs 4
wend:       defs 4
cand:       defs 4
cur:        defs 4
tmp32:      defs 4
tmp2:       defs 4
tmp3:       defs 4
mode:       defb 0
sharp:      defb 0              ; 0 CP852, SH_EU, SH_JP
pat:        defs PATMAX+1       ; the search: the text, its upper case, its length
patu:       defs PATMAX+1
patlen:     defb 0
fvalid:     defb 0              ; foff holds the one found
fmark:      defb 0              ; invert it after the drawing
fstop:      defb 0
lastpct:    defb 0FFh           ; the percent shown by the bar of the search (FFh none yet)
sckey:      defw 0              ; the scan: E = 20h for a letter (OR) else 0, D = the first character to find
pg_f:       defs 4              ; the size shifted for the percent
carry:      defb 0
foff:       defs 4
fstart:     defs 4
spos:       defs 4
nread:      defw 0
ntotal:     defw 0
oa_off:     defw 0
mf_rowp:    defw 0
mf_y:       defb 0
qbuf:       defs PATMAX+48
sf_made:    defb 0              ; the mode of the font at SF_HI (sf_build)
eol:        defb 0Ah, 0Dh       ; the line end, the other one (skipped): set_eol
sf_tab:     defs 8              ; API_FONT: the pages of the Sharp font
zero8:      defs 8
seekok:     defb 0              ; the card SEEKs (CAP_REV2)
drawn:      defb 0              ; rowst holds the page on the screen
rowst:      defs (ROWS_V+1)*4   ; file offsets where the rows 1-23 start, then where the last one ends
nload:      defb 0              ; window loads (for the tests)
special:    defb 0              ; the special viewer of the file's extension: its number + 1 (0 none)
varg:       defb 0              ; the argument of the call (VA_*)
gmode:      defb 0              ; v_guess: 0 text, 1 hex
gn:         defw 0              ; v_guess: the bytes looked at
cr_only:    defb 0              ; v_guess: CR and no LF in them (non-zero: the line end CR also in CP852, set_eol)
lf_seen:    defb 0
lp:         defw 0
line:       defs 84
scratch:    defs 256

mod_end:
SF_HI       equ (mod_end+255)/256   ; the Sharp font: 8 pages after the module (not in its file), then its source
CGBUF       equ (mod_end+255)/256*256+800h  ; the CG-ROM or the Japanese font (4 KB)
