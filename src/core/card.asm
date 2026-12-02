; Unicard repository: low level access and card detection (docs/api.md).
;
; Every port access holds the Z80 in WAIT until the card is done (mk3b, UniPi), so no busy polling is needed
; except for the background operations of the extensions (status bit 6). The status pointer is reset by STSR
; before every status read: a fast-path file read on the mk3b does not reset it (docs/api.md, Q3).

CAP_INFO    equ 0001h   ; INFO 95h answered (extension rev >= 1)
CAP_REV2    equ 0002h   ; UC API rev 2: INFO revision >= 2 (fixed SEEK, LFN in READDIR, eject OK ...)
CAP_NET     equ 0004h   ; NET A0h-A9h
CAP_WIFI    equ 0008h   ; Wi-Fi (MZPico, UniPi)
CAP_MZPICO  equ 0010h   ; MZPico (REVD subtype 'M')
CAP_CLOUD   equ 0020h   ; the volume cloud: (INFO [3] bit 0 like MZPico, or the UC flag 80h in [8])
CAP_FTP     equ 0080h   ; the volume ftp: (the UC flag 0200h, mk3b fw 0.38): "ftp:" in the root when LISTVOL lists it
CAP_RKEY    equ 0040h   ; remote keys RKEY 9Ch (the UC flag 0100h, mk3b fw 0.37): kbd_poll asks the card

; ---- uc_status4: STSR, then the 4 status bytes into uc_sts. Out: A = status byte 0. Keeps BC, DE, HL ----
uc_status4:
        push hl
        push bc
        ld a,UC_STSR
        out (UC_CMD),a
        ld hl,uc_sts
        ld bc,4*256+UC_CMD
        inir
        pop bc
        pop hl
        ld a,(uc_sts)
        ret
