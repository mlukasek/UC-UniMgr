; Module MDVIEW: Markdown (.md) on the screen, also the manual of the manager (F1 Help, Manual: the pages
; /unicard/umgr/help/EN or CS/*.MD, the language in /unicard/umgr/help.cfg). V or F3 on an .md file (the module view
; hands it over), CR on it.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; The file (at most TEXT_MAX bytes; a bigger one goes to the module view as text) is read into 7500h-BEFFh
; (MF_DIRAREA; 6000h-74FFh the bold, italic and underlined fonts, fontvar.inc), UTF-8 turned into the font's CP852 in place (a file that is not UTF-8 stays as it is), the CRs
; dropped. One pass then lays it out into the display lines (an entry of DL_SIZE bytes each after the module's code:
; where it starts, its kind, its indent, the inline state at its start); a display line is drawn again from these by
; the same walker (wk_line) that laid it out, so the breaks are the same.
; Markdown: headings # to ###### (H1, H2 underlined), paragraphs wrapped at words, lists - * + and 1. (nested by
; their spaces), quotes >, code blocks ```, rules ---, tables | with the columns' widths; inline **bold**, *italic*
; and _italic_ (not inside a word: snake_case stays), `code`, [links](target) and \ escapes. The fonts (the author
; 2026-11-25): headings and bold bold, italic italic (2 px), links underlined; colours: headings, bold and links
; yellow, code black on yellow.
; Keys: arrows a line, LEFT / RIGHT and SHIFT+UP / DOWN a page, SHIFT+LEFT / RIGHT the start, the end; TAB / SHIFT+TAB
; the next, the previous link (a bar; the screen moves to it), CR opens it (a .md file: here, back by ESC; #anchor:
; its heading; another file: the module view); ESC back (the previous page, else out); L the other language of the
; manual.

        include "umx.inc"

FV_HI       equ 60h             ; the fonts of the styles (fontvar.inc): 6000h-74FFh
TEXT        equ 7500h           ; the file, 00h at its end
TEXT_MAX    equ 0BF00h-TEXT     ; (7500h-BEFFh, 18.5 KB)
HIST        equ 0FB00h          ; the pages to go back to: HMAX x (a path of HPATH bytes, the top line)
HMAX        equ 8
HPATH       equ 126
HENT        equ HPATH+2
ENT_END     equ HIST            ; the display lines: from mod_end up to here
DL_SIZE     equ 5               ; +0 the start (2), +2 the kind, +3 the indent, +4 the inline state
ROWS_V      equ 23
COLS_V      equ 80
TBL_MAX     equ 16              ; tables of a file, their columns (widths in tblw)
TBL_COLS    equ 8
LK_MAX      equ 8               ; links of a display line

DK_BLANK     equ 0               ; kinds of a display line
DK_PARA      equ 1
DK_H1        equ 2               ; DK_H1-K_H6: 2-7
DK_HUL1      equ 8               ; the underline of an H1 (the indent: its length)
DK_HUL2      equ 9
DK_LIST      equ 10
DK_QUOTE     equ 11
DK_CODE      equ 12
DK_HR        equ 13
DK_TROW      equ 14              ; a table row (the indent: the table)
DK_TSEP      equ 15              ; |---|: the line under the head
DK_TTOP      equ 16              ; the top and the bottom line of a table (the author 2026-11-25: "Mohla by tabulka
DK_TBOT      equ 17              ; v md být dole a nahoře hezky uzavřená?")
DKF_FIRST    equ 80h             ; the first display line of its block
IS_BOLD     equ 1               ; the inline state
IS_CODE     equ 2
IS_LINK     equ 4
IS_ITAL     equ 8

GL_BULLET   equ 0FEh            ; the font (CP852)
GL_VBAR     equ 0B3h
GL_HBAR     equ 0C4h
GL_DBAR     equ 0CDh
GL_CROSS    equ 0C5h
GL_LTEE     equ 0C3h
GL_RTEE     equ 0B4h

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_VIEW+MF_DIRAREA, MENU_HELP, 'M', 0
        defw mod_end-MOD_BASE
        defw md_help, md_file
        defw 0
        defb 'Manual'
        defs MOD_BASE+MH_EXTS-$
        defb 'MD', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        defs MOD_BASE+MH_LEN-$

; ---- md_help: the manual (F1 Help, Manual): INDEX.MD of the language in help.cfg ----
md_help:
        call md_init
        call lang_load
        ld de,cpath
        ld hl,s_helpdir
        call API_STRCPY
        ld a,(lang)
        ld (de),a
        inc de
        ld a,(lang+1)
        ld (de),a
        inc de
        ld hl,s_index
        call API_STRCPY
        jp md_start

; ---- md_file: HL = full path, A = type, B = flags ----
md_file:
        bit 0,b
        jr z,mf_file
        ld hl,s_nofile
        jp API_MSG
mf_file:
        push hl
        call md_init
        pop hl
        ld de,cpath
        call API_STRCPY
md_start:
        call md_load
        ret c
        call md_screen
        jp md_loop

; md_init: the colours, no pages to go back to
md_init:
        xor a
        ld (hdepth),a
        call API_INFO
        ld de,CI_COLOR
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        ld (color),a
        or a                    ; the headings: bold, yellow
        ld a,A_NORM+ST_BOLD
        jr z,mi_h
        ld a,A_HI+ST_BOLD
mi_h:
        ld (hattr),a
        jp fv_build

; ---- md_load: the file cpath read, converted, laid out (top 0, no link chosen). Out: CF = 1 not shown (an error
;      shown; too big: handed to view as text) ----
md_load:
        ld hl,cpath
        ld a,FA_READ
        call API_FOPEN
        jr c,ml_err
        ld hl,fsize
        call API_FSIZE
        ld hl,(fsize+2)
        ld a,h
        or l
        jr nz,ml_big
        ld hl,(fsize)
        ld de,TEXT_MAX
        or a
        sbc hl,de
        jr nc,ml_big
        ld hl,TEXT
        ld bc,(fsize)
        call API_FREAD
        call API_FCLOSE
        ld hl,(fsize)
        ld de,TEXT
        add hl,de
        ld (hl),0
        call md_conv
        call md_layout
        ld hl,0
        ld (top),hl
        dec hl
        ld (sel_line),hl
        or a
        ret
ml_big:
        call API_FCLOSE
        ld hl,s_big
        call API_MSG
        call md_topath
        call vw_text
        ld a,1                  ; (handed to view)
        ld (handed),a
        scf
        ret
ml_err:
        xor a
        ld (handed),a
        ld a,UC_STORNO
        out (UC_CMD),a
        ld de,tbuf
        ld hl,s_cannot
        call API_STRCPY
        ld hl,cpath
        call API_STRCPY
        ld hl,tbuf
        call API_MSG
        scf
        ret

; md_topath: pathbuf = cpath (what the next module gets: view)
md_topath:
        call API_INFO
        ld de,CI_PATHBUF
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,cpath
        jp API_STRCPY

; ==== UTF-8 -> CP852 ====

; md_conv: the text in place: UTF-8 (when all of it is valid UTF-8) to the font's CP852, the CRs and a BOM dropped
md_conv:
        ld a,1
        ld (utf),a
        ld hl,TEXT
mcv_check:
        ld a,(hl)
        or a
        jr z,mcv_go
        inc hl
        cp 80h
        jr c,mcv_check
        ld b,1
        cp 0C2h
        jr c,mcv_bad
        cp 0E0h
        jr c,mcv_cont
        inc b
        cp 0F0h
        jr c,mcv_cont
        inc b
        cp 0F5h
        jr nc,mcv_bad
mcv_cont:
        ld a,(hl)
        and 0C0h
        cp 80h
        jr nz,mcv_bad
        inc hl
        djnz mcv_cont
        jr mcv_check
mcv_bad:
        xor a
        ld (utf),a
mcv_go:
        ld hl,TEXT              ; HL reads, DE writes
        ld d,h
        ld e,l
        ld a,(hl)               ; a BOM
        cp 0EFh
        jr nz,mcv_loop
        inc hl
        ld a,(hl)
        cp 0BBh
        jr nz,mcv_nobom
        inc hl
        ld a,(hl)
        cp 0BFh
        jr nz,mcv_nobom
        inc hl
        jr mcv_loop
mcv_nobom:
        ld hl,TEXT
mcv_loop:
        ld a,(hl)
        inc hl
        or a
        jr z,mcv_end
        cp 0Dh
        jr z,mcv_loop
        cp 80h
        jr c,mcv_put
        ld c,a
        ld a,(utf)
        or a
        ld a,c
        jr z,mcv_put
        cp 0E0h                 ; 2 bytes: 5 + 6 bits
        jr nc,mcv_3
        and 1Fh
        ld b,a
        ld a,(hl)
        inc hl
        and 3Fh
        ld c,a                  ; BC = 00000bbb bbcccccc -> HL
        ld a,b
        rrca
        rrca
        and 7
        push af
        ld a,b
        rrca
        rrca
        and 0C0h
        or c
        ld c,a
        pop af
        ld b,a
        push hl
        ld h,b
        ld l,c
        call md_glyph
        pop hl
        jr mcv_put
mcv_3:
        cp 0F0h
        jr nc,mcv_4
        and 0Fh                 ; 3 bytes: 4 + 6 + 6 bits
        rlca
        rlca
        rlca
        rlca
        ld b,a
        ld a,(hl)
        inc hl
        and 3Fh
        ld c,a
        rrca
        rrca
        and 0Fh
        or b
        ld b,a                  ; high byte
        ld a,c
        rrca
        rrca
        and 0C0h
        ld c,a
        ld a,(hl)
        inc hl
        and 3Fh
        or c
        push hl
        ld h,b
        ld l,a
        call md_glyph
        pop hl
        jr mcv_put
mcv_4:
        inc hl                  ; 4 bytes: outside the font
        inc hl
        inc hl
        ld a,'?'
mcv_put:
        ld (de),a
        inc de
        jr mcv_loop
mcv_end:
        ld (de),a
        ret

; md_glyph: the code point HL -> A, a character of the font (tools/gentermtab.py: tt_lat, tt_box, tt_misc), else '?'
md_glyph:
        ld a,h
        or a
        jr nz,mg_high
        ld a,l
        cp 0A0h
        jr c,mg_q
        sub 0A0h
        jr mg_lat
mg_high:
        dec a
        jr nz,mg_box
        ld a,l
        cp 80h
        jr nc,mg_misc
        add a,60h
mg_lat:
        ld hl,tt_lat
mg_tab:
        add a,l
        ld l,a
        jr nc,mg_tab1
        inc h
mg_tab1:
        ld a,(hl)
        ret
mg_box:
        ld a,h
        cp 25h
        jr nz,mg_misc
        ld a,l
        cp 0A0h
        jr nc,mg_misc
        ld hl,tt_box
        jr mg_tab
mg_misc:
        ex de,hl
        push de
        ld hl,tt_misc
mgm_next:
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld c,a
        or b
        jr z,mgm_none
        ld a,(hl)
        inc hl
        push af
        ld a,c
        cp e
        jr nz,mgm_no
        ld a,b
        cp d
        jr nz,mgm_no
        pop af
        pop de
        ret
mgm_no:
        pop af
        jr mgm_next
mgm_none:
        pop de
mg_q:
        ld a,'?'
        ret

; ==== the block structure ====

; skip_sp: HL past spaces and TABs. Keeps BC, DE
skip_sp:
        ld a,(hl)
        cp ' '
        jr z,ssp_next
        cp 09h
        ret nz
ssp_next:
        inc hl
        jr skip_sp

; md_blank: Z when the line HL is empty (spaces up to LF or the end). Keeps HL
md_blank:
        push hl
        call skip_sp
        ld a,(hl)
        pop hl
        or a
        ret z
        cp 0Ah
        ret

; md_nextln: HL = the start of the next line (past the LF), or on the end
md_nextln:
        ld a,(hl)
        or a
        ret z
        inc hl
        cp 0Ah
        jr nz,md_nextln
        ret

; md_bstart: Z when a block starts at the line HL (a heading, a quote, a table, a code fence, a rule, a list item)
md_bstart:
        push hl
        call skip_sp
        ld a,(hl)
        cp '#'
        jr z,mbs_end
        cp '>'
        jr z,mbs_end
        cp '|'
        jr z,mbs_end
        call md_fence
        jr z,mbs_end
        call md_hr
        jr z,mbs_end
        call md_lmark
mbs_end:
        pop hl
        ret

; md_fence: Z when HL is at ``` (keeps HL)
md_fence:
        ld a,(hl)
        cp '`'
        ret nz
        push hl
        inc hl
        ld a,(hl)
        cp '`'
        jr nz,mfe_end
        inc hl
        ld a,(hl)
        cp '`'
mfe_end:
        pop hl
        ret

; md_hr: Z when the line from HL (its first non-space) is a rule: 3 or more of - * _ and spaces only (keeps HL)
md_hr:
        ld a,(hl)
        cp '-'
        jr z,mhr_c
        cp '*'
        jr z,mhr_c
        cp '_'
        ret nz
mhr_c:
        push hl
        ld c,a
        ld b,0
mhr_loop:
        ld a,(hl)
        inc hl
        cp c
        jr nz,mhr_sp
        inc b
        jr mhr_loop
mhr_sp:
        cp ' '
        jr z,mhr_loop
        cp 09h
        jr z,mhr_loop
        or a
        jr z,mhr_eol
        cp 0Ah
        jr nz,mhr_no
mhr_eol:
        ld a,b
        cp 3
        jr c,mhr_no
        pop hl
        xor a
        ret
mhr_no:
        pop hl
        or 1
        ret

; md_lmark: Z when HL (the first non-space) is a list marker: "- ", "* ", "+ ", "12. ", "3) "; B = its length
; (keeps HL)
md_lmark:
        ld a,(hl)
        cp '-'
        jr z,mlm_sym
        cp '*'
        jr z,mlm_sym
        cp '+'
        jr z,mlm_sym
        push hl
        ld b,0
mlm_dig:
        ld a,(hl)
        cp '0'
        jr c,mlm_nodig
        cp '9'+1
        jr nc,mlm_nodig
        inc hl
        inc b
        ld a,b
        cp 4
        jr c,mlm_dig
        jr mlm_no
mlm_nodig:
        ld a,b
        or a
        jr z,mlm_no
        ld a,(hl)
        cp '.'
        jr z,mlm_dot
        cp ')'
        jr nz,mlm_no
mlm_dot:
        inc hl
        inc b
        ld a,(hl)
        cp ' '
        jr nz,mlm_no
        inc b
        pop hl
        xor a
        ret
mlm_no:
        pop hl
        or 1
        ret
mlm_sym:
        inc hl
        ld a,(hl)
        dec hl
        cp ' '
        ld b,2
        ret

; md_cont: Z when the block of the kind wk_kind goes on at the line HL (a paragraph, a list item: not empty, no
; block starts; a quote: its >), HL = where its text goes on
md_cont:
        ld a,(hl)
        or a
        jr z,mc_no
        call md_blank
        jr z,mc_no
        ld a,(wk_kind)
        cp DK_QUOTE
        jr z,mc_quote
        cp DK_PARA
        jr z,mc_para
        cp DK_LIST
        jr z,mc_para
mc_no:
        or 1
        ret
mc_quote:
        call skip_sp
        ld a,(hl)
        cp '>'
        jr nz,mc_no
        inc hl
        ld a,(hl)
        cp ' '
        jr nz,mc_yes
        inc hl
mc_yes:
        xor a
        ret
mc_para:
        call md_bstart
        jr z,mc_no
        call skip_sp
        xor a
        ret

; ==== the walker: one display line ====

; ---- wk_line: one display line from wk_p (the inline state wk_st) in wk_w columns. Out: wk_p, wk_st after it;
;      wk_end = 1 the block ended (wk_p: the next source line); wk_n its width, wk_nt without the spaces at its end.
;      wk_emit: the characters into lbuf / abuf from the column wk_col (wk_attr: their attribute, 0 by the inline
;      state), the links into lk_*. wk_pipe: a table cell, it ends at '|' (wk_p on it) or at the line's end ----
wk_line:
        xor a
        ld (wk_n),a
        ld (wk_nt),a
        ld (wk_end),a
        ld hl,0
        ld (bp_p),hl
        ld a,(wk_st)            ; the line starts inside a link: its span from here, its target ahead
        and IS_LINK
        jr z,wk_go
        xor a
        ld (lk_start),a
        ld hl,(wk_p)
wkc_find:
        ld a,(hl)
        inc hl
        or a
        jr z,wkc_none
        cp ']'
        jr nz,wkc_find
        ld a,(hl)
        cp '('
        jr nz,wkc_none
        inc hl
        ld (lk_tgt_cur),hl
        jr wk_go
wkc_none:
        ld hl,0
        ld (lk_tgt_cur),hl
wk_go:
        ld hl,(wk_p)
wk_loop:
        ld a,(hl)
        or a
        jp z,wk_eob
        cp 0Ah
        jp z,wk_lf
        ld c,a
        ld a,(wk_st)
        and IS_CODE
        jr z,wk_mark
        ld a,c                  ; in code: only its end
        cp '`'
        jr z,wk_codetgl
        cp '|'
        jp nz,wk_vis
        ld a,(wk_pipe)          ; (a '|' in code stays in the cell)
        jp wk_vis
wk_mark:
        ld a,c
        cp '|'
        jr nz,wk_m2
        ld a,(wk_pipe)
        or a
        jp nz,wk_cellend
        ld a,c
wk_m2:
        cp 5Ch                  ; \: the next character as it is
        jr z,wk_esc
        cp '`'
        jr z,wk_codetgl
        cp '*'
        jr z,wk_star
        cp '_'
        jr z,wk_under
        cp '['
        jp z,wk_lbr
        cp ']'
        jp z,wk_rbr
        cp 09h
        jr nz,wk_vis
        ld c,' '
        jr wk_vis
wk_esc:
        inc hl
        ld a,(hl)
        or a
        jp z,wk_eob
        cp 0Ah
        jp z,wk_lf
        ld c,a
        jr wk_vis
wk_codetgl:
        ld a,(wk_st)
        xor IS_CODE
        ld (wk_st),a
        inc hl
        jr wk_loop
wk_star:
        inc hl
        ld a,(hl)
        cp '*'
        jr z,wk_bold
        dec hl
wk_ital:                        ; a single * or _ at HL: italic on before a word (not before a space or the end),
        ld a,(wk_st)            ; off when on
        and IS_ITAL
        jr nz,wk_itgl
        inc hl
        ld a,(hl)
        dec hl
        cp ' '+1
        jr c,wk_vis
wk_itgl:
        ld a,(wk_st)
        xor IS_ITAL
        ld (wk_st),a
        inc hl
        jp wk_loop
wk_under:                       ; _: italic only at the edge of a word (snake_case stays)
        ld a,(wk_st)
        and IS_ITAL
        jr nz,wku_close
        dec hl                  ; opens: not after a letter or a digit
        ld a,(hl)
        inc hl
        call is_alnum
        jr c,wk_vis
        jr wk_ital
wku_close:
        inc hl                  ; closes: not before a letter or a digit
        ld a,(hl)
        dec hl
        call is_alnum
        jr c,wk_vis
        jr wk_itgl
wk_bold:
        ld a,(wk_st)
        xor IS_BOLD
        ld (wk_st),a
        inc hl
        jp wk_loop

; is_alnum: CF = 1 when A is a letter or a digit (80h-FFh: a letter of CP852). Changes A
is_alnum:
        cp 80h
        ccf
        ret c
        cp '0'
        ccf
        ret nc
        cp '9'+1
        ret c
        and 0DFh
        cp 'A'
        ccf
        ret nc
        cp 'Z'+1
        ret

wk_vis:                         ; the character C at HL
        ld a,c
        cp ' '
        jr nz,wk_vchar
        ld a,(wk_n)
        or a
        jr nz,wk_space
        inc hl                  ; no spaces at the start of a line
        jp wk_loop
wk_space:
        ld b,a
        ld a,(wk_w)
        cp b
        jr nz,wk_bp
        inc hl                  ; full at a space: the break here
        jp wk_brk
wk_bp:                          ; a break after this space, if needed
        push hl
        inc hl
        ld (bp_p),hl
        pop hl
        ld a,(wk_st)
        ld (bp_st),a
        ld a,(wk_n)
        ld (bp_n),a
        ld a,(lk_n)
        ld (bp_lk),a
        ld a,(lk_start)
        ld (bp_lks),a
        jr wk_put
wk_vchar:
        ld a,(wk_n)
        ld b,a
        ld a,(wk_w)
        cp b
        jr nz,wk_put
        ld de,(bp_p)            ; full: back to the last space
        ld a,d
        or e
        jp z,wk_brk             ; none: a hard break here
        ld a,(wk_emit)          ; what was put after it off
        or a
        jr z,wk_back
        ld a,(bp_n)
        ld b,a
        ld a,(wk_n)
        sub b
        ld c,a
        ld a,(wk_col)
        add a,b
        call wk_clear
wk_back:
        ex de,hl
        ld a,(bp_st)
        ld (wk_st),a
        ld a,(bp_n)
        ld (wk_n),a
        ld (wk_nt),a
        ld a,(bp_lk)
        ld (lk_n),a
        ld a,(bp_lks)
        ld (lk_start),a
        jp wk_brk
wk_put:
        ld a,(wk_emit)
        or a
        call nz,wk_emitc
        ld a,(wk_n)
        inc a
        ld (wk_n),a
        ld b,a
        ld a,c
        cp ' '
        jr z,wk_put2
        ld a,b
        ld (wk_nt),a
wk_put2:
        inc hl
        jp wk_loop

wk_lbr:                         ; [: a link when [text](target) follows on the line
        push hl
        call wk_linkok
        pop hl
        jp nz,wk_vis
        ld (lk_tgt_cur),de
        ld a,(wk_st)
        or IS_LINK
        ld (wk_st),a
        ld a,(wk_n)
        ld (lk_start),a
        inc hl
        jp wk_loop
wk_rbr:                         ; ]: the link's end, its (target) skipped
        ld a,(wk_st)
        and IS_LINK
        jp z,wk_vis
        call wk_lkadd
        ld a,(wk_st)
        and 0FFh-IS_LINK
        ld (wk_st),a
        inc hl
        ld a,(hl)
        cp '('
        jp nz,wk_loop
wkr_skip:
        inc hl
        ld a,(hl)
        or a
        jp z,wk_loop
        cp 0Ah
        jp z,wk_loop
        cp ')'
        jr nz,wkr_skip
        inc hl
        jp wk_loop

wk_lf:                          ; the line's end: the block goes on (as a space) or ends
        ld a,(wk_pipe)
        or a
        jr nz,wk_cellend
        push hl
        inc hl
        call md_cont
        pop de
        jr nz,wk_lfend
        dec hl                  ; a space between the lines (HL + 1: where the text goes on)
        ld c,' '
        jp wk_vis
wk_lfend:
        ex de,hl
        inc hl
wk_eob:
        ld a,1
        ld (wk_end),a
wk_cellend:
wk_brk:
        ld (wk_p),hl
        ld a,(wk_st)            ; a link going on: its span up to here
        and IS_LINK
        ret z
        jp wk_lkadd

; wk_linkok: Z when [text](target) starts at HL ([), DE = the target (past '('); on one line
wk_linkok:
        inc hl
wlo_text:
        ld a,(hl)
        inc hl
        or a
        jr z,wlo_no
        cp 0Ah
        jr z,wlo_no
        cp ']'
        jr nz,wlo_text
        ld a,(hl)
        cp '('
        jr nz,wlo_no
        inc hl
        ld d,h
        ld e,l
wlo_tgt:
        ld a,(hl)
        inc hl
        or a
        jr z,wlo_no
        cp 0Ah
        jr z,wlo_no
        cp ')'
        jr nz,wlo_tgt
        xor a
        ret
wlo_no:
        or 1
        ret

; wk_lkadd: the link from lk_start to wk_n into lk_* (when drawn). Keeps HL
wk_lkadd:
        ld a,(wk_emit)
        or a
        ret z
        ld a,(lk_n)
        cp LK_MAX
        ret nc
        ld a,(lk_start)
        ld b,a
        ld a,(wk_n)
        sub b
        ret z
        ret c
        push hl
        ld c,a                  ; its length
        ld a,(lk_n)
        ld e,a
        ld d,0
        ld hl,lk_len
        add hl,de
        ld (hl),c
        ld hl,lk_col
        add hl,de
        ld a,(wk_col)
        add a,b
        ld (hl),a
        ld hl,lk_tgt
        add hl,de
        add hl,de
        ld bc,(lk_tgt_cur)
        ld (hl),c
        inc hl
        ld (hl),b
        ld hl,lk_n
        inc (hl)
        pop hl
        ret

; wk_emitc: the character C at the column wk_col + wk_n (the attribute by wk_attr or the inline state). Keeps BC, HL
wk_emitc:
        ld a,(wk_col)
        ld b,a
        ld a,(wk_n)
        add a,b
        cp COLS_V
        ret nc
        push bc
        push hl
        ld e,a
        ld d,0
        ld hl,lbuf
        add hl,de
        ld a,c
        cp 20h
        jr nc,wke_c
        ld a,'.'
wke_c:
        ld (hl),a
        ld hl,abuf
        add hl,de
        call wk_attrnow
        ld (hl),a
        pop hl
        pop bc
        ret

; wk_attrnow: A = the attribute of a character now (the colour A_* and the style ST_*): by the inline state, in a
; heading its attribute (wk_attr) with the styles of the inline state. Keeps BC, HL
wk_attrnow:
        push hl
        ld a,(wk_st)
        and 0Fh
        ld e,a
        ld d,0
        ld hl,st_mono
        ld a,(color)
        or a
        jr z,wan_tab
        ld hl,st_col
wan_tab:
        add hl,de
        ld e,(hl)
        pop hl
        ld a,(wk_attr)          ; a heading: its attribute with the styles of the text in it
        or a
        ld a,e
        ret z
        and ST_MASK
        ld e,a
        ld a,(wk_attr)
        or e
        ret
st_col:                         ; the inline state (bold 1, code 2, link 4, italic 8) -> the colour and the style:
        defb 000h, 012h, 005h, 005h, 042h, 052h, 045h, 045h, 020h, 032h, 005h, 005h, 062h, 072h, 045h, 045h
st_mono:                        ; code black on yellow, bold and links yellow; bold, italic, links underlined
        defb 000h, 010h, 000h, 000h, 040h, 050h, 040h, 040h, 020h, 030h, 000h, 000h, 060h, 070h, 040h, 040h

; wk_clear: C cells from the column A blank again. Keeps DE, HL
wk_clear:
        ld b,a
        ld a,c
        or a
        ret z
        push de
        push hl
        ld e,b
        ld d,0
        ld hl,lbuf
        add hl,de
        push hl
        ld hl,abuf
        add hl,de
        ex de,hl
        pop hl
wcl_loop:
        ld a,b
        cp COLS_V
        jr nc,wcl_end
        ld (hl),' '
        xor a
        ld (de),a
        inc hl
        inc de
        inc b
        dec c
        jr nz,wcl_loop
wcl_end:
        pop hl
        pop de
        ret

; ==== the layout ====

; add_entry: the display line e_ptr, e_kind, e_ind, e_st (dropped when they are full)
add_entry:
        ld hl,(ent_wp)
        push hl
        ld de,ENT_END-DL_SIZE
        or a
        sbc hl,de
        pop hl
        ret nc
        ld de,(e_ptr)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(e_kind)
        ld (hl),a
        inc hl
        ld a,(e_ind)
        ld (hl),a
        inc hl
        ld a,(e_st)
        ld (hl),a
        inc hl
        ld (ent_wp),hl
        ld hl,(nlines)
        inc hl
        ld (nlines),hl
        ret

; md_layout: the display lines of the text
md_layout:
        ld hl,mod_end
        ld (ent_wp),hl
        ld hl,0
        ld (nlines),hl
        xor a
        ld (tbl_n),a
        ld (e_st),a
        inc a
        ld (prevblank),a        ; (no empty line at the start)
        ld hl,TEXT
ly_line:
        ld a,(hl)
        or a
        ret z
        call md_blank
        jr nz,ly_block
        call md_nextln          ; an empty line: one between the blocks
        ld a,(prevblank)
        or a
        jr nz,ly_line
        ld a,1
        ld (prevblank),a
        push hl
        ld (e_ptr),hl
        xor a
        ld (e_kind),a
        ld (e_ind),a
        call add_entry
        pop hl
        jr ly_line
ly_block:
        xor a
        ld (prevblank),a
        ld (e_st),a
        push hl
        call skip_sp
        ld a,(hl)
        cp '#'
        jp z,ly_head
        cp '>'
        jp z,ly_quote
        cp '|'
        jp z,ly_table
        call md_fence
        jp z,ly_fence
        call md_hr
        jp z,ly_hr
        call md_lmark
        jp z,ly_list
        ld (wk_p),hl            ; a paragraph
        pop de
        ld a,DK_PARA
        ld (wk_kind),a
        xor a
        ld (e_ind),a
        ld (lfirst),a
        jp ly_wrap

ly_hr:
        pop hl
        ld (e_ptr),hl
        ld a,DK_HR
        ld (e_kind),a
        call add_entry
        ld hl,(e_ptr)
        call md_nextln
        jp ly_line

ly_fence:                       ; a code block: its lines up to the closing ```
        pop hl
        call md_nextln
lf_line:
        ld a,(hl)
        or a
        jp z,ly_line
        push hl
        call skip_sp
        call md_fence
        pop hl
        jr z,lf_end
        ld (e_ptr),hl
        ld a,DK_CODE
        ld (e_kind),a
        xor a
        ld (e_ind),a
        push hl
        call add_entry
        pop hl
        call md_nextln
        jr lf_line
lf_end:
        call md_nextln
        jp ly_line

ly_head:                        ; # to ######: the level, the text after the spaces
        pop de
        ld b,0
lh_count:
        ld a,(hl)
        cp '#'
        jr nz,lh_text
        inc hl
        inc b
        jr lh_count
lh_text:
        ld a,b
        cp 7
        jr c,lh_lvl
        ld b,6
lh_lvl:
        call skip_sp
        ld (wk_p),hl
        ld a,b
        inc a                   ; DK_H1-1+level
        ld (wk_kind),a
        ld (hlvl),a
        xor a
        ld (e_ind),a
        ld (lfirst),a
        call ly_wrap1           ; its lines (hlen: the first one's width)
        ld a,(hlvl)             ; H1, H2: underlined
        cp DK_H1+2
        jr nc,lh_end
        add a,DK_HUL1-DK_H1
        ld (e_kind),a
        ld a,(hlen)
        ld (e_ind),a
        ld hl,(wk_p)
        ld (e_ptr),hl
        call add_entry
lh_end:
        ld hl,(wk_p)
        jp ly_line

ly_quote:                       ; > the text
        pop de
        inc hl
        ld a,(hl)
        cp ' '
        jr nz,lq_text
        inc hl
lq_text:
        ld (wk_p),hl
        ld a,DK_QUOTE
        ld (wk_kind),a
        ld a,2
        ld (e_ind),a
        xor a
        ld (lfirst),a
        jp ly_wrap

ly_list:                        ; a list item: the first display line from the line's start (its marker drawn)
        pop de                  ; DE = the line's start
        push hl
        or a
        sbc hl,de               ; the spaces before the marker
        ld a,l
        add a,b                 ; + the marker: the indent of its text
        cp COLS_V-20
        jr c,ll_ind
        ld a,COLS_V-20
ll_ind:
        ld (e_ind),a
        pop hl
        ld c,b
        ld b,0
        add hl,bc               ; the text
        ld (wk_p),hl
        ld (lstart),de
        ld a,1
        ld (lfirst),a
        ld a,DK_LIST
        ld (wk_kind),a
        jp ly_wrap

; ly_wrap: the display lines of a block (wk_p, wk_kind, e_ind; lfirst: the first one from lstart) up to its end
ly_wrap:
        call ly_wrap1
        ld hl,(wk_p)
        jp ly_line
ly_wrap1:
        xor a
        ld (wk_st),a
        ld (wk_emit),a
        ld (wk_pipe),a
        ld a,DKF_FIRST
        ld (kfirst),a
        ld a,0FFh
        ld (hlen),a
lw_loop:
        ld hl,(wk_p)
        ld a,(lfirst)
        or a
        jr z,lw_ptr
        xor a
        ld (lfirst),a
        ld hl,(lstart)
lw_ptr:
        ld (e_ptr),hl
        ld a,(wk_kind)
        ld b,a
        ld a,(kfirst)
        or b
        ld (e_kind),a
        xor a
        ld (kfirst),a
        ld a,(wk_st)
        ld (e_st),a
        call add_entry
        ld a,(e_ind)
        ld b,a
        ld a,COLS_V
        sub b
        ld (wk_w),a
        call wk_line
        ld a,(hlen)             ; the first line's width (a heading's underline)
        inc a
        jr nz,lw_len
        ld a,(wk_nt)
        ld (hlen),a
lw_len:
        ld a,(wk_end)
        or a
        jr z,lw_loop
        ret

ly_table:                       ; the rows starting with |: the columns' widths, then a display line a row
        pop hl
        ld a,(tbl_n)
        cp TBL_MAX
        jr c,lt_new
        ld (e_ptr),hl           ; too many tables: as code
        ld a,DK_CODE
        ld (e_kind),a
        xor a
        ld (e_ind),a
        push hl
        call add_entry
        pop hl
        call md_nextln
        jp ly_line
lt_new:
        ld (tstart),hl
        call tbl_widths         ; the widths of the table tbl_n
        ld a,DK_TTOP            ; its top line
        call lt_border
        ld hl,(tstart)
lt_row:
        push hl
        call skip_sp
        ld a,(hl)
        pop hl
        cp '|'
        jr nz,lt_end
        ld (e_ptr),hl
        push hl
        call tbl_sep
        ld a,DK_TSEP
        jr z,lt_kind
        ld a,DK_TROW
lt_kind:
        ld (e_kind),a
        ld a,(tbl_n)
        ld (e_ind),a
        call add_entry
        pop hl
        call md_nextln
        jr lt_row
lt_end:
        ld (tstart),hl          ; its bottom line
        ld a,DK_TBOT
        call lt_border
        ld hl,tbl_n
        inc (hl)
        ld hl,(tstart)
        jp ly_line
lt_border:                      ; a line of the kind A of the table tbl_n (at tstart)
        ld (e_kind),a
        ld hl,(tstart)
        ld (e_ptr),hl
        ld a,(tbl_n)
        ld (e_ind),a
        xor a
        ld (e_st),a
        jp add_entry

; tbl_sep: Z when the line HL is a table separator (only | - : and spaces). Keeps HL
tbl_sep:
        push hl
ts_loop:
        ld a,(hl)
        inc hl
        or a
        jr z,ts_yes
        cp 0Ah
        jr z,ts_yes
        cp '|'
        jr z,ts_loop
        cp '-'
        jr z,ts_loop
        cp ':'
        jr z,ts_loop
        cp ' '
        jr z,ts_loop
        pop hl
        or 1
        ret
ts_yes:
        pop hl
        xor a
        ret

; tbl_wp: HL = the widths of the table tbl_n (TBL_COLS bytes)
tbl_wp:
        ld a,(tbl_n)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,tblw
        add hl,de
        ret

; tbl_widths: the widths of the columns of the table from tstart (its rows, not the separators)
tbl_widths:
        xor a
        ld (wk_emit),a
        call tbl_wp
        ld b,TBL_COLS
tw_clr:
        ld (hl),0
        inc hl
        djnz tw_clr
        ld hl,(tstart)
tw_row:
        push hl
        call skip_sp
        ld a,(hl)
        cp '|'
        jr nz,tw_end
        pop hl
        push hl
        call tbl_sep
        jr z,tw_next
        pop hl
        push hl
        call skip_sp
        inc hl                  ; past the first |
        xor a
        ld (tcol),a
tw_cell:
        ld a,(hl)               ; the line's end
        or a
        jr z,tw_next
        cp 0Ah
        jr z,tw_next
        ld (wk_p),hl
        call tbl_cell           ; wk_nt its width, wk_p after it
        ld a,(tcol)
        cp TBL_COLS
        jr nc,tw_skip
        call tbl_wp
        ld a,(tcol)
        ld e,a
        ld d,0
        add hl,de
        ld a,(wk_nt)
        cp (hl)
        jr c,tw_skip
        ld (hl),a
tw_skip:
        ld hl,tcol
        inc (hl)
        ld hl,(wk_p)
        ld a,(hl)
        cp '|'
        jr nz,tw_next
        inc hl
        jr tw_cell
tw_next:
        pop hl
        call md_nextln
        jr tw_row
tw_end:
        pop hl
        ret

; tbl_cell: the cell from wk_p up to its | or the line's end (wk_nt: its width; drawn with wk_emit)
tbl_cell:
        ld a,1
        ld (wk_pipe),a
        ld a,DK_TROW
        ld (wk_kind),a
        xor a
        ld (wk_st),a
        ld a,COLS_V
        ld (wk_w),a
        call wk_line
        xor a
        ld (wk_pipe),a
        ret

; ==== drawing ====

; ent_ptr: HL = the entry of the display line HL
ent_ptr:
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,mod_end
        add hl,de
        ret

; md_render: lbuf, abuf = the display line r_line, its links in lk_*
md_render:
        ld hl,lbuf
        ld b,COLS_V
mr_clr:
        ld (hl),' '
        inc hl
        djnz mr_clr
        ld hl,abuf
        ld b,COLS_V
mr_clra:
        ld (hl),A_NORM
        inc hl
        djnz mr_clra
        xor a
        ld (lk_n),a
        ld (lk_start),a
        ld hl,(r_line)
        ld de,(nlines)
        or a
        sbc hl,de
        ret nc                  ; past the end: empty
        ld hl,(r_line)
        call ent_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (wk_p),de
        ld a,(hl)
        ld (r_kind),a
        inc hl
        ld a,(hl)
        ld (r_ind),a
        inc hl
        ld a,(hl)
        ld (wk_st),a
        ld a,1
        ld (wk_emit),a
        xor a
        ld (wk_pipe),a
        ld (wk_attr),a
        ld a,(r_ind)
        ld (wk_col),a
        ld b,a
        ld a,COLS_V
        sub b
        ld (wk_w),a
        ld a,(r_kind)
        and 7Fh
        ld (wk_kind),a
        or a
        ret z                   ; DK_BLANK
        cp DK_HUL1
        jr c,mr_text            ; a paragraph, a heading
        jr z,mr_hul1
        cp DK_HUL2
        jr z,mr_hul2
        cp DK_LIST
        jp z,mr_list
        cp DK_QUOTE
        jr z,mr_quote
        cp DK_CODE
        jp z,mr_code
        cp DK_HR
        jr z,mr_hr
        cp DK_TROW
        jp z,mr_trow
        jp mr_tsep
mr_text:
        cp DK_PARA
        jr z,mr_walk
        ld a,(hattr)            ; a heading
        ld (wk_attr),a
mr_walk:
        jp wk_line
mr_hul1:
        ld c,GL_DBAR
        jr mr_ul
mr_hul2:
        ld c,GL_HBAR
mr_ul:
        ld a,(r_ind)
        ld b,a
        or a
        ret z
        ld hl,lbuf
mr_ulc:
        ld (hl),c
        inc hl
        djnz mr_ulc
        ret
mr_hr:
        ld hl,lbuf
        ld b,COLS_V
mr_hrc:
        ld (hl),GL_HBAR
        inc hl
        djnz mr_hrc
        ret
mr_quote:
        ld a,GL_VBAR
        ld (lbuf),a
        jp wk_line
mr_list:
        ld a,(r_kind)
        and DKF_FIRST
        jp z,wk_line            ; a line going on: at its indent
        ld hl,(wk_p)            ; the first one: the spaces, the marker (a bullet, the number), the text
        ld de,lbuf
mrl_sp:
        ld a,(hl)
        cp ' '
        jr nz,mrl_mark
        inc hl
        inc de
        jr mrl_sp
mrl_mark:
        cp '0'
        jr c,mrl_bullet
        cp '9'+1
        jr nc,mrl_bullet
mrl_num:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        cp ' '
        jr nz,mrl_num
        jr mrl_text
mrl_bullet:
        ld a,GL_BULLET
        ld (de),a
        inc hl
        inc hl
mrl_text:
        ld (wk_p),hl
        jp wk_line
mr_code:
        ld hl,(wk_p)            ; the line as it is, from the column 2, yellow (mono: plain)
        ld de,lbuf+2
        ld b,2
mrc_loop:
        ld a,(hl)
        or a
        jr z,mrc_attr
        cp 0Ah
        jr z,mrc_attr
        inc hl
        cp 09h
        jr z,mrc_tab
        cp 20h
        jr nc,mrc_put
        ld a,'.'
mrc_put:
        call mrc_char
        jr mrc_loop
mrc_tab:
        ld a,' '
        call mrc_char
        ld a,b
        and 3
        cp 2
        jr nz,mrc_tab
        jr mrc_loop
mrc_char:
        ld c,a
        ld a,b
        cp COLS_V
        ret nc
        ld a,c
        ld (de),a
        inc de
        inc b
        ret
mrc_attr:
        ld a,(color)
        or a
        ret z
        ld hl,abuf+2
        ld b,COLS_V-2
mrc_a:
        ld (hl),A_HI
        inc hl
        djnz mrc_a
        ret
mr_trow:                        ; | a | b |: the cells at their columns
        ld a,(r_ind)
        ld (tbl_n),a
        ld hl,(wk_p)
        call skip_sp
        inc hl
        xor a
        ld (tcol),a
        ld a,GL_VBAR
        ld (lbuf),a
        ld a,2
        ld (tx),a
mrt_cell:
        ld a,(hl)
        or a
        ret z
        cp 0Ah
        ret z
        ld a,(tcol)
        cp TBL_COLS
        ret nc
        push hl
        call tbl_wp
        ld a,(tcol)
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)               ; its width
        pop hl
        ld (tw),a
        ld (wk_p),hl
        ld a,(tx)
        ld (wk_col),a
        ld a,1
        ld (wk_pipe),a
        ld a,DK_TROW
        ld (wk_kind),a
        xor a
        ld (wk_st),a
        ld a,(tw)
        or a
        jr nz,mrt_w
        inc a
mrt_w:
        ld (wk_w),a
        call wk_line
        xor a
        ld (wk_pipe),a
        ld a,(tw)               ; the next column
        ld b,a
        ld a,(tx)
        add a,b
        inc a
        cp COLS_V
        ret nc
        ld e,a
        ld d,0
        ld hl,lbuf
        add hl,de
        ld (hl),GL_VBAR
        add a,2
        ld (tx),a
        ld hl,tcol
        inc (hl)
        ld hl,(wk_p)            ; past the |, to the next cell
mrt_skip:
        ld a,(hl)
        or a
        ret z
        cp 0Ah
        ret z
        inc hl
        cp '|'
        jr nz,mrt_skip
        jr mrt_cell
mr_tsep:                        ; |---|---|: a line with crossings; the top and the bottom line of the table with their
        ld a,(wk_kind)          ; corners
        sub DK_TSEP
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,tsep_gl
        add hl,de
        ld de,ts_gl
        ld bc,3
        ldir
        ld a,(r_ind)
        ld (tbl_n),a
        call tbl_wp
        ex de,hl
        ld hl,lbuf
        ld a,(ts_gl)
        ld (hl),a
        inc hl
        ld c,1                  ; the column on the screen
        ld b,TBL_COLS
mts_col:
        ld a,(de)
        or a
        jr z,mts_end
        add a,2
mts_bar:
        push af
        ld a,c
        cp COLS_V
        jr nc,mts_full
        ld (hl),GL_HBAR
        inc hl
        inc c
        pop af
        dec a
        jr nz,mts_bar
        ld a,c
        cp COLS_V
        ret nc
        ld a,(ts_gl+1)
        ld (hl),a
        inc hl
        inc c
        inc de
        djnz mts_col
mts_end:
        dec hl
        ld a,(ts_gl+1)
        cp (hl)
        ret nz
        ld a,(ts_gl+2)
        ld (hl),a
        ret
mts_full:
        pop af
        ret
tsep_gl:                        ; the left end, the crossing, the right end: the separator, the top, the bottom
        defb GL_LTEE, GL_CROSS, GL_RTEE, 0DAh, 0C2h, 0BFh, 0C0h, 0C1h, 0D9h

; md_flush: lbuf, abuf on the row r_row (by runs of one attribute)
md_flush:
        ld c,0
mf_run:
        ld a,c
        cp COLS_V
        jr nc,mf_end
        ld e,c                  ; the run from C
        ld d,0
        ld hl,abuf
        add hl,de
        ld a,(hl)
        ld (fa),a
        ld b,c
mf_len:
        inc hl
        inc b
        ld a,b
        cp COLS_V
        jr nc,mf_draw
        ld a,(fa)
        cp (hl)
        jr z,mf_len
mf_draw:
        push bc
        ld a,(r_row)
        ld d,a
        ld e,c
        call API_GOTO
        ld a,(fa)
        and 0Fh
        call API_ATTR
        ld a,(fa)
        call fv_font
        pop bc
        push bc
        ld e,c
        ld d,0
        ld hl,lbuf
        add hl,de
        ld a,b
        sub c
        ld b,a
        call API_PUTSN
        pop bc
        ld c,b
        jr mf_run
mf_end:
        ld hl,0                 ; the core's font
        call API_FONT
        ld a,A_NORM
        jp API_ATTR

; md_rowdraw: the row A (1-23) with the display line HL
md_rowdraw:
        ld (r_row),a
        ld (r_line),hl
        call md_render
        jp md_flush

; ==== the screen ====

; md_screen: the whole screen, the scroll area rows 1-23 (API_BASE: md_repaint)
md_screen:
        ld hl,md_repaint
        call API_BASE
        call API_CLS
        ld de,1*256+ROWS_V
        call API_SCROLL_AREA
md_repaint:
        call md_head
        call md_rows
        jp md_keys

; md_rows: rows 1-23, the bar of the chosen link
md_rows:
        ld a,1
mrw_loop:
        push af
        ld hl,(top)
        dec a
        ld e,a
        ld d,0
        add hl,de
        pop af
        push af
        call md_rowdraw
        pop af
        inc a
        cp ROWS_V+1
        jr c,mrw_loop
        jp md_bar

; md_head: row 0: the path (its end), the language of the manual
md_head:
        ld a,A_BAR
        call API_ATTR
        ld de,0
        call API_GOTO
        ld hl,cpath
        call API_STRLEN
        ld a,b
        sub 70
        jr c,mh_put
        ld e,a
        ld d,0
        add hl,de
mh_put:
        ld de,tbuf
        ld a,' '
        ld (de),a
        inc de
        call API_STRCPY
        ld hl,tbuf
        ld b,72
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        jp API_CLOCK

; md_keys: row 24
md_keys:
        ld a,A_REV
        call API_ATTR
        ld de,24*256
        call API_GOTO
        ld hl,s_keys
        ld b,COLS_V
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; ==== keys ====

md_loop:
        call API_GETKEY
        jr c,ml_special
        cp 1Bh
        jp z,md_esc
        cp 0Dh
        jp z,md_follow
        cp 09h                  ; TAB: the next link (the author 2026-11-25: TAB jumps over the links, as usual)
        jp z,md_next
        and 0DFh
        cp 'L'
        jp z,md_lang
        jr md_loop
ml_special:
        cp K_STAB               ; SHIFT+TAB: the previous link
        jp z,md_prev
        cp K_ALT+'L'-'A'
        jp z,md_lang
        cp K_DOWN
        jp z,md_down
        cp K_UP
        jp z,md_up
        cp K_PGDN
        jp z,md_pgdn
        cp K_PGUP
        jp z,md_pgup
        cp K_LHOME
        jp z,md_home
        cp K_HOME
        jp z,md_home
        cp K_LEND
        jp z,md_end
        cp K_RIGHT              ; LEFT, RIGHT: a page (as SHIFT+UP, DOWN)
        jp z,md_pgdn
        cp K_LEFT
        jp z,md_pgup
        jr md_loop

; md_maxtop: HL = the last top line (0 when all fit)
md_maxtop:
        ld hl,(nlines)
        ld de,ROWS_V
        or a
        sbc hl,de
        ret nc
        ld hl,0
        ret

md_down:
        call md_maxtop
        ld de,(top)
        or a
        sbc hl,de
        jp z,md_loop
        jp c,md_loop
        inc de
        ld (top),de
        ld hl,(sel_line)        ; the bar scrolled off: no link chosen
        or a
        sbc hl,de
        jr nc,mdd_scroll
        ld hl,0FFFFh
        ld (sel_line),hl
mdd_scroll:
        ld a,1
        call API_SCROLL
        ld hl,(top)
        ld de,ROWS_V-1
        add hl,de
        ld a,ROWS_V
        call md_rowdraw
        jp md_loop
md_up:
        ld hl,(top)
        ld a,h
        or l
        jp z,md_loop
        dec hl
        ld (top),hl
        ld de,ROWS_V
        add hl,de
        ld de,(sel_line)        ; the bar scrolled off below
        inc de
        ld a,d
        or e
        jr z,mdu_scroll
        dec de
        ex de,hl
        or a
        sbc hl,de
        jr c,mdu_scroll
        ld hl,0FFFFh
        ld (sel_line),hl
mdu_scroll:
        ld a,0FFh
        call API_SCROLL
        ld hl,(top)
        ld a,1
        call md_rowdraw
        jp md_loop
md_pgdn:
        ld hl,(top)
        ld de,ROWS_V
        add hl,de
        jr md_settop
md_pgup:
        ld hl,(top)
        ld de,ROWS_V
        or a
        sbc hl,de
        jr nc,md_settop
md_home:
        ld hl,0
        jr md_settop
md_end:
        ld hl,0FFFFh
md_settop:                      ; the top HL (at most the last one), the rows again
        push hl
        call md_maxtop
        pop de
        or a
        sbc hl,de
        add hl,de
        jr c,mst_set
        ex de,hl
mst_set:
        ld de,(top)
        or a
        sbc hl,de
        add hl,de
        jp z,md_loop
        ld (top),hl
        ld hl,0FFFFh
        ld (sel_line),hl
        call md_rows
        jp md_loop

; ---- links: TAB / SHIFT+TAB choose the next / previous one (a bar; the screen moves to it), CR opens it ----

; md_bar: the bar of the chosen link inverted (on or off), when it is on the screen
md_bar:
        ld hl,(sel_line)
        ld de,(top)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,l
        cp ROWS_V
        ret nc
        inc a
        ld (bar_row),a
        ld hl,(sel_line)
        ld (r_line),hl
        call md_render
        ld a,(sel_k)
        ld e,a
        ld d,0
        ld hl,lk_len
        add hl,de
        ld b,(hl)
        ld hl,lk_col
        add hl,de
        ld e,(hl)
        ld a,(bar_row)
        ld d,a
        jp API_INVERT

md_next:                        ; TAB: the next link: on the chosen line after it, then on the lines below (the whole
        ld hl,(sel_line)        ; page: the screen moves to it)
        ld a,(sel_k)
        inc a
        ld c,a
        inc hl
        ld a,h
        or l
        dec hl
        jr nz,mn_line
        ld hl,(top)             ; none chosen: from the top of the screen
        ld c,0
mn_line:                        ; HL = the line, C = from which link
        push hl
        ld de,(nlines)
        or a
        sbc hl,de
        pop hl
        jp nc,md_loop           ; past the last line: none
        call md_haslink
        jr nz,mn_down
        push hl
        push bc
        ld (r_line),hl
        call md_render
        pop bc
        pop hl
        ld a,(lk_n)
        cp c
        jr z,mn_down
        jr c,mn_down
        jr md_choose
mn_down:
        inc hl
        ld c,0
        jr mn_line
md_choose:                      ; the link C on the line HL: the bar there (the screen moved when it is off it)
        call md_onscr
        jr c,mc_move
        push hl
        push bc
        call md_bar             ; (the old one off)
        pop bc
        pop hl
        ld (sel_line),hl
        ld a,c
        ld (sel_k),a
        call md_bar
        jp md_loop
mc_move:                        ; off the screen: below it on the last row, above it on the first one
        ld (sel_line),hl
        ld a,c
        ld (sel_k),a
        ld de,(top)
        or a
        sbc hl,de
        add hl,de
        jr c,mc_top
        ld de,ROWS_V-1
        or a
        sbc hl,de
mc_top:
        call top_clamp
        ld (top),hl
        call md_rows
        jp md_loop
md_prev:                        ; SHIFT+TAB: the previous link: on the chosen line before it, then on the lines above
        ld hl,(sel_line)
        ld a,(sel_k)
        ld c,a
        inc hl
        ld a,h
        or l
        dec hl
        jr nz,mp_line
        ld hl,(top)             ; none chosen: from the bottom of the screen
        ld de,ROWS_V-1
        add hl,de
        ld c,0FFh
        push hl                 ; (not past the last line)
        ld de,(nlines)
        or a
        sbc hl,de
        pop hl
        jr c,mp_line
        ld hl,(nlines)
        ld a,h
        or l
        jp z,md_loop
        dec hl
mp_line:                        ; HL = the line, C = before which link (0FFh: after the last)
        call md_haslink
        jr nz,mp_up
        push hl
        push bc
        ld (r_line),hl
        call md_render
        pop bc
        pop hl
        ld a,(lk_n)
        or a
        jr z,mp_up
        ld b,a                  ; min(C, the links) - 1
        ld a,c
        cp b
        jr c,mp_take
        ld a,b
mp_take:
        or a
        jr z,mp_up
        dec a
        ld c,a
        jp md_choose
mp_up:
        ld a,h
        or l
        jp z,md_loop
        dec hl
        ld c,0FFh
        jr mp_line

; md_haslink: Z when the display line HL may hold a link: it starts inside one, or a '[' is in its text (up to the
; next line's start or 200 bytes). Keeps BC, HL
md_haslink:
        push bc
        push hl
        call ent_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)               ; its text
        inc hl
        inc hl
        inc hl
        ld a,(hl)               ; the inline state
        and IS_LINK
        jr nz,mhl_yes
        inc hl                  ; the next entry's text: the end (if it is after)
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld h,b
        ld l,c
        or a
        sbc hl,de
        jr z,mhl_200
        jr c,mhl_200
        ld a,h
        or a
        jr nz,mhl_200
        ld b,l
        jr mhl_scan
mhl_200:
        ld b,200
mhl_scan:
        ld a,(de)
        or a
        jr z,mhl_no
        cp '['
        jr z,mhl_yes
        inc de
        djnz mhl_scan
mhl_no:
        pop hl
        pop bc
        or 1
        ret
mhl_yes:
        pop hl
        pop bc
        xor a
        ret

; md_onscr: CF = 1 when the line HL is not on the screen. Keeps BC, HL
md_onscr:
        push hl
        ld de,(top)
        or a
        sbc hl,de
        jr c,mos_no
        ld a,h
        or a
        jr nz,mos_no
        ld a,l
        cp ROWS_V
        ccf
        pop hl
        ret
mos_no:
        pop hl
        scf
        ret

; md_follow: CR: the chosen link's target: #anchor here, a .md file here (back by ESC), another file to view
md_follow:
        ld hl,(sel_line)
        inc hl
        ld a,h
        or l
        jp z,md_loop
        dec hl
        ld (r_line),hl
        call md_render
        ld a,(sel_k)
        ld e,a
        ld d,0
        ld hl,lk_tgt
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or h
        jp z,md_loop
        ld de,tbuf              ; the target to tbuf (up to ')', a space, the line's end)
        ld b,120
mfo_copy:
        ld a,(hl)
        or a
        jr z,mfo_end
        cp ')'
        jr z,mfo_end
        cp ' '
        jr z,mfo_end
        cp 0Ah
        jr z,mfo_end
        ld (de),a
        inc hl
        inc de
        djnz mfo_copy
mfo_end:
        xor a
        ld (de),a
        ld hl,tbuf              ; outside the card ("http://")?
mfo_colon:
        ld a,(hl)
        inc hl
        or a
        jr z,mfo_local
        cp ':'
        jr nz,mfo_colon
        ld de,qbuf
        ld hl,s_extern
        call API_STRCPY
        ld hl,tbuf
        call API_STRCPY
        ld hl,qbuf
        call API_MSG
        jp md_loop
mfo_local:
        ld hl,tbuf              ; the anchor: after '#' (anchor = 0: none)
        ld de,0
        ld (anchor),de
mfo_hash:
        ld a,(hl)
        or a
        jr z,mfo_path
        inc hl
        cp '#'
        jr nz,mfo_hash
        ld (anchor),hl
        dec hl
        ld (hl),0
mfo_path:
        ld a,(tbuf)
        or a
        jp z,md_anchor          ; only #anchor: here
        call md_resolve         ; npath = the target from the current page's directory
        ld hl,npath
        ld a,FA_READ
        call API_FOPEN
        jr nc,mfo_exists
        ld a,UC_STORNO
        out (UC_CMD),a
        ld de,qbuf
        ld hl,s_cannot
        call API_STRCPY
        ld hl,npath
        call API_STRCPY
        ld hl,qbuf
        call API_MSG
        jp md_loop
mfo_exists:
        call API_FCLOSE
        ld hl,npath             ; not Markdown: the module view (its best viewer)
        call vw_ext
        jr c,mfo_other
        ld a,(vw_extb)
        cp 'M'
        jr nz,mfo_other
        ld a,(vw_extb+1)
        cp 'D'
        jr nz,mfo_other
        ld a,(vw_extb+2)
        or a
        jr nz,mfo_other
        call hist_push
        ld hl,npath
        ld de,cpath
        call API_STRCPY
        call md_load
        jr nc,mfo_shown
        ld a,(handed)           ; (too big: handed to view, out)
        or a
        ret nz
        jp md_back              ; (not read: the previous page)
mfo_shown:
        ld hl,(anchor)
        ld a,h
        or l
        jp nz,md_anchor
        call md_screen
        jp md_loop
mfo_other:
        ld hl,npath
        ld de,cpath
        call API_STRCPY
        call md_topath
        ld c,'V'
        call vw_find_key
        ret c
        ld c,VA_BEST
        jp vw_hand

; md_resolve: npath = tbuf from the directory of cpath ("/x" as it is, "../" one up, "./" here)
md_resolve:
        ld hl,tbuf
        ld a,(hl)
        cp '/'
        jr nz,mrs_rel
        ld de,npath
        jp API_STRCPY
mrs_rel:
        ld hl,cpath             ; npath = cpath up to its last '/' (with it)
        ld de,npath
        call API_STRCPY
        ld hl,npath
        call mrs_cut
        ld hl,tbuf
mrs_part:
        ld a,(hl)
        cp '.'
        jr nz,mrs_add
        inc hl
        ld a,(hl)
        cp '/'
        jr nz,mrs_dots
        inc hl                  ; "./"
        jr mrs_part
mrs_dots:
        cp '.'
        jr nz,mrs_back1
        inc hl
        ld a,(hl)
        cp '/'
        jr nz,mrs_back2
        inc hl                  ; "../": one directory up
        push hl
        ld hl,npath
        call API_STRLEN
        ld a,b
        cp 2
        jr c,mrs_up_end
        ld e,b
        ld d,0
        add hl,de
        dec hl
        ld (hl),0               ; the '/' at its end off
        ld hl,npath
        call mrs_cut
mrs_up_end:
        pop hl
        jr mrs_part
mrs_back2:
        dec hl
mrs_back1:
        dec hl
mrs_add:
        push hl
        ld hl,npath
        call API_STRLEN
        ld e,b
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        jp API_STRCPY

; mrs_cut: the path HL up to its last '/' (with it)
mrs_cut:
        ld d,h
        ld e,l
mrc_scan:
        ld a,(hl)
        or a
        jr z,mrc_cutit
        inc hl
        cp '/'
        jr nz,mrc_scan
        ld d,h
        ld e,l
        jr mrc_scan
mrc_cutit:
        xor a
        ld (de),a
        ret

; md_anchor: the heading of the anchor (as GitHub: the letters, digits, '-'; spaces '-'; without case and diacritics,
; the core's fold_tab): the top on it, the whole screen
md_anchor:
        ld hl,(anchor)
        ld de,slug_a
        call slug
        ld hl,0
mda_line:
        push hl
        ld de,(nlines)
        or a
        sbc hl,de
        pop hl
        jr nc,mda_none
        push hl
        call ent_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ex de,hl                ; HL = its text, DE = its kind
        and 7Fh
        cp DK_H1
        jr c,mda_next
        cp DK_HUL1
        jr nc,mda_next
        ld a,(de)               ; the heading's first line only
        and DKF_FIRST
        jr z,mda_next
        ld de,slug_h
        call slug
        ld hl,slug_a
        ld de,slug_h
mda_cmp:
        ld a,(de)
        cp (hl)
        jr nz,mda_next
        inc hl
        inc de
        or a
        jr nz,mda_cmp
        pop hl
        call top_clamp
        ld (top),hl
        ld hl,0FFFFh
        ld (sel_line),hl
        call md_screen
        jp md_loop
mda_next:
        pop hl
        inc hl
        jr mda_line
mda_none:
        call md_screen
        ld hl,s_noanchor
        call API_MSG
        jp md_loop

; top_clamp: HL = HL, at most the last top line
top_clamp:
        push hl
        call md_maxtop
        pop de
        or a
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; slug: the slug of the text HL (up to its line's end, a ')' or 00h) to DE, 00h-ended
slug:
        push hl
        push de
        call API_INFO
        ld de,CI_FOLD
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (foldt),hl
        pop de
        pop hl
sl_loop:
        ld a,(hl)
        inc hl
        or a
        jr z,sl_end
        cp 0Ah
        jr z,sl_end
        cp ')'
        jr z,sl_end
        cp ' '
        jr z,sl_dash
        cp '-'
        jr z,sl_put
        push hl
        ld hl,(foldt)
        add a,l
        ld l,a
        jr nc,sl_f
        inc h
sl_f:
        ld a,(hl)
        pop hl
        cp '0'
        jr c,sl_loop
        cp '9'+1
        jr c,sl_put
        cp 'A'
        jr c,sl_loop
        cp 'Z'+1
        jr c,sl_put
        cp 'a'
        jr c,sl_loop
        cp 'z'+1
        jr nc,sl_loop
        jr sl_put
sl_dash:
        ld a,'-'
sl_put:
        ld (de),a
        inc de
        jr sl_loop
sl_end:
        xor a
        ld (de),a
        ret

; ---- ESC: the previous page, else out ----
md_esc:
        ld a,(hdepth)
        or a
        ret z
md_back:
        ld a,(hdepth)
        or a
        ret z
        dec a
        ld (hdepth),a
        call hist_entry
        push hl
        ld de,cpath
        call API_STRCPY
        pop hl
        ld de,HPATH
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (htop),de
        call md_load
        ret c
        ld hl,(htop)
        call top_clamp
        ld (top),hl
        call md_screen
        jp md_loop

; hist_push: cpath and top onto the pages to go back to (the oldest one dropped when they are full)
hist_push:
        ld a,(hdepth)
        cp HMAX
        jr c,hp_put
        ld hl,HIST+HENT
        ld de,HIST
        ld bc,HENT*(HMAX-1)
        ldir
        ld a,HMAX-1
hp_put:
        ld b,a
        inc a
        ld (hdepth),a
        ld a,b
        call hist_entry
        push hl
        ex de,hl
        ld hl,cpath
        ld b,HPATH-1
hp_copy:
        ld a,(hl)
        ld (de),a
        or a
        jr z,hp_top
        inc hl
        inc de
        djnz hp_copy
        xor a
        ld (de),a
hp_top:
        pop hl
        ld de,HPATH
        add hl,de
        ld de,(top)
        ld (hl),e
        inc hl
        ld (hl),d
        ret

; hist_entry: HL = the entry A of HIST (HENT = 128 bytes)
hist_entry:
        ld h,a
        ld l,0
        srl h
        rr l
        ld de,HIST
        add hl,de
        ret

; ---- L: the manual in the other language (EN, CS), kept in help.cfg ----
md_lang:
        ld hl,cpath
        ld de,s_helpdir
mla_pre:
        ld a,(de)
        or a
        jr z,mla_in
        cp (hl)
        jp nz,md_loop           ; not a page of the manual
        inc hl
        inc de
        jr mla_pre
mla_in:
        push hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        cp '/'
        jp nz,md_loop
        ld de,cpath             ; npath = cpath with the other language
        or a
        ex de,hl
        sbc hl,de               ; (HL = -offset)
        ex de,hl
        push hl
        ld hl,cpath
        ld de,npath
        call API_STRCPY
        pop hl                  ; HL = the language in cpath
        ld de,cpath
        or a
        sbc hl,de
        ld de,npath
        add hl,de               ; HL = the language in npath
        ld a,(hl)
        cp 'E'
        ld de,4353h                  ; "CS"
        jr z,mla_set
        ld de,454Eh                  ; "EN"
mla_set:
        ld (hl),d
        inc hl
        ld (hl),e
        ld (newlang),de
        ld hl,npath
        ld a,FA_READ
        call API_FOPEN
        jr nc,mla_ok
        ld a,UC_STORNO
        out (UC_CMD),a
        ld hl,s_nolang
        call API_MSG
        jp md_loop
mla_ok:
        call API_FCLOSE
        ld hl,(newlang)
        ld a,h
        ld (lang),a
        ld a,l
        ld (lang+1),a
        call lang_save
        ld hl,npath
        ld de,cpath
        call API_STRCPY
        call md_load
        ret c
        call md_screen
        jp md_loop

; lang_load: lang = the language of the manual from help.cfg (EN, CS; else EN)
lang_load:
        ld hl,454Eh                  ; "EN"
        ld (langrd),hl
        ld hl,s_helpcfg
        ld a,FA_READ
        call API_FOPEN
        jr c,lal_none
        ld hl,langrd
        ld bc,2
        call API_FREAD
        call API_FCLOSE
        jr lal_check
lal_none:
        ld a,UC_STORNO
        out (UC_CMD),a
lal_check:
        ld a,(langrd)           ; "CS" or "EN" (upper case)
        and 0DFh
        ld h,a
        ld a,(langrd+1)
        and 0DFh
        ld l,a
        ld de,4353h                  ; "CS"
        or a
        sbc hl,de
        add hl,de
        jr z,lal_set
        ld hl,454Eh                  ; "EN"
lal_set:
        ld a,h
        ld (lang),a
        ld a,l
        ld (lang+1),a
        ret

; lang_save: lang into help.cfg
lang_save:
        ld hl,s_helpcfg
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        jr c,las_err
        ld hl,lang
        ld bc,2
        call API_FWRITE
        jp API_FCLOSE
las_err:
        ld a,UC_STORNO
        out (UC_CMD),a
        ret

        include "viewer.inc"
        include "termtab.inc"
        include "fontvar.inc"

s_helpdir:
        defb '/unicard/umgr/help/', 0
s_index:
        defb '/INDEX.MD', 0
s_helpcfg:
        defb '/unicard/umgr/help.cfg', 0
s_nofile:
        defb 'Select a Markdown file.', 0
s_big:
        defb 'Over 18 KB: shown as text.', 0
s_cannot:
        defb 'Cannot open ', 0
s_extern:
        defb 'A link outside the card: ', 0
s_noanchor:
        defb 'No such heading on this page.', 0
s_nolang:
        defb 'This page is not in the other language.', 0
s_keys:
        defb ' ESC back  arrows, LEFT, RIGHT page  TAB, SHIFT+TAB link  CR open  L language', 0

cpath:      defs 128            ; the page shown
npath:      defs 128
tbuf:       defs 128
qbuf:       defs 160
fsize:      defs 4
utf:        defb 0
color:      defb 0
hattr:      defb 0
handed:     defb 0
lang:       defs 2
langrd:     defs 2
newlang:    defw 0
hdepth:     defb 0
htop:       defw 0
top:        defw 0
nlines:     defw 0
ent_wp:     defw 0
prevblank:  defb 0
e_ptr:      defw 0
e_kind:     defb 0
e_ind:      defb 0
e_st:       defb 0
lfirst:     defb 0
lstart:     defw 0
kfirst:     defb 0
hlen:       defb 0
hlvl:       defb 0
tbl_n:      defb 0
ts_gl:      defs 3
tstart:     defw 0
tcol:       defb 0
tx:         defb 0
tw:         defb 0
tblw:       defs TBL_MAX*TBL_COLS
wk_p:       defw 0
wk_st:      defb 0
wk_w:       defb 0
wk_kind:    defb 0
wk_pipe:    defb 0
wk_emit:    defb 0
wk_col:     defb 0
wk_attr:    defb 0
wk_n:       defb 0
wk_nt:      defb 0
wk_end:     defb 0
bp_p:       defw 0
bp_st:      defb 0
bp_n:       defb 0
bp_lk:      defb 0
bp_lks:     defb 0
lk_start:   defb 0
lk_tgt_cur: defw 0
lk_n:       defb 0
lk_col:     defs LK_MAX
lk_len:     defs LK_MAX
lk_tgt:     defs LK_MAX*2
lbuf:       defs COLS_V
abuf:       defs COLS_V
r_row:      defb 0
r_line:     defw 0
r_kind:     defb 0
r_ind:      defb 0
fa:         defb 0
sel_line:   defw 0
sel_k:      defb 0
bar_row:    defb 0
anchor:     defw 0
foldt:      defw 0
slug_a:     defs 64
slug_h:     defs 64

mod_end:                        ; the display lines from here up to HIST
