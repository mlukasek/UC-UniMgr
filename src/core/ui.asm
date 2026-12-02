; Screen layout (as Unicard Manager V2.11b, docs/vyvoj.md):
;   rows 0-2   MZ-800 logo (columns 0-15, plane III), "> Unicard Manager 3.0 (fw 0.33)" (row 0: the card and its
;              firmware, ui_make_title), row 1 the mounted images (mnt_draw), menu (row 2): the texts from
;              column 19, the '>' before them;
;              the cloud and the network (row 0, columns 66-70), the clock (columns 72-79, ends as "Reboot")
;   row 3      thick line
;   rows 4-21  file list, two columns of 40 characters
;   row 22     thick line with the counts and the page
;   row 23     the selected entry: name, date, attributes
;   row 24     path; the Sharp logo in the right bottom corner (columns 70-79, lines 172-199, plane III)

TITLE_ROW   equ 0
TITLE_COL   equ 17              ; '>' here, the name from TITLE_COL + 2
TITLE_W     equ 43              ; columns of the name (19-61: MemExt is at 63)
CARD_ROW    equ 1
MENU_ROW    equ 2
MENU_COL    equ 19              ; as the title and the card
LINE1_ROW   equ 3
LIST_ROW    equ 4
LIST_ROWS   equ 18
LINE2_ROW   equ 22
DETAIL_ROW  equ 23
PATH_ROW    equ 24
TEXT_W      equ 70              ; rows 22-24 keep columns 70-79 free for the Sharp logo
GL_LINE     equ 01h             ; thick line glyph (data/glyphs.txt)
GL_CURSOR   equ 0DBh            ; full block (title cursor)

; ---- ui_header: rows 0-3 (title, card, menu, line) ----
ui_header:
        call ui_title
        call mnt_draw
        call ui_menu
        ld d,LINE1_ROW
        ; fall through

; ---- ui_line: thick line over the whole row D ----
ui_line:
        ld e,0
        call scr_goto
        ld b,COLS
        ld a,GL_LINE
        jp put_rep

; ---- ui_title: "> Unicard Manager 3.0 (fw 0.33)" and the clock (the title effect types the name itself, fx.asm) ----
ui_title:
        ld de,TITLE_ROW*256+TITLE_COL
        call scr_goto
        ld a,'>'
        call scr_putc
        ld de,TITLE_ROW*256+TITLE_COL+2
        call scr_goto
        ld b,TITLE_W
        ld hl,title_buf
        ld a,(fx_state)
        or a
        jr z,ut_draw
        ld hl,spc_empty         ; the effect still runs: empty, it types the name
ut_draw:
        call scr_putsn
        call clock_draw
        jp net_draw

; ---- ui_menu: the menu line "F1Help F2Apps F3View F4Edit F5Tools" (menu.asm), with SHIFT held alone (bar_shift)
;      F6-F10; the keys reversed (the author 2026-11-13), an F-key without a module left out ----
ui_menu:
        ld de,MENU_ROW*256+MENU_COL
        call scr_goto
        ld c,0
        ld a,(bar_shift)
        or a
        jr z,um_slot
        ld c,5
um_slot:                        ; C = the F-key (0 = F1 .. 9 = F10)
        ld a,c
        call bar_label
        jr c,um_next
        ld a,c
        cp 5
        jr nc,um_key
        push hl                 ; F1-F5: where a menu opens
        ld e,c
        ld d,0
        ld hl,bar_col
        add hl,de
        ld a,(scr_col)
        ld (hl),a
        pop hl
um_key:
        ld a,A_REV
        ld (scr_attr),a
        ld a,'F'
        call scr_putc
        ld a,c
        inc a
        cp 10
        jr c,um_digit
        ld a,'1'
        call scr_putc
        xor a
um_digit:
        add a,'0'
        call scr_putc
        ld a,A_NORM
        ld (scr_attr),a
um_rest:
        ld a,(hl)
        inc hl
        or a
        jr z,um_gap
        call scr_putc
        jr um_rest
um_gap:
        ld a,' '
        call scr_putc
um_next:
        inc c
        ld a,c
        cp 5
        jr z,um_end
        cp 10
        jr nz,um_slot
um_end:
        ld a,(scr_col)          ; spaces up to "Reboot" (the other line was longer)
        ld b,a
        ld a,COLS-7
        sub b
        jr c,um_right
        jr z,um_right
        ld b,a
        call scr_spaces
um_right:
        ld de,MENU_ROW*256+COLS-6
        call scr_goto
        ld a,A_REV
        ld (scr_attr),a
        ld a,'R'
        call scr_putc
        ld a,A_NORM
        ld (scr_attr),a
        ld hl,s_eboot
        jp scr_puts

; uct_version: the firmware "0.33" to (DE), DE after it; a test build of the firmware adds its suffix, "0.38b1"
; (INFO rev 2 bytes 10-11: the letter and the number; 0 on a release, older firmware and MZPico)
uct_version:
        ld a,(uc_revd)
        ld l,a
        ld h,0
        call fmt_dec16
        ld a,'.'
        ld (de),a
        inc de
        ld a,(uc_revd+1)
        call fmt_dec2
        ld a,(uc_info)
        cp 2
        ret c
        ld a,(uc_info+10)
        or a
        ret z
        ld (de),a
        inc de
        ld a,(uc_info+11)
        or a
        ret z
        ld l,a
        ld h,0
        jp fmt_dec16

; ---- ui_card_text: description of the card into (DE), ends with 00h, e.g. "Unicard fw 0.26 (legacy API)" (Info) ----
ui_card_text:
        ld a,(uc_present)
        or a
        ld hl,s_nocard
        jr z,uct_copy
        ld hl,s_unicard
        ld a,(uc_revd+2)
        cp REVD_MZPICO
        jr nz,uct_name
        ld hl,s_mzpico
uct_name:
        call str_copy
        ld hl,s_fw
        call str_copy
        call uct_version
        ld hl,s_legacy
        ld a,(uc_caps)
        and CAP_INFO
        jr z,uct_copy
        ld hl,s_rev2
        ld a,(uc_caps)
        and CAP_REV2
        jr nz,uct_copy
        ld hl,s_ext
uct_copy:
        jp str_copy

; ---- str_copy: copy the string at HL (with its 00h) to DE; DE stays on the 00h. Keeps BC ----
str_copy:
        ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        jr str_copy

s_eboot:
        defb 'eboot', 0
s_nocard:
        defb 'No Unicard found', 0
s_unicard:
        defb 'Unicard', 0
s_mzpico:
        defb 'MZPico', 0
s_fw:
        defb ' fw ', 0
s_legacy:
        defb ' (legacy API)', 0
s_ext:
        defb ' (API extensions)', 0
s_rev2:
        defb ' (UC API rev 2)', 0
