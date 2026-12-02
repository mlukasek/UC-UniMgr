; Module NETWORK: network, FTP and clock (NTP) settings of the card in /unicard/network.cfg (N in the browser,
; Setup menu).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; The values are read from network.cfg (ini.inc). Saving:
;   - a card with the UC API rev 2 (CAP_REV2): SETCONFIG NETWORK for every changed field, the card uses the network
;     at once (docs/api.md); the title and the message show the card's state from GETCONFIG STATUS;
;   - the mk3b firmware 0.26: network.cfg is written, the card reads it at power-on only.
; TIMEZONE (a POSIX TZ string) lets the firmware 0.28 set an unset clock from NTP_SERVER.
; NETRELAY: the relay of network games (NET A0h-A9h) for the firmware with the WebSocket, empty = api.mzpico.com.

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_SETUP, 'N', 0
        defw mod_end-MOD_BASE
        defw nw_run, 0
        defw 0
        defb 'Network and FTP'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

NTEXT       equ 11              ; text fields (the first 5 are IP addresses), then DHCP
NFIELDS     equ NTEXT+1
REC         equ 80              ; a GETCONFIG record: key 16 + value 64
S_DIR       equ 04h             ; status bit 2: a record stream

nw_run:
        call API_INFO           ; the card with the UC API rev 2?
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ld (rev2),a
        ld hl,secs
        ld (ini_secs),hl
        ld hl,s_path
        call ini_load
        jp c,nw_big
        ld ix,fields            ; the values from the file
        ld b,NTEXT
nw_get:
        push bc
        ld l,(ix+FD_USER)       ; key
        ld h,(ix+FD_USER+1)
        ld e,(ix+FD_VALUE)
        ld d,(ix+FD_VALUE+1)
        ld b,(ix+FD_ROOM)
        call ini_get
        ld bc,FD_LEN
        add ix,bc
        pop bc
        djnz nw_get
        ld hl,k_dhcp            ; DHCP=1: the box ticked
        ld de,v_raw
        ld b,3
        call ini_get
        ld hl,v_raw
        ld de,s_one
        call fm_streq
        ld a,0
        jr nz,nw_dh
        inc a
nw_dh:  ld (v_dhcp),a
        ld hl,vals              ; the values as loaded: only the changed ones go by SETCONFIG
        ld de,orig
        ld bc,vals_end-vals
        ldir
        ld a,(rev2)
        or a
        jr z,nw_form
        call nw_state           ; the title with the card's state
        ld hl,s_title2
        ld de,tbuf
        call API_STRCPY
        ld hl,sbuf
        call API_STRCPY
        ld hl,tbuf
        ld (form),hl
nw_form:
        ld iy,form
        call form_run
        ret c                   ; ESC
        ld ix,fields            ; the addresses must be right (or empty)
        ld b,5
nw_check:
        push bc
        ld l,(ix+FD_VALUE)
        ld h,(ix+FD_VALUE+1)
        call form_ip_ok
        pop bc
        jp c,nw_bad_ip
        ld de,FD_LEN
        add ix,de
        djnz nw_check
        ld a,(rev2)
        or a
        jp nz,nw_save_rev2
        ld ix,fields            ; into the file
        ld b,NTEXT
nw_set:
        push bc
        ld l,(ix+FD_USER)
        ld h,(ix+FD_USER+1)
        ld e,(ix+FD_VALUE)
        ld d,(ix+FD_VALUE+1)
        call nw_ini_set
        pop bc
        jp c,nw_big
        ld de,FD_LEN
        add ix,de
        djnz nw_set
        ld hl,k_dhcp
        call nw_dhcp_text
        call nw_ini_set
        jr c,nw_big
        call ini_save
        jr c,nw_err
        ld hl,s_saved
        jp API_MSG

; nw_save_rev2: SETCONFIG NETWORK of the changed fields, the card uses them at once
nw_save_rev2:
        ld ix,fields
        ld b,NTEXT
ns_loop:
        push bc
        ld l,(ix+FD_VALUE)
        ld h,(ix+FD_VALUE+1)
        push hl
        ld de,orig-vals
        add hl,de
        ex de,hl
        pop hl
        push hl
        call fm_streq
        pop hl
        jr z,ns_next
        ld e,(ix+FD_USER)
        ld d,(ix+FD_USER+1)
        call nw_setcfg
        jr c,ns_err
ns_next:
        ld de,FD_LEN
        add ix,de
        pop bc
        djnz ns_loop
        ld a,(v_dhcp)
        ld hl,o_dhcp
        cp (hl)
        jr z,ns_done
        call nw_dhcp_text
        ex de,hl                ; HL = "1" / "0"
        ld de,k_dhcp
        call nw_setcfg
        jr c,nw_err2
ns_done:
        call nw_state           ; the card's state now
        ld hl,s_applied
        ld de,tbuf
        call API_STRCPY
        ld hl,sbuf
        call API_STRCPY
        ld hl,tbuf
        jp API_MSG
ns_err:
        pop bc
nw_err2:
        ld hl,s_err2
        jp API_MSG
nw_bad_ip:
        ld hl,s_bad_ip
        call API_MSG
        jp nw_form
nw_big:
        ld hl,s_big
        jp API_MSG
nw_err:
        ld hl,s_err
        jp API_MSG

; nw_ini_set: the key HL = value DE into the file (a key that is not there and stays empty is not added).
; Out: CF = 1 the file is full
nw_ini_set:
        push de
        push hl
        call ini_find
        pop hl
        pop de
        jr nc,nis_set
        ld a,(de)
        or a
        ret z                   ; (CF = 0)
nis_set:
        jp ini_set

; nw_dhcp_text: DE = "1" or "0" after the DHCP box (or "" for an unticked box not in the file: nw_ini_set
; leaves it out then). Keeps HL
nw_dhcp_text:
        ld de,s_one
        ld a,(v_dhcp)
        or a
        ret nz
        ld de,s_zero
        ld a,(o_dhcp)           ; was ticked: write 0; never was: leave the key away
        or a
        ret nz
        ld de,s_empty
        ret

; nw_setcfg: SETCONFIG NETWORK key DE = value HL (empty: the key is deleted). Out: CF = 1 error
nw_setcfg:
        push hl
        push de
        ld a,UC_SETCONFIG
        out (UC_CMD),a
        ld hl,secs
        call API_UC_SENDSTR
        pop hl
        call API_UC_SENDSTR
        pop hl
        call API_UC_SENDSTR
        call API_UC_STATUS
        rlca                    ; CF = ERROR
        ret

; nw_state: sbuf = "IP a.b.c.d, link 1, NTP SET" from GETCONFIG STATUS ("" when it fails)
nw_state:
        xor a
        ld (sbuf),a
        ld (v_sip),a
        ld (v_slink),a
        ld (v_sntp),a
        ld a,UC_GETCONFIG
        out (UC_CMD),a
        ld hl,s_status
        call API_UC_SENDSTR
        call API_UC_STATUS
        rlca
        ret c
nst_rec:
        call API_UC_STATUS
        and S_DIR
        jr z,nst_join
        ld hl,rec
        ld bc,REC
        call API_FREAD
        ld hl,rec
        ld de,k_ip
        call fm_streq
        ld de,v_sip
        jr z,nst_take
        ld hl,rec
        ld de,k_link
        call fm_streq
        ld de,v_slink
        jr z,nst_take
        ld hl,rec
        ld de,k_ntpst
        call fm_streq
        ld de,v_sntp
        jr nz,nst_rec
nst_take:
        ld hl,rec+16            ; the value (at most 15 characters kept)
        ld bc,15
        ldir
        xor a
        ld (de),a
        jr nst_rec
nst_join:
        ld hl,s_ip
        ld de,sbuf
        call API_STRCPY
        ld hl,v_sip
        call API_STRCPY
        ld hl,s_link
        call API_STRCPY
        ld hl,v_slink
        call API_STRCPY
        ld hl,s_ntp
        call API_STRCPY
        ld hl,v_sntp
        jp API_STRCPY

        include "form.inc"
        include "ini.inc"

form:
        defw s_title
        defb NFIELDS, 0
        defw fields
fields:                         ; the first 5 are IP addresses (checked), the text fields, DHCP last
        defb FK_IP, 15
        defw l_ip, v_ip, 0, k_ip
        defb FK_IP, 15
        defw l_mask, v_mask, 0, k_mask
        defb FK_IP, 15
        defw l_gw, v_gw, 0, k_gw
        defb FK_IP, 15
        defw l_dns, v_dns, 0, k_dns
        defb FK_IP, 15
        defw l_dns2, v_dns2, 0, k_dns2
        defb FK_TEXT, 17
        defw l_mac, v_mac, 0, k_mac
        defb FK_TEXT, 15
        defw l_ftpn, v_ftpn, 0, k_ftpn
        defb FK_TEXT, 15
        defw l_ftpp, v_ftpp, 0, k_ftpp
        defb FK_TEXT, 40
        defw l_tz, v_tz, 0, k_tz
        defb FK_TEXT, 39
        defw l_ntps, v_ntps, 0, k_ntps
        defb FK_TEXT, 39
        defw l_relay, v_relay, 0, k_relay
        defb FK_CHECK, 0
        defw l_dhcp, v_dhcp, 0, k_dhcp

secs:
        defb 'NETWORK', 0, 0
s_path:
        defb '/unicard/network.cfg', 0
s_title:
        defb 'Network and FTP (network.cfg)', 0
s_title2:
        defb 'Network and FTP: ', 0
s_status:
        defb 'STATUS', 0
s_ip:
        defb 'IP ', 0
s_link:
        defb ', link ', 0
s_ntp:
        defb ', NTP ', 0
s_one:
        defb '1', 0
s_zero:
        defb '0', 0
s_empty:
        defb 0
l_ip:
        defb 'IP address', 0
l_mask:
        defb 'Network mask', 0
l_gw:
        defb 'Gateway', 0
l_dns:
        defb 'DNS server', 0
l_dns2:
        defb 'DNS server 2', 0
l_mac:
        defb 'MAC address', 0
l_ftpn:
        defb 'FTP user', 0
l_ftpp:
        defb 'FTP password', 0
l_tz:
        defb 'Time zone (POSIX TZ)', 0
l_ntps:
        defb 'NTP server', 0
l_relay:
        defb 'Game relay (NET)', 0
l_dhcp:
        defb 'Address from DHCP', 0
k_ip:
        defb 'IPADDR', 0
k_mask:
        defb 'NETMASK', 0
k_gw:
        defb 'GATEWAY', 0
k_dns:
        defb 'DNSADDR', 0
k_dns2:
        defb 'DNSADDR2', 0
k_mac:
        defb 'HWADDR', 0
k_ftpn:
        defb 'FTP_NAME', 0
k_ftpp:
        defb 'FTP_PASSWORD', 0
k_tz:
        defb 'TIMEZONE', 0
k_ntps:
        defb 'NTP_SERVER', 0
k_relay:
        defb 'NETRELAY', 0
k_dhcp:
        defb 'DHCP', 0
k_link:
        defb 'LINK', 0
k_ntpst:
        defb 'NTP', 0
s_saved:
        defb 'Saved to /unicard/network.cfg.', 0Dh
        defb 'Switch the card off and on to use it.', 0
s_applied:
        defb 'Saved, the card uses it now.', 0Dh, 0
s_bad_ip:
        defb 'An address is not right (a.b.c.d, 0-255).', 0
s_big:
        defb 'network.cfg is too big to edit here.', 0
s_err:
        defb 'Cannot write /unicard/network.cfg.', 0
s_err2:
        defb 'The card refused the setting.', 0

rev2:       defb 0
vals:                           ; the values (orig keeps them as loaded, the same layout)
v_ip:       defs 16
v_mask:     defs 16
v_gw:       defs 16
v_dns:      defs 16
v_dns2:     defs 16
v_mac:      defs 18
v_ftpn:     defs 16
v_ftpp:     defs 16
v_tz:       defs 41
v_ntps:     defs 40
v_relay:    defs 40
v_dhcp:     defb 0
vals_end:
orig:       defs vals_end-vals-1
o_dhcp:     defb 0
v_raw:      defs 4
v_sip:      defs 16
v_slink:    defs 16
v_sntp:     defs 16
sbuf:       defs 80
tbuf:       defs 112
rec:        defs REC

mod_end:
