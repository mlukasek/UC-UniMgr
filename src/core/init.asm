; Unicard Manager 3.0 - what runs only at the start (from init, main.asm). Assembled after the resident core
; (resident_end), loaded with it, below 7000h (tools/mkmzf.py): the modules' work area may overwrite it later, so
; nothing resident may call it or read its data (tools/initcheck.py). font_build (font.asm) is here too.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

; ==== from main.asm ====

; ---- init: works both when started from the MZ-700 mode and from the MZ-800 IPL / the card's loader ----
init:
        di
        ld a,DMD_640x2          ; MZ-800 mode first: the memory map below is the native one
        out (P_DMD),a
        ld sp,STACK_TOP
        out (P_BANK0),a         ; RAM at 0000h-1FFFh (low ROM and CG-ROM off)
        out (P_BANK1),a         ; RAM at E000h-FFFFh
        in a,(P_BANK1)          ; CG-ROM and VRAM unmapped: RAM everywhere
        ld a,0EDh               ; RETN at 0066h: an NMI returns
        ld (0066h),a
        ld a,45h
        ld (0067h),a
        ld hl,vars_start        ; variables to zero
        ld de,vars_start+1
        ld bc,vars_end-vars_start-1
        ld (hl),0
        ldir
        call mx_detect
        call font_build
        call sharp_init
        call scr_init
        call kbd_init
        call uc_detect
        call ui_make_title
        call mnt_read           ; row 1: the mounted images
        call clk_first
        call mod_scan
        call mod_starts
        call sort_load          ; the sort kept from the last time
        call br_start
        call fx_start
        ld a,1
        ld (core_state),a
        jp main_loop

; ==== from main.asm ====

; ---- mod_starts: the start entry of every module with MF_START (the module fav: the recently run programs). This
;      code lies in the work area: the entry uses only its own memory (docs/moduly.md) ----
mod_starts:
        ld a,(mod_count)
        or a
        ret z
        ld b,a
        xor a
mst_loop:
        push bc
        push af
        call mod_rec
        ld de,MR_FLAGS
        add hl,de
        bit 3,(hl)              ; MF_START
        jr z,mst_next
        pop af
        push af
        ld c,MH_START
        call mod_load
        jr c,mst_next
        ld hl,(mod_call+1)
        call mst_jp
mst_next:
        pop af
        pop bc
        inc a
        djnz mst_loop
        ret
mst_jp:
        jp (hl)

; ---- clk_first: the time before the first draw ----
clk_first:
        ld a,(uc_present)
        or a
        ret z
        call uc_rtc_time
        ret c
        ld hl,clk_new
        ld de,clk_time
        ld bc,3
        ldir
        ret

; ==== from screen.asm ====

; ---- scr_init: VRAM extension detection, display mode, palette, border, no scroll, cleared screen ----
scr_init:
        xor a
        ld (scr_color),a
        ld (scr_attr),a
        ld a,DMD_640x2
        out (P_DMD),a
        call vram_on
        ld a,(tb_flags)
        bit TBF_NOEXT,a
        jr nz,si_mode
        ld a,WF_SINGLE+PL_III   ; write and read back plane III: without the extension it reads FFh
        out (P_WF),a
        ld a,PL_III
        out (P_RF),a
        ld hl,VRAM
        ld (hl),5Ah
        ld a,(hl)
        cp 5Ah
        jr nz,si_mode
        ld (hl),0A5h
        ld a,(hl)
        cp 0A5h
        jr nz,si_mode
        ld a,1
        ld (scr_color),a
si_mode:
        ld a,PL_I
        out (P_RF),a
        call vram_off
        ld a,(scr_color)
        or a
        ld a,DMD_640x2
        jr z,si_dmd
        ld a,DMD_640x4
si_dmd:
        out (P_DMD),a
        ld hl,pal_mono
        ld a,(scr_color)
        or a
        jr z,si_pal
        ld hl,pal_color
si_pal:
        ld bc,4*256+P_PAL
        otir
        ld a,PAL_C0             ; border black
        ld bc,SR_BCOL*256+P_SCROLL
        out (c),a
        jp scr_cls              ; (no scroll)

pal_mono:
        defb 00h+PAL_M0, 10h+PAL_M1, 20h+PAL_M0, 30h+PAL_M1
pal_color:
        defb 00h+PAL_C0, 10h+PAL_C1, 20h+PAL_C2, 30h+PAL_C3

; ==== from card.asm ====

; ---- uc_detect: is a card there, which one, what can it do. Fills uc_present, uc_revd, uc_info, uc_caps ----
uc_detect:
        ld a,UC_STSR
        out (UC_CMD),a
        in a,(UC_CMD)
        inc a                   ; FFh: nothing on the port
        ret z
        xor a                   ; RESET (the repository state survives a reset of the MZ)
        out (UC_CMD),a
        ld a,UC_ASCII
        out (UC_CMD),a
        ld a,UC_REVD
        out (UC_CMD),a
        call uc_status4         ; expect 02h (output ready, no error), 06h (REVD), 4 bytes to read
        and 83h
        cp 02h
        ret nz
        ld a,(uc_sts+1)
        cp UC_REVD
        ret nz
        ld hl,uc_revd
        ld bc,4*256+UC_DATA
        inir
        ld a,1
        ld (uc_present),a
        ld a,(uc_revd+2)
        cp REVD_MZPICO
        jr nz,uc_det_info
        ld hl,CAP_MZPICO
        ld (uc_caps),hl
uc_det_info:
        ld a,UC_INFO            ; extension info: an ERROR on a card without it (mk3b fw 0.26)
        out (UC_CMD),a
        call uc_status4
        and 82h
        cp 02h
        jr nz,uc_det_noinfo
        ld a,(uc_sts+1)
        cp UC_INFO
        jr nz,uc_det_noinfo
        ld a,(uc_sts+2)         ; bytes to read
        cp 16
        jr c,uc_det_noinfo
        ld hl,uc_info
        ld bc,16*256+UC_DATA
        inir
        ld hl,(uc_caps)
        ld a,l
        or CAP_INFO
        ld l,a
        ld a,(uc_info+3)        ; feature bits: 01h Wi-Fi (MZPico) or cloud (mk3b), 08h NET
        bit 0,a
        jr z,uc_det_nowifi
        set 5,l                 ; CAP_CLOUD
        ld a,(uc_revd+2)        ; Wi-Fi only on a card with it: not the mk3b (REVD 3 and board 1: Ethernet, its
        cp REVD_UNICARD         ; bit 0 is the cloud); MZPico, DPI-1, MZ-UniPi (board 2)
        jr nz,uc_det_wifi
        ld a,(uc_info+1)
        cp 2
        jr nz,uc_det_nowifi
uc_det_wifi:
        set 3,l                 ; CAP_WIFI
uc_det_nowifi:
        ld a,(uc_info+8)        ; UC flags: 80h the volume cloud:
        bit 7,a
        jr z,uc_det_nocloud
        set 5,l                 ; CAP_CLOUD
uc_det_nocloud:
        ld a,(uc_info+3)
        bit 3,a
        jr z,uc_det_nonet
        set 2,l                 ; CAP_NET
uc_det_nonet:
        ld a,(uc_info)          ; revision 2: UC API rev 2 (fixed SEEK, MOUNTS, COPY ...)
        cp 2
        jr c,uc_det_norev2
        set 1,l                 ; CAP_REV2
        ld a,(uc_info+9)        ; UC flags high: 01h remote keys (RKEY 9Ch), 02h the volume ftp:
        rrca
        jr nc,uc_det_norkey
        set 6,l                 ; CAP_RKEY
uc_det_norkey:
        rrca
        jr nc,uc_det_norev2
        set 7,l                 ; CAP_FTP
uc_det_norev2:
        ld (uc_caps),hl
        ret
uc_det_noinfo:
        ld a,UC_STORNO          ; clear the error of the unknown command
        out (UC_CMD),a
        ret

; ==== from ui.asm ====

; ---- ui_make_title: title_buf, title_len: "Unicard Manager 3.0 beta 1 (fw 0.34)" by the card (the author 2026-11-14:
;      the API follows from the firmware, the whole text is in Info): Unicard (mk3b), UniPi (INFO board 2),
;      MZPico; without a card "Unicard Manager 3.0 beta 1 (no card)" (the version: version.inc) ----
ui_make_title:
        ld de,title_buf
        ld hl,s_unicard
        ld a,(uc_present)
        or a
        jr z,umt_name
        ld a,(uc_revd+2)
        cp REVD_MZPICO
        jr nz,umt_unipi
        ld hl,s_mzpico
        jr umt_name
umt_unipi:
        ld a,(uc_caps)
        and CAP_INFO
        jr z,umt_name
        ld a,(uc_info)          ; INFO rev 2, board 2: MZ-UniPi
        cp 2
        jr nz,umt_name
        ld a,(uc_info+1)
        cp 2
        jr nz,umt_name
        ld hl,s_unipi
umt_name:
        call str_copy
        ld hl,s_title
        call str_copy
        ld hl,s_nocard_t
        ld a,(uc_present)
        or a
        jr z,umt_end
        ld hl,s_fw_t
        call str_copy
        call uct_version
        ld hl,s_close
umt_end:
        call str_copy
        ex de,hl
        ld de,title_buf
        or a
        sbc hl,de
        ld a,l
        ld (title_len),a
        ret

; ==== from ui.asm ====

s_title:
        defb ' Manager '
        include "version.inc"   ; "3.0 beta 1"
        defb 0
s_fw_t:
        defb ' (fw ', 0
s_close:
        defb ')', 0
s_nocard_t:
        defb ' (no card)', 0
s_unipi:
        defb 'UniPi', 0

; ==== from modules.asm ====

; ---- mod_scan: the module table from the headers of /unicard/umgr/*.umx (at start, before the browser) ----
mod_scan:
        xor a
        ld (mod_count),a
        ld hl,fk_mod            ; no F-keys of modules yet
        ld b,10
msc_fk:
        ld (hl),a
        inc hl
        djnz msc_fk
        ld a,(uc_present)
        or a
        ret z
        ld hl,s_mod_dir
        ld de,cur_path
        call str_copy
        call dir_load
        jr c,ms_end
        ld bc,0
ms_entry:
        ld hl,(dir_count)
        or a
        sbc hl,bc
        jr z,ms_end
        push bc
        ld h,b
        ld l,c
        call dir_entry
        call ms_one
        pop bc
        inc bc
        ld a,(mod_count)
        cp MOD_MAX
        jr c,ms_entry
ms_end:
        ld hl,cur_path          ; back to the root (the browser starts there)
        ld (hl),'/'
        inc hl
        ld (hl),0
        ret

; ms_one: entry HL: a module? Its header into the table
ms_one:
        ld a,(hl)
        and 1 << DF_DIR
        ret nz
        ld de,5
        add hl,de
        ld a,(hl)               ; name length
        cp MOD_NAMEMAX+1
        ret nc
        cp 5
        ret c
        inc hl
        push hl                 ; name
        ld e,a
        ld d,0
        add hl,de
        dec hl                  ; the extension ".UMX" (any case)
        ld a,(hl)
        and 0DFh
        cp 'X'
        jp nz,ms_no
        dec hl
        ld a,(hl)
        and 0DFh
        cp 'M'
        jp nz,ms_no
        dec hl
        ld a,(hl)
        and 0DFh
        cp 'U'
        jp nz,ms_no
        dec hl
        ld a,(hl)
        cp '.'
        jp nz,ms_no
        pop hl
        push hl
        call mod_path           ; modpath = /unicard/umgr/NAME
        ld hl,modpath
        ld a,FA_READ
        call api_file_open
        jr c,ms_close
        ld hl,mod_hdr
        ld bc,MH_LEN
        call api_file_read
ms_close:
        call api_file_close
        ld hl,mod_hdr           ; 'UMX', ABI not newer than the core
        ld a,(hl)
        cp 'U'
        jp nz,ms_no
        inc hl
        ld a,(hl)
        cp 'M'
        jp nz,ms_no
        inc hl
        ld a,(hl)
        cp 'X'
        jp nz,ms_no
        ld a,(mod_hdr+MH_ABI)
        cp ABI_VERSION+1
        jp nc,ms_no
        ld hl,(mod_hdr+MH_CAPS) ; capabilities the card must have
        ld a,(uc_caps)
        cpl
        and l
        jp nz,ms_no
        ld a,(uc_caps+1)
        cpl
        and h
        jp nz,ms_no
        ld a,(mod_count)        ; the record
        call mod_rec
        ex de,hl
        pop hl                  ; name
        push de
        call str_copy           ; (at most 12 characters, checked above)
        pop ix
        ld a,(mod_hdr+MH_FLAGS)
        ld (ix+MR_FLAGS),a
        ld a,(mod_hdr+MH_MENU)
        ld (ix+MR_MENU),a
        ld a,(mod_hdr+MH_KEY)
        ld (ix+MR_KEY),a
        push ix
        pop hl
        ld de,MR_TITLE
        add hl,de
        ex de,hl
        ld hl,mod_hdr+MH_TITLE
        ld bc,MOD_TITLEMAX
        ldir
        xor a
        ld (de),a
        push ix
        pop hl
        ld de,MR_EXTS
        add hl,de
        ex de,hl
        ld hl,mod_hdr+MH_EXTS
        ld bc,12
        ldir
        ld a,(mod_hdr+MH_FKEY)  ; an F-key of a direct action: F3, F4, F6-F10 (F1, F2, F5 are the core's menus);
        dec a                   ; the first module taking it has it
        cp 10
        jr nc,ms_count
        cp 2
        jr c,ms_count
        cp 4
        jr z,ms_count
        ld e,a
        ld d,0
        ld hl,fk_mod
        add hl,de
        ld a,(hl)
        or a
        jr nz,ms_count
        ld a,(mod_count)
        inc a
        ld (hl),a
        ld a,e                  ; its label: fk_lbl + 7 * F-key
        add a,a
        add a,a
        add a,a
        sub e
        ld e,a
        ld hl,fk_lbl
        add hl,de
        ex de,hl
        ld hl,mod_hdr+MH_FKLBL
        ld bc,FK_LBL-1
        ldir
        xor a
        ld (de),a
ms_count:
        ld hl,mod_count
        inc (hl)
        ret
ms_no:
        pop hl
        ret

; ==== from browser.asm ====

sort_load:
        ld hl,s_sortcfg
        ld a,FA_READ
        call api_file_open
        ret c
        ld hl,txtbuf
        ld bc,1
        call api_file_read
        call api_file_close
        ld a,(txtbuf)
        sub '0'
        cp 4
        ret nc
        ld (sort_flags),a
        ret

; ==== from kbd.asm ====

; ---- kbd_init: counter 1 of the 8253 free-running (mode 2, 65536 steps = 4.2 s). The monitor sets it again for
;      a program it starts (run.asm) ----
kbd_init:
        ld a,74h                ; counter 1, LSB and MSB, mode 2, binary
        out (P_PIT_CTL),a
        xor a
        out (P_PIT0+1),a
        out (P_PIT0+1),a
        ret

; ==== MemExt ====

; ---- mx_detect: MemExt (the author 2026-11-14; as MX_DETECT of MZ-RomWBW, Source/MZ800/mzcommon.asm) -> memext:
;      0 none, 1 PEHU (8 KB banks: an OUT to the odd page maps the pair), 2 Luftner (4 KB banks, each page on its
;      own). Tested on page A (A000h: DIR_AREA, free at start, the VRAM unmapped) with banks 20h and 22h; their first
;      bytes are restored, pages A and B are left identity mapped. Without MemExt port E7h does nothing ----
MX_ADDR     equ 0A000h
MX_PAGE     equ 0A0h            ; its page in B (high MX_ADDR)
mx_detect:
        ld hl,MX_ADDR
        ld bc,MX_ADDR+P_MEMEXT  ; page A
        ld a,20h                ; bank X
        out (c),a
        ld d,(hl)               ; its first byte
        ld (hl),0AAh
        ld a,22h                ; bank Y
        out (c),a
        ld e,(hl)
        ld (hl),55h
        ld a,20h                ; X again
        out (c),a
        ld a,(hl)
        cp 0AAh
        ret nz                  ; the same RAM: no MemExt (nothing to restore: A000h is free)
        ld b,MX_PAGE+10h        ; page B, the odd page of the pair
        ld a,22h
        out (c),a
        ld b,MX_PAGE
        ld a,(hl)               ; PEHU maps the pair (55h), Luftner page B only (AAh at A000h)
        cp 55h
        ld a,1
        jr z,mxd_type
        inc a
mxd_type:
        ld (memext),a
        ld a,22h                ; the first bytes back
        out (c),a
        ld (hl),e
        ld a,20h
        out (c),a
        ld (hl),d
        ld a,(memext)           ; the identity map of pages A and B
        dec a
        ld a,MX_PAGE/32         ; PEHU: 8 KB bank 5 at A000h-BFFFh
        jr z,mxd_map
        ld a,MX_PAGE/16         ; Luftner: 4 KB banks 0Ah and 0Bh
        out (c),a
        ld b,MX_PAGE+10h
        inc a
mxd_map:
        out (c),a
        ret

; ==== the Sharp logo ====

; ---- sharp_init: the Sharp logo (logo_sharp, half width) doubled into sharp_buf for sharp_draw (fx.asm) ----
sharp_init:
        ld de,logo_sharp
        ld hl,sharp_buf
        ld b,LOGO_SHARP_HW*LOGO_SHARP_H
        jp dbl_bytes

        include "logoinit.inc"

; ==== font_build ====

        include "font.asm"
