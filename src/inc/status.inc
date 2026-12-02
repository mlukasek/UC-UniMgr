; GETCONFIG STATUS of a card with the UC API rev 2 (docs/api.md, 92h): one value of the card's state by its key.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; st_rev2: Z = 0 when the card has the UC API rev 2 (CAP_REV2 in the core information block)
st_rev2:
        call API_INFO
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ret

; st_value: the value of the key HL (upper case, 00h-ended) to DE: at most 15 characters and 00h; "" when the
; key is missing or GETCONFIG fails. The whole record stream is read (80 B each: key 16, value 64)
st_value:
        ld (st_key),hl
        ld (st_dst),de
        xor a
        ld (de),a
        ld a,UC_GETCONFIG
        out (UC_CMD),a
        ld hl,st_status
        call API_UC_SENDSTR
        call API_UC_STATUS
        rlca
        ret c
stv_rec:
        call API_UC_STATUS
        and 04h                 ; status bit 2: a record is there
        ret z
        ld hl,st_rec
        ld bc,80
        call API_FREAD
        ld hl,st_rec
        ld de,(st_key)
stv_cmp:
        ld a,(de)
        cp (hl)
        jr nz,stv_rec
        inc hl
        inc de
        or a
        jr nz,stv_cmp
        ld hl,st_rec+16
        ld de,(st_dst)
        ld bc,15
        ldir
        xor a
        ld (de),a
        jr stv_rec

st_status:  defb 'STATUS', 0
st_key:     defw 0
st_dst:     defw 0
st_rec:     defs 80
