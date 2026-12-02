; The menu line (the author 2026-11-25, as Norton Commander and M602): F1 Help, F2 Apps, F3 and F4 the direct actions
; of the modules (View, Edit), F5 Tools; with SHIFT held alone F6-F10, the actions of more modules
; (SHIFT+F1-F5). A module takes an F-key in its header (MH_FKEY, its label MH_FKLBL): without it the place stays empty.
; Pull-down menus: F1 Help (the modules of the menu Help), F2 Apps (the applications of /unicard/umgr/apps.cfg: their
; [titles]; the module mounts runs the chosen one's steps), F5 Tools (the sort and the modules of File, Disk and
; Setup, by these groups). Items with their accelerator at the right (ALPHA+K, CTRL+D). UP / DOWN choose, CR or the
; item's letter runs it, LEFT / RIGHT and F1, F2, F5 move to another menu, ESC closes. The menu MENUS is the context
; menu of the cursor's entry (SHIFT+CR, INST): Open, View, View as text, View as hex, Edit (the F3 and F4 modules),
; the other modules for its extension, the other modules of File; at the entry, LEFT / RIGHT do nothing there.

MENUS       equ 5
MENU_TOOLS  equ 0               ; the menus' numbers (the groups of the modules as in src/inc/umx.inc)
MENU_FILE   equ 0
MENU_APPS   equ 1
MENU_DISK   equ 2
MENU_SETUP  equ 3
MENU_HELP   equ 4
MENU_ITEMS  equ 16
MI_LEN      equ 3               ; item: kind (0 core key, 1 module, 2 application, 3 view as: the argument), its id,
                                ; hotkey
BAR_DELAY   equ 1               ; frames of SHIFT held alone before the menu line shows F6-F10 (at once, the author
                                ; 2026-11-25: "by se měly ty klávesy v menu změnit hned")
APP_BUF     equ WORK_AREA+1000h ; apps.cfg read here while the menu is open (the browser leaves 7000h-7FFFh free)
APP_MAX     equ 0F00h
APP_PTRS    equ APP_BUF+APP_MAX ; the titles of the applications (MENU_ITEMS words)

; ---- menu_open: menu A (0-4) ----
menu_open:
        ld (menu_cur),a
mo_build:
        call menu_build
        ld ix,menu_win
        ld a,(menu_n)
        or a
        jr nz,mo_h
        inc a                   ; empty menu: one line "(empty)"
mo_h:
        add a,2
        ld (ix+W_H),a
        ld c,a
        ld a,(menu_cur)
        cp MENUS
        jr z,mo_at_entry
        call menu_slot          ; the window under the menu's F-key (its column on the line: bar_col)
        ld e,a
        ld d,0
        ld hl,bar_col
        add hl,de
        ld a,(hl)
        dec a
        cp COLS-MOD_TITLEMAX-14+1 ; not past the right edge (Help)
        jr c,mo_col
        ld a,COLS-MOD_TITLEMAX-14
mo_col:
        ld (ix+W_COL),a
        ld a,MENU_ROW+1
        jr mo_row
mo_at_entry:                    ; the context menu: under the cursor's entry, above it when it does not fit
        ld a,(br_bar)
        ld e,4
        cp LIST_ROWS
        jr c,mae_col
        sub LIST_ROWS
        ld e,COL_W+4
mae_col:
        ld (ix+W_COL),e
        add a,LIST_ROW+1
        ld b,a
        add a,c
        cp ROWS+1
        ld a,b
        jr c,mo_row
        sub c
        dec a
mo_row:
        ld (ix+W_ROW),a
        ld a,MOD_TITLEMAX+14     ; frame, " K ", the title, the accelerator with spaces around (9)
        ld (ix+W_W),a
        xor a
        ld (ix+W_TITLE),a
        ld (ix+W_TITLE+1),a
        ld hl,menu_draw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        xor a
        ld (menu_sel),a
        call win_open
mo_key:
        call ui_getkey
        call ui_letter          ; (SHIFT+letter: the item's letter too)
        jr c,mo_special
        cp 1Bh
        jp z,win_close
        cp 0Dh
        jp z,mo_run_sel
        cp 'a'                  ; an item's key: a letter in upper case, a digit (the applications 1-9)
        jr c,mo_upper
        and 0DFh
mo_upper:
        ld c,a
        ld a,(menu_n)
        or a
        jr z,mo_key
        ld b,a
        ld hl,menu_list+2
        xor a
mo_letter:
        cp b
        jr z,mo_key
        push af
        ld a,(hl)
        cp c
        jr z,mo_letter_found
        pop af
        inc hl
        inc hl
        inc hl
        inc a
        jr mo_letter
mo_letter_found:
        pop af
        ld (menu_sel),a
        jr mo_run_sel
mo_special:
        cp K_UP
        jr z,mo_up
        cp K_DOWN
        jr z,mo_down
        cp K_LEFT
        jr z,mo_left
        cp K_RIGHT
        jr z,mo_right
        sub K_F1                ; F1, F2, F5: that menu
        cp 5
        jr nc,mo_key
        ld e,a
        ld d,0
        ld hl,slot_menu
        add hl,de
        ld a,(hl)
        inc a
        jr z,mo_key             ; (F3, F4: no menu)
        dec a
        jr mo_other
mo_up:
        ld a,(menu_sel)
        or a
        jr z,mo_key
        dec a
        jr mo_sel
mo_down:
        ld a,(menu_n)
        ld b,a
        ld a,(menu_sel)
        inc a
        cp b
        jr nc,mo_key
mo_sel:
        push af                 ; the bar off the old item, on the new one (scr_invert)
        ld a,(menu_sel)
        call mi_invert
        pop af
        ld (menu_sel),a
        call mi_invert
        jp mo_key

mo_left:                        ; the menus on the line by turns: Help, Apps, Tools
        ld c,2
        jr mo_lr
mo_right:
        ld c,1
mo_lr:
        ld a,(menu_cur)
        cp MENUS
        jp z,mo_key             ; the context menu: no next menu
        call menu_slot          ; A = 0, 1, 4: its place 0, 1, 2 in bar_menus
        cp 4
        jr nz,mo_lr1
        dec a
        dec a
mo_lr1:
        add a,c
        cp 3
        jr c,mo_lr2
        sub 3
mo_lr2:
        ld e,a
        ld d,0
        ld hl,bar_menus
        add hl,de
        ld a,(hl)
mo_other:
        push af
        call win_close
        pop af
        ld (menu_cur),a
        jp mo_build
mo_run_sel:
        ld a,(menu_n)
        or a
        jp z,mo_key
        call win_close
        ld a,(menu_sel)         ; item -> its record
        ld l,a
        add a,a
        add a,l
        ld e,a
        ld d,0
        ld hl,menu_list
        add hl,de
        ld a,(hl)               ; kind
        inc hl
        ld c,(hl)
        cp 3
        jr z,mo_view_as
        cp 1
        ld a,c
        jp c,br_cmd             ; a core command (its key as for ALPHA+letter)
        jp z,mod_run            ; a module
        inc a                   ; an application (F2): the module mounts runs its steps (app_sel = its number + 1)
        ld (app_sel),a
        ld a,'U'
        call mod_find_key
        jp nc,mod_run
        xor a
        ld (app_sel),a
        ret
mo_view_as:                     ; View as text / hex: the F3 module (view) with the argument VA_TEXT / VA_HEX
        ld a,c
        ld (next_arg),a
        ld a,(fk_mod+2)
        dec a
        jp mod_run

; mi_invert: the row of item A inverted (the bar: the inside of the window)
mi_invert:
        ld ix,menu_win
        add a,(ix+W_ROW)
        inc a
        ld d,a
        ld a,(ix+W_COL)
        inc a
        ld e,a
        ld a,(ix+W_W)
        sub 2
        ld b,a
        jp scr_invert

; menu_build: menu_list / menu_n for menu_cur: the core's items, then the modules of this menu
menu_build:
        xor a
        ld (menu_n),a
        ld hl,menu_list
        ld (menu_wp),hl
        ld a,(menu_cur)
        add a,a
        ld e,a
        ld d,0
        ld hl,menu_core
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DE = core items of the menu: key, text, ..., 0
mb_core:
        ld a,(de)
        or a
        jr z,mb_mods
        ld b,a                  ; key
        inc de
        ld c,a                  ; hotkey = the key when it is a letter, else the text's first letter
        cp 'A'
        jr c,mb_first
        cp 'Z'+1
        jr c,mb_hot
mb_first:
        ld a,(de)
        ld c,a
mb_hot:
        xor a                   ; kind: core
        call mb_add
mb_skip:
        ld a,(de)
        inc de
        or a
        jr nz,mb_skip
        jr mb_core
mb_mods:
        ld a,(menu_cur)
        cp MENUS
        jp z,mb_ctx
        cp MENU_APPS
        jr z,mb_apps
        cp MENU_HELP
        jr z,mb_group           ; Help: its modules
        ld a,MENU_FILE          ; Tools: the modules of File, Disk and Setup, by these groups
        call mb_group
        ld a,MENU_DISK
        call mb_group
        ld a,MENU_SETUP
mb_group:                       ; the modules of the group A
        ld c,a
        xor a
mb_mod:
        ld hl,mod_count
        cp (hl)
        ret nc
        push af
        push bc
        call mod_rec
        ld de,MR_MENU
        add hl,de
        ld a,(hl)
        cp c
        jr nz,mb_mod_next
        pop bc
        pop af
        push af
        push bc
        call mb_add_mod
mb_mod_next:
        pop bc
        pop af
        inc a
        jr mb_mod

; mb_apps: the applications of apps.cfg: a line "[title]" starts one (its steps for the module mounts follow).
; The file into APP_BUF (00h-ended), each title 00h-ended there, APP_PTRS: their addresses; the hotkey: its first
; letter
mb_apps:
        ld hl,APP_BUF
        ld (hl),0
        ld hl,s_apps_cfg
        ld a,FA_READ
        call api_file_open
        jr c,ma_none
        ld hl,APP_BUF
        ld bc,APP_MAX-1         ; (past the end of the file the card reads 00h)
        call api_file_read
        ld (hl),0
        call api_file_close
        ld hl,APP_BUF
        ld b,0                  ; the application's number
ma_line:                        ; HL = the start of a line
        ld a,(hl)
        or a
        ret z
        cp '['
        jr nz,ma_rest
        ld a,b
        cp MENU_ITEMS
        ret nc
        inc hl
        ex de,hl                ; DE = the title
        ld l,b
        ld h,0
        add hl,hl
        push bc
        ld bc,APP_PTRS
        add hl,bc
        pop bc
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,b                  ; the key by the order: 1-9, then A-Z (the author 2026-11-15)
        add a,'1'
        cp '9'+1
        jr c,ma_hot
        add a,'A'-'9'-1
ma_hot:
        ld c,a
        ld a,2                  ; kind: an application
        push bc
        call mb_add             ; (keeps DE)
        pop bc
        inc b
        ex de,hl
ma_title:                       ; the title ends at ']' or at the line's end: 00h there
        ld a,(hl)
        or a
        ret z
        cp 20h
        jr c,ma_eol
        inc hl
        cp ']'
        jr nz,ma_title
        dec hl
        ld (hl),0
        inc hl
ma_rest:                        ; the rest of the line
        ld a,(hl)
        or a
        ret z
        inc hl
        cp 0Ah
        jr nz,ma_rest
        jr ma_line
ma_eol:
        ld (hl),0               ; (CR LF: the LF ends an empty line)
        inc hl
        jr ma_line
ma_none:
        ld a,UC_STORNO          ; no apps.cfg: an empty menu (the error cleared)
        out (UC_CMD),a
        ret

; mb_ctx: the context menu after Open: for a file View, View as text, View as hex (the F3 module), Edit (the F4
; module) and the other modules for its extension (not the viewers: View hands the file to them), then the other
; modules of the group File
mb_ctx:
        ld hl,(dir_count)
        ld a,h
        or l
        ret z
        ld hl,(br_cur)
        call dir_entry
        bit DF_DIR,(hl)
        jr nz,mbc_file
        ld a,(fk_mod+2)         ; F3: View, View as text, View as hex
        or a
        jr z,mbc_edit
        dec a
        call mb_add_mod
        ld bc,VA_TEXT*256+'T'
        ld a,3
        call mb_add
        ld bc,VA_HEX*256+'X'
        ld a,3
        call mb_add
mbc_edit:
        ld a,(fk_mod+3)         ; F4: Edit
        or a
        jr z,mbc_ext0
        dec a
        call mb_add_mod
mbc_ext0:
        xor a
mbc_ext:
        call mod_find_ext_from
        jr c,mbc_file
        push af
        call mod_rec
        ld de,MR_FLAGS
        add hl,de
        bit 2,(hl)              ; MF_VIEW: through View
        jr nz,mbc_ext_next
        pop af
        push af
        call mb_listed
        jr z,mbc_ext_next
        pop af
        push af
        call mb_add_mod
mbc_ext_next:
        pop af
        inc a
        jr mbc_ext
mbc_file:
        xor a
mbc_fm:
        ld hl,mod_count
        cp (hl)
        ret nc
        push af
        call mod_rec
        ld de,MR_MENU
        add hl,de
        ld a,(hl)
        cp MENU_FILE
        jr nz,mbc_next
        pop af
        push af
        call mb_listed
        jr z,mbc_next
        pop af
        push af
        call mb_add_mod
mbc_next:
        pop af
        inc a
        jr mbc_fm

; mb_listed: Z when the module A is in the list already
mb_listed:
        ld c,a
        ld a,(menu_n)
        or a
        jr z,mbl_no
        ld b,a
        ld hl,menu_list
mbl_loop:
        ld a,(hl)
        inc hl
        dec a                   ; kind 1: a module
        jr nz,mbl_next
        ld a,(hl)
        cp c
        ret z
mbl_next:
        inc hl
        inc hl
        djnz mbl_loop
mbl_no:
        or 1
        ret

; mb_add_mod: the module A as an item; its letter: the key, not a letter (04h CTRL+D): the title's first
mb_add_mod:
        ld b,a
        call mod_rec
        ld de,MR_KEY
        add hl,de
        ld c,(hl)
        ld a,c
        cp 'A'
        jr nc,mam_key
        inc hl                  ; MR_TITLE
        ld c,(hl)
mam_key:
        ld a,1                  ; kind: module
        jp mb_add

; mb_add: item of kind A, id B, hotkey C (unless the list is full). Keeps DE
mb_add:
        push af
        ld a,(menu_n)
        cp MENU_ITEMS
        jr nc,mba_full
        inc a
        ld (menu_n),a
        ld hl,(menu_wp)
        pop af
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        ld (hl),c
        inc hl
        ld (menu_wp),hl
        ret
mba_full:
        pop af
        ret

; menu_draw: the items (IX = the window): " K text", the selected one as a bar
menu_draw:
        ld a,(menu_n)
        or a
        jr nz,mdr_items
        ld de,0
        call win_goto
        ld de,txtbuf
        ld hl,s_menu_empty
        call str_copy
        ld a,(menu_cur)         ; Apps: "(empty) /unicard/umgr/apps.cfg", where the applications come from
        cp MENU_APPS
        jr nz,mdr_empty
        ld a,' '
        ld (de),a
        inc de
        ld hl,s_apps_cfg
        call str_copy
mdr_empty:
        ld hl,txtbuf
        jp scr_puts
mdr_items:
        ld b,0
mdr_item:
        push bc
        ld a,(ix+W_ROW)         ; the row inside the frame, from its left edge
        inc a
        add a,b
        ld d,a
        ld a,(ix+W_COL)
        inc a
        ld e,a
        call scr_goto
        ld a,(menu_sel)
        cp b
        ld a,A_NORM
        jr nz,mdr_attr
        ld a,A_BAR
mdr_attr:
        ld (scr_attr),a
        ld a,b                  ; item record
        ld l,a
        add a,a
        add a,l
        ld e,a
        ld d,0
        ld hl,menu_list
        add hl,de
        ld a,' '
        call scr_putc
        inc hl
        inc hl
        ld a,(hl)               ; hotkey: reverse (the author 2026-11-15, as F1-F5 on the menu line); on the bar normal
        or a
        jr nz,mdr_key
        ld a,' '
        call scr_putc
        jr mdr_key_end
mdr_key:
        ld c,a
        ld a,(scr_attr)
        push af
        or a
        ld a,A_REV
        jr z,mdr_kattr
        xor a                   ; A_NORM on the bar
mdr_kattr:
        ld (scr_attr),a
        ld a,c
        call scr_putc
        pop af
        ld (scr_attr),a
mdr_key_end:
        ld a,' '
        call scr_putc
        dec hl
        ld c,(hl)               ; id
        dec hl
        ld a,(hl)               ; kind
        cp 2
        jr z,mdr_app
        cp 3
        jr z,mdr_viewas
        or a
        ld a,c
        push af                 ; core: the key is also the accelerator
        jr z,mdr_core
        call mod_rec
        ld de,MR_KEY
        add hl,de
        pop af
        ld a,(hl)               ; a module: its key
        push af
        inc hl                  ; MR_TITLE
        jr mdr_text
mdr_core:
        call menu_core_text     ; core: its text
        jr mdr_text
mdr_app:                        ; an application: its title, also where the accelerator would be
        ld l,c
        ld h,0
        add hl,hl
        ld de,APP_PTRS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,MOD_TITLEMAX+9
        call scr_putsn
        jr mdr_end
mdr_viewas:                     ; View as text / hex (no accelerator: TAB in the viewer)
        ld hl,s_view_text
        dec c
        jr z,mdr_va
        ld hl,s_view_hex
mdr_va:
        ld b,MOD_TITLEMAX+9
        call scr_putsn
        jr mdr_end
mdr_text:
        ld b,MOD_TITLEMAX
        call scr_putsn
        pop af                  ; the accelerator: a letter ALPHA+K, a control code CTRL+K, else none
        ld hl,s_acc_alpha
        cp 'Z'+1
        jr nc,mdr_noacc
        cp 'A'
        jr nc,mdr_acc
        ld hl,s_acc_ctrl
        add a,40h
        cp 'A'
        jr nc,mdr_acc
mdr_noacc:
        ld b,9
        call scr_spaces
        jr mdr_end
mdr_acc:
        push af
        call scr_puts
        pop af
        call scr_putc
        ld a,' '
        call scr_putc
mdr_end:
        ld a,A_NORM
        ld (scr_attr),a
        pop bc
        inc b
        ld a,(menu_n)
        cp b
        jp nz,mdr_item
        ret

; menu_core_text: HL = text of the core item with the key A (in the lists of menu_core)
menu_core_text:
        ld c,a
        ld hl,menu_core_all
mct_find:
        ld a,(hl)
        inc hl
        or a
        jr z,mct_find           ; the end of one menu's list
        cp c
        ret z
mct_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,mct_skip
        jr mct_find

; menu_slot: the F-key of the menu A on the line (0 F1 Help, 1 F2 Apps, 4 F5 Tools). Out: A
menu_slot:
        ld hl,slot_menu
        ld b,0
msl_find:
        cp (hl)
        jr z,msl_found
        inc hl
        inc b
        jr msl_find
msl_found:
        ld a,b
        ret

; ---- bar_fkey: the F-key A (0 = F1 .. 9 = F10) in the browser: its menu (F1, F2, F5) or a module's action ----
bar_fkey:
        ld e,a
        ld d,0
        cp 5
        jr nc,bfk_mod
        ld hl,slot_menu
        add hl,de
        ld a,(hl)
        cp 0FFh
        jp nz,menu_open
bfk_mod:
        ld hl,fk_mod
        add hl,de
        ld a,(hl)
        or a
        ret z                   ; no module there
        dec a
        jp mod_run

; bar_label: the label of the F-key A (0-9) on the menu line. Out: HL; CF = 1 none (no module there)
bar_label:
        ld hl,s_bar_help
        or a
        ret z
        ld hl,s_bar_apps
        cp 1
        ret z
        ld hl,s_bar_tools
        cp 4
        ret z
        ld e,a
        ld d,0
        ld hl,fk_mod
        add hl,de
        ld a,(hl)
        or a
        scf
        ret z
        ld a,e                  ; fk_lbl + 7 * A
        add a,a
        add a,a
        add a,a
        sub e
        ld e,a
        ld hl,fk_lbl
        add hl,de
        or a
        ret

; ---- bar_idle: once per frame in the browser: SHIFT held alone (BAR_DELAY frames), the menu line shows F6-F10;
;      released, F1-F5 again ----
bar_idle:
        ld a,(win_cnt)          ; (a window over the browser: the line stays)
        or a
        ret nz
        ld a,(kbd_mods)
        rrca
        jr nc,bq_up
        ld a,(bar_shift)
        or a
        ret nz                  ; shown already
        ld a,(kbd_last)         ; another key held (SHIFT+letter, SHIFT+arrow): not alone
        or a
        jr nz,bq_zero
        ld hl,bar_cnt
        inc (hl)
        ld a,(hl)
        cp BAR_DELAY
        ret c
        ld a,1
        ld (bar_shift),a
        jp ui_menu
bq_up:
        ld a,(bar_shift)
        or a
        jr z,bq_zero
        xor a
        ld (bar_shift),a
        ld (bar_cnt),a
        jp ui_menu
bq_zero:
        xor a
        ld (bar_cnt),a
        ret

menu_core:                      ; the core's items of the menus 0-5 (Tools, Apps, -, -, Help, the context menu;
        defw menu_tools, menu_none, menu_none, menu_none, menu_none, menu_ctx ; Reboot: on the line, ALPHA+R)
menu_core_all:                  ; key of the browser (also the hotkey; not a letter: the text's first letter), text
menu_tools:                     ; (the sort: A-Z, Z-A, AZaz, zaZA by turns)
        defb 'S', 'Sort: next order', 0
        defb 0
menu_ctx:
        defb 81h, 'Open', 0     ; what CR does
menu_none:
        defb 0
slot_menu:                      ; F1-F5: the menu on the line (0FFh: an F-key of a module)
        defb MENU_HELP, MENU_APPS, 0FFh, 0FFh, MENU_TOOLS
bar_menus:                      ; the menus on the line in their order (LEFT / RIGHT)
        defb MENU_HELP, MENU_APPS, MENU_TOOLS
s_bar_help:
        defb 'Help', 0
s_bar_apps:
        defb 'Apps', 0
s_bar_tools:
        defb 'Tools', 0
s_view_text:
        defb 'View as text', 0
s_view_hex:
        defb 'View as hex', 0
s_acc_alpha:
        defb ' SHIFT+', 0
s_acc_ctrl:
        defb '  CTRL+', 0
s_menu_empty:
        defb '(empty)', 0
s_apps_cfg:
        defb '/unicard/umgr/apps.cfg', 0
