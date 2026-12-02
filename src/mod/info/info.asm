; Module INFO: the information (ALPHA+I, Help menu): the version, the card (as in the header), its firmware text
; (REV), the SD card's size (GETFREE), with the UC API rev 2 the features (INFO, the UC flags) and the network of the
; card (GETCONFIG STATUS), the display, the memory (MemExt), the authors. Out of the core since 2026-11-13.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

TEXT        equ 6000h           ; the text of the dialog (work area)
REC         equ 7F00h           ; a GETCONFIG record (80 bytes)

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_HELP, 'I', 0
        defw mod_end-MOD_BASE
        defw in_run, 0
        defw 0
        defb 'Information'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

; ---- in_run ----
in_run:
        call API_INFO
        push hl
        pop ix                  ; IX = the core's information block
        ld de,TEXT
        ld hl,s_ver
        call API_STRCPY
        ld hl,s_card
        call API_STRCPY
        call API_CARD_TEXT
        ld a,UC_REV             ; the firmware's text: REV, up to 0Dh (at most 40 characters)
        out (UC_CMD),a
        call uc_sts
        and 82h
        cp 02h
        jr nz,in_free
        ld hl,s_rev
        call API_STRCPY
        ld b,40
in_rev:
        in a,(UC_DATA)
        cp 20h
        jr c,in_free
        ld (de),a
        inc de
        djnz in_rev
in_free:
        ld a,UC_STORNO          ; the rest of the output away
        out (UC_CMD),a
        ld a,UC_GETFREE         ; the SD card: total and free sectors of 512 bytes -> MB (>> 11)
        out (UC_CMD),a
        call uc_sts
        and 82h
        cp 02h
        jr nz,in_display
        push de
        ld hl,total
        ld bc,4*256+UC_DATA
        inir
        ld hl,free
        ld b,4
        inir
        pop de
        ld hl,s_sd
        call API_STRCPY
        ld hl,total
        call mb
        ld hl,s_mb
        call API_STRCPY
        ld hl,free
        call mb
        ld hl,s_free
        call API_STRCPY
        ld l,(ix+CI_CAPS)
        ld h,(ix+CI_CAPS+1)
        ld a,(hl)
        and CAP_REV2
        call nz,in_rev2
in_display:
        ld hl,s_disp
        call API_STRCPY
        ld l,(ix+CI_COLOR)
        ld h,(ix+CI_COLOR+1)
        ld a,(hl)
        or a
        ld hl,s_mono
        jr z,in_disp1
        ld hl,s_color
in_disp1:
        call API_STRCPY
        ld hl,s_mem
        call API_STRCPY
        ld l,(ix+CI_MEMEXT)
        ld h,(ix+CI_MEMEXT+1)
        ld a,(hl)               ; 0 none, 1 PEHU, 2 Luftner
        ld hl,s_mem64
        or a
        jr z,in_mem1
        ld hl,s_pehu
        dec a
        jr z,in_mem1
        ld hl,s_luft
in_mem1:
        call API_STRCPY
        ld hl,s_copy
        call API_STRCPY
        ld hl,TEXT
        jp API_MSG

; mb: the number of sectors at HL (4 bytes) in MB (>> 11) as decimal to DE
mb:
        push de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)               ; BCDE
        ld a,11
mb_shr:
        srl b
        rr c
        rr d
        rr e
        dec a
        jr nz,mb_shr
        ld (num),de
        ld (num+2),bc
        pop de
        ld hl,num
        jp API_DEC32

; in_rev2: "Features: ..." from the UC flags of INFO (byte 8, docs/api.md 4.1) and "Network:  IP .., link ..,
; NTP .." from GETCONFIG STATUS to DE
in_rev2:
        ld hl,s_feat
        call API_STRCPY
        ld l,(ix+CI_UCINFO)
        ld h,(ix+CI_UCINFO+1)
        ld bc,8
        add hl,bc
        ld c,(hl)
        ld hl,s_feat_names      ; bit 0 first
        ld b,7
if_bit:
        rr c
        jr nc,if_skip
        call API_STRCPY
        ld a,' '
        ld (de),a
        inc de
        inc hl                  ; past the 00h
        jr if_next
if_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,if_skip
if_next:
        djnz if_bit
        xor a
        ld (de),a
        ld hl,s_net
        call API_STRCPY
        ld a,UC_GETCONFIG
        out (UC_CMD),a
        ld hl,s_status
        call API_UC_SENDSTR
        call uc_sts
        rlca
        ret c
in_rec:
        call uc_sts
        and 04h                 ; status bit 2: a record is there
        ret z
        push de
        ld hl,REC
        ld bc,80*256+UC_DATA
        inir
        pop de
        ld hl,net_tab           ; IPADDR, LINK, NTP come in this order
        ld b,3
in_key:
        push bc
        push hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push de
        ld de,REC
        call streq
        pop de
        pop hl
        pop bc
        jr z,in_take
        inc hl
        inc hl
        inc hl
        inc hl
        djnz in_key
        jr in_rec
in_take:
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ; the text before the value
        call API_STRCPY
        ld hl,REC+16
        call API_STRCPY
        jr in_rec

net_tab:
        defw s_k_ip, s_p_ip, s_k_link, s_p_link, s_k_ntp, s_p_ntp

; uc_sts: STSR and the 4 status bytes to sts. Out: A = byte 0. Keeps BC, DE, HL
uc_sts:
        push hl
        push bc
        ld a,UC_STSR
        out (UC_CMD),a
        ld hl,sts
        ld bc,4*256+UC_CMD
        inir
        pop bc
        pop hl
        ld a,(sts)
        ret

; streq: Z when the strings HL and DE are equal
streq:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr streq

s_ver:
        defb 'Unicard Manager '
        include "version.inc"   ; "3.0 beta 1"
        defb 0Dh, 0Dh, 0
s_card:
        defb 'Card:     ', 0
s_rev:
        defb 0Dh, 'Firmware: ', 0
s_sd:
        defb 0Dh, 'SD card:  ', 0
s_mb:
        defb ' MB, ', 0
s_free:
        defb ' MB free', 0
s_disp:
        defb 0Dh, 'Display:  ', 0
s_mono:
        defb '640x200 mono', 0
s_color:
        defb '640x200 4 colours (VRAM extension)', 0
s_mem:
        defb 0Dh, 'Memory:   ', 0
s_mem64:
        defb '64 KB', 0
s_pehu:
        defb 'MemExt PEHU (Peroutka-Hucik)', 0
s_luft:
        defb 'MemExt Luftner', 0
s_feat:
        defb 0Dh, 'Features: ', 0
s_feat_names:
        defb 'CONFIG', 0, 'MOUNTS', 0, 'COPY', 0, 'SEEK', 0, 'LFN', 0, 'EJECT', 0, 'RESTART', 0
s_net:
        defb 0Dh, 'Network:  ', 0
s_status:
        defb 'STATUS', 0
s_k_ip:
        defb 'IPADDR', 0
s_k_link:
        defb 'LINK', 0
s_k_ntp:
        defb 'NTP', 0
s_p_ip:
        defb 'IP ', 0
s_p_link:
        defb ', link ', 0
s_p_ntp:
        defb ', NTP ', 0
s_copy:
        defb 0Dh, 0Dh, '(c) 2026 Martin Lukasek, GPL-3.0', 0Dh
        defb 'Based on the work of Michal Hucik (ORDOZ), nobomi and Mikes', 0Dh
        defb 'Font accents after the CP/M of J. Lamac (L.E.C.)', 0

sts:        defs 4
total:      defs 4
free:       defs 4
num:        defs 4

mod_end:
