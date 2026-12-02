; Font: 256 glyphs of 8x8 in code page CP852 at FONT (0800h, line-major), built at start from the machine's CG-ROM
; (docs/font.md). ASCII 20h-7Eh are copied through the ASCII -> display code table (the same as in Lamac's
; CP/M and in Unicard Manager V2.11b); the rest is added by font_compose (Czech letters, box drawing).
;
; Glyph byte = one pixel line, bit 0 = leftmost pixel (as the CG-ROM and the 640 mode VRAM).
; The glyphs are built at FONT_G (8 bytes each), then stored line-major for scr_draw: FONT + line * 256 + code.

FONT_G      equ WORK_AREA+1000h ; 2 KB at 7000h, free at start (init.asm, this code, lies below 7000h)

; ---- font_build: called once at start, with the VRAM unmapped ----
font_build:
        ld hl,FONT_G            ; all glyphs empty
        ld de,FONT_G+1
        ld bc,0800h-1
        ld (hl),0
        ldir
        in a,(P_BANK0)          ; CG-ROM at 1000h (and VRAM at 8000h)
        ld hl,asc2dc
        ld de,FONT_G+20h*8
        ld b,7Fh-20h
fb_ascii:
        push bc
        push hl
        ld l,(hl)               ; display code -> CG-ROM address 1000h + code * 8
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,high CGROM
        ld h,a
        ld bc,8
        ldir
        pop hl
        inc hl
        pop bc
        djnz fb_ascii
        ld hl,font_dc           ; CP852 codes with a CG-ROM glyph (box pieces, umlauts)
        ld b,font_dc_n
fb_dc:
        push bc
        ld e,(hl)               ; DE = FONT_G + code * 8
        inc hl
        ld a,(hl)               ; display code
        inc hl
        push hl
        call fb_glyph_de
        ld l,a                  ; HL = CGROM + display code * 8
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,high CGROM
        ld h,a
        ld bc,8
        ldir
        pop hl
        pop bc
        djnz fb_dc
        out (P_BANK0),a         ; CG-ROM off (RAM at 1000h), then the VRAM off
        call vram_off
        ld hl,font_own          ; own glyphs (data/glyphs.txt)
        ld b,font_own_n
fb_own:
        push bc
        ld e,(hl)
        inc hl
        call fb_glyph_de
        ld bc,8
        ldir
        pop bc
        djnz fb_own
        ld hl,font_acc          ; accented letters: base glyph + two rows (data/accents.txt)
        ld b,font_acc_n
fb_acc:
        push bc
        ld e,(hl)               ; DE = glyph of the code
        inc hl
        call fb_glyph_de
        push de
        ld e,(hl)               ; base letter -> its glyph (ASCII, already built)
        inc hl
        call fb_glyph_de
        ex de,hl                ; HL = base glyph, DE = table
        ex (sp),hl              ; HL = target, (SP) = base glyph
        ex de,hl                ; DE = target, HL = table
        ex (sp),hl              ; HL = base glyph, (SP) = table
        push de
        ld bc,8
        ldir                    ; target = base glyph
        pop de                  ; DE = target
        pop hl                  ; HL = table: mode, row 0, row 1
        ld a,(hl)
        inc hl
        ld c,(hl)               ; C = row 0
        inc hl
        ld b,(hl)               ; B = row 1
        inc hl
        push hl
        ex de,hl                ; HL = target
        or a
        jr z,fa_replace
        dec a
        jr z,fa_upper
        dec a
        jr z,fa_below
        jr fa_next              ; P: plain letter
fa_replace:                     ; R: rows 0 and 1 replaced
        ld (hl),c
        inc hl
        ld (hl),b
        jr fa_next
fa_upper:                       ; U: row 1 = given OR the letter's row 0, row 0 = given
        ld a,(hl)
        or b
        ld (hl),c
        inc hl
        ld (hl),a
        jr fa_next
fa_below:                       ; B: row 0 given ORed into row 7
        ld de,7
        add hl,de
        ld a,(hl)
        or c
        ld (hl),a
fa_next:
        pop hl
        pop bc
        djnz fb_acc
        ld hl,FONT_G            ; line-major: glyph line k of the code c to FONT + k * 256 + c
        ld de,FONT
fb_lines:
        push de
        ld b,8
fb_line:
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz fb_line
        pop de
        inc e
        jr nz,fb_lines
        ret

; fb_glyph_de: DE = FONT_G + E * 8. Keeps AF, BC, HL
fb_glyph_de:
        push hl
        ld l,e
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FONT_G
        add hl,de
        ex de,hl
        pop hl
        ret

        include "fonttab.inc"
