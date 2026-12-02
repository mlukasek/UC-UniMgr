; Styles of the core's font for API_FONT: bold, italic, underlined and their combinations (the author 2026-11-25:
; "kurzívu 2px a udělej i podtržené odkazy"; the modules mdview and term).
;
; fv_build makes 21 pages (5.25 KB) from the core's font (UMX_FONT) at FV_HI * 256. The module sets FV_HI before
; this include; the pages must lie where the core draws from (2000h-7FFFh or C000h-FFFFh, CLAUDE.md):
;   0-7    bold: each pixel line ORed with itself a pixel left (the letters of the MZ font keep the left column free)
;   8-13   italic, the lines 0-2 and 5-7: 0-2 a pixel right (their right column lost), 5-7 a pixel left (3-4 as
;          they are: the core's pages)
;   14-19  bold italic, the same lines
;   20     the underline: a full pixel line (the line 7 of every underlined style)
; The box drawing, the blocks and the shades (tt_graph, termtab.inc) stay as they are in every style: ANSI art draws
; them bold, a bold shade would be a full block.
; A style is 3 bits of an attribute byte (ST_*, bits 4-6; the colour A_* in bits 0-3); fv_font sets the font of the
; style for the next texts, the core's font again with HL = 0 (call API_FONT), and after the module returns.

ST_BOLD     equ 10h
ST_ITAL     equ 20h
ST_UL       equ 40h
ST_MASK     equ 70h
FV_FH       equ high UMX_FONT   ; the core's pages
FV_PAGES    equ 21

; fv_build: the pages of the styles (about 60 ms). Uses AF, BC, DE, HL
fv_build:
        ld h,FV_FH              ; bold
        ld d,FV_HI
        ld b,8
fvb_bold:
        call fv_bold
        djnz fvb_bold
        ld h,FV_FH              ; italic: the lines 0-2 a pixel right
        ld b,3
fvb_right:
        ld l,0
        ld e,l
fvr_loop:
        ld a,(hl)
        add a,a
        ld (de),a
        inc l
        inc e
        jr nz,fvr_loop
        inc h
        inc d
        djnz fvb_right
        ld h,FV_FH+5            ; the lines 5-7 a pixel left
        ld b,3
fvb_left:
        ld l,0
        ld e,l
fvl_loop:
        ld a,(hl)
        srl a
        ld (de),a
        inc l
        inc e
        jr nz,fvl_loop
        inc h
        inc d
        djnz fvb_left
        ld h,FV_HI+8            ; bold italic: the italic pages bold
        ld b,6
fvb_bi:
        call fv_bold
        djnz fvb_bi
        ld h,d                  ; the underline (D = FV_HI+20)
        ld l,0
fvb_ul:
        ld (hl),0FFh
        inc l
        jr nz,fvb_ul
        ld de,fv_src            ; the graphic characters as they are: the pages 0-19 from the core's lines
        ld b,FV_HI
fvb_keep:
        ld a,(de)
        add a,FV_FH
        ld c,a                  ; C = the core's page of this line
        ld hl,tt_graph
fvk_code:
        ld a,(hl)
        or a
        jr z,fvk_next
        push hl
        ld l,a
        ld h,c
        ld a,(hl)
        ld h,b
        ld (hl),a
        pop hl
        inc hl
        jr fvk_code
fvk_next:
        inc de
        inc b
        ld a,b
        cp FV_HI+20
        jr nz,fvb_keep
        ret

; fv_bold: the page H bold into the page D, both then the next ones. Keeps B
fv_bold:
        ld l,0
        ld e,l
fvbo_loop:
        ld a,(hl)
        ld c,a
        srl a
        or c
        ld (de),a
        inc l
        inc e
        jr nz,fvbo_loop
        inc h
        inc d
        ret

; fv_font: the font of the style in A (ST_* bits; the other bits ignored) for the next texts. Uses AF, DE, HL
fv_font:
        and ST_MASK
        rrca                    ; the style * 8
        ld e,a
        ld d,0
        ld hl,fv_tabs
        add hl,de
        jp API_FONT

fv_src:                         ; the line of the core's font of the pages 0-19
        defb 0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 5, 6, 7, 0, 1, 2, 5, 6, 7
fv_tabs:                        ; the 8 pages of each style (bit 0 bold, 1 italic, 2 underlined; the layout above)
        defb FV_FH+0, FV_FH+1, FV_FH+2, FV_FH+3, FV_FH+4, FV_FH+5, FV_FH+6, FV_FH+7          ; normal
        defb FV_HI+0, FV_HI+1, FV_HI+2, FV_HI+3, FV_HI+4, FV_HI+5, FV_HI+6, FV_HI+7          ; bold
        defb FV_HI+8, FV_HI+9, FV_HI+10, FV_FH+3, FV_FH+4, FV_HI+11, FV_HI+12, FV_HI+13      ; italic
        defb FV_HI+14, FV_HI+15, FV_HI+16, FV_HI+3, FV_HI+4, FV_HI+17, FV_HI+18, FV_HI+19    ; bold italic
        defb FV_FH+0, FV_FH+1, FV_FH+2, FV_FH+3, FV_FH+4, FV_FH+5, FV_FH+6, FV_HI+20         ; underlined
        defb FV_HI+0, FV_HI+1, FV_HI+2, FV_HI+3, FV_HI+4, FV_HI+5, FV_HI+6, FV_HI+20         ; bold underlined
        defb FV_HI+8, FV_HI+9, FV_HI+10, FV_FH+3, FV_FH+4, FV_HI+11, FV_HI+12, FV_HI+20      ; italic underlined
        defb FV_HI+14, FV_HI+15, FV_HI+16, FV_HI+3, FV_HI+4, FV_HI+17, FV_HI+18, FV_HI+20    ; all three
