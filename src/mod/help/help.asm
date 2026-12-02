; Module HELP: the keys of the browser ('?' and ALPHA+H, Help menu): the keys, then in three columns the commands
; (ALPHA+letter) of the core and of the modules found (their table: CI_MODCNT, CI_MODTAB). Out of the core since
; 2026-11-13.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

TEXT        equ 6000h           ; the text of the dialog (work area)
COLW        equ 24              ; a column of the key list (key, 2 spaces, title)

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_HELP, 'H', 0
        defw mod_end-MOD_BASE
        defw hp_run, 0
        defw 0
        defb 'Keys'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

; ---- hp_run ----
hp_run:
        ld de,TEXT
        ld hl,s_help
        call API_STRCPY
        ld a,3                  ; three columns: the core's keys, then the modules' (with a letter)
        ld (col),a
        ld hl,s_core_keys
hp_core:
        ld a,(hl)
        or a
        jr z,hp_mods
        inc hl
        call entry
        jr hp_core
hp_mods:
        push de
        call API_INFO
        push hl
        ld bc,CI_MODCNT
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        ld (nmod),a
        pop hl
        ld bc,CI_MODTAB
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (rec),hl
        pop de
hp_mod:
        ld a,(nmod)
        or a
        jr z,hp_end
        dec a
        ld (nmod),a
        ld hl,(rec)
        push hl
        ld bc,MR_SIZE
        add hl,bc
        ld (rec),hl
        pop hl
        ld bc,MR_KEY
        add hl,bc
        ld a,(hl)
        inc hl                  ; MR_TITLE
        cp 'A'                  ; a letter only (not 0, not 04h CTRL+D: in the lines above)
        call nc,entry
        jr hp_mod
hp_end:
        xor a
        ld (de),a
        ld hl,TEXT
        jp API_MSG

; entry: "K  title" padded to COLW at DE (a new line after three). A = key, HL = title (00h-ended).
; Out: DE past it, HL past the 00h
entry:
        push hl
        ld hl,col
        ld b,a
        ld a,(hl)
        cp 3
        jr c,en_col
        ld a,0Dh
        ld (de),a
        inc de
        xor a
en_col:
        inc a
        ld (hl),a
        ld a,b
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        pop hl
        ld b,COLW-3
en_title:
        ld a,(hl)
        inc hl
        or a
        jr z,en_pad
        ld (de),a
        inc de
        djnz en_title
en_skip:                        ; (a title longer than the column: the rest skipped)
        ld a,(hl)
        inc hl
        or a
        jr nz,en_skip
        ret
en_pad:
        ld a,' '
en_pad1:
        ld (de),a
        inc de
        djnz en_pad1
        ret

s_help:
        defb 'Cursor keys        move (LEFT, RIGHT: the other column)', 0Dh
        defb 'SHIFT+UP, DOWN     page up, page down', 0Dh
        defb 'SHIFT+LEFT, RIGHT  first, last', 0Dh
        defb 'CR                 enter a directory, run a program, mount an image,', 0Dh
        defb '                   open a file in its module (a text in the viewer)', 0Dh
        defb 'SHIFT+CR, INST     what to do with the entry: Open, View, Edit, more', 0Dh
        defb 'BREAK, ESC         parent directory (a find typed: its end)', 0Dh
        defb 'Letters, digits    the next name starting so (typed fast: its start)', 0Dh
        defb 'F1, F2, F5         menus Help, Apps, Tools (ESC closes a menu, a window)', 0Dh
        defb 'F3, F4             view (TAB: text, hex), edit; SHIFT held: F6-F10', 0Dh
        defb '?                  this help', 0Dh
        defb 'SHIFT+letter       the commands below, also ALPHA+letter (in the menus)', 0Dh
        defb 0
s_core_keys:                    ; the core's commands (br_cmd in src/core/browser.asm); the modules' follow
        defb 'S', 'Sort A-Z, Z-A, AZaz, zaZA', 0
        defb 'R', 'Reboot', 0
        defb 0

col:        defb 0
nmod:       defb 0
rec:        defw 0

mod_end:
