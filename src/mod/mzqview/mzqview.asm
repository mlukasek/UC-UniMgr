; Module MZQVIEW: the files in an MZQ image of a quick disk (Q in the browser, Disk menu): name, type, size, load
; and exec address of every file, as the Unicard and mz800emu write MZQ.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; MZQ: 8 bytes 00 16 16 A5, the number of blocks, "CRC"; then the blocks: 00 16 16 A5, the sign (00h a header of
; 64 bytes: type, name 17, 2 unused, size, load, exec, comment; 05h the body), the size (2 bytes), the data and
; 3 bytes of CRC. A file is a header block and its body block.

        include "umx.inc"

IV_LINES    equ 6000h           ; imgview.inc: the lines (00h-ended) up to IV_LINES_END,
IV_LINES_END equ 7700h
IV_IDX      equ 7700h           ; their starts (IV_MAX words), IV_SCRATCH 256 bytes
IV_MAX      equ 320
IV_SCRATCH  equ 7F00h

HDR         equ 7E00h           ; a block header, a file header (64 bytes)

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_VIEW, MENU_NONE, 0, 0     ; (a viewer: V, F3)
        defw mod_end-MOD_BASE
        defw mq_run, mq_run
        defw 0
        defb 'QD image contents'
        defs MOD_BASE+MH_EXTS-$
        defb 'MZQ', 0, 0, 0, 0, 0, 0, 0, 0, 0
        defs MOD_BASE+MH_LEN-$

; ---- mq_run: HL = full path, A = type, B = flags ----
mq_run:
        bit 0,b
        jr z,mq_file
        ld hl,s_nofile
        jp API_MSG
mq_file:
        ld (path),hl
        call iv_lines_init
        ld hl,(path)
        call iv_open
        ld hl,s_err
        jp c,API_MSG
        ld hl,HDR               ; the image header
        ld bc,8
        call iv_read
        ld hl,HDR
        call mq_sync
        jr z,mq_image
        call API_FCLOSE
        ld hl,s_notmzq
        jp API_MSG
mq_image:
        ld a,(HDR+4)
        ld (blocks),a
        xor a
        ld (files),a
        ld hl,0
        ld (bytes),hl
        ld hl,s_head
        call ln_text
mq_block:
        ld a,(blocks)
        or a
        jr z,mq_done
        dec a
        ld (blocks),a
        ld hl,HDR               ; sync, sign, size
        ld bc,7
        call iv_read
        ld hl,HDR
        call mq_sync
        jr nz,mq_broken
        ld hl,(HDR+5)
        ld (bsize),hl
        ld a,(HDR+4)
        or a
        jr nz,mq_skip           ; a body (05h) or another block
        ld de,64
        or a
        sbc hl,de
        jr nz,mq_skip
        ld hl,HDR+8             ; the file header (after the 7 bytes), its CRC
        ld bc,64+3
        call iv_read
        call mq_line
        jr mq_block
mq_skip:
        ld hl,(iv_pos)          ; past the data and the CRC
        ld (iv_tgt),hl
        ld hl,(iv_pos+2)
        ld (iv_tgt+2),hl
        ld de,(bsize)
        call iv_add_tgt
        ld de,3
        call iv_add_tgt
        call iv_goto
        jr nc,mq_block
mq_broken:
        ld hl,s_broken
        call ln_text
mq_done:
        call API_FCLOSE
        call ln_new             ; "N files, M bytes"
        call ln_end
        call ln_new
        ld a,(files)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_files
        call API_STRCPY
        ld hl,(bytes)
        call API_DEC16
        ld hl,s_bytes
        call API_STRCPY
        call ln_end
        ld de,title             ; "QD image PATH"
        ld hl,s_title
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 60
        jr c,mq_tpath
        ld c,a
        ld b,0
        add hl,bc
mq_tpath:
        call API_STRCPY
        ld hl,title
        jp pg_show

; mq_line: "  1 OBJ  NAME              12345   1200  1200" from the file header at HDR+8
mq_line:
        call ln_new
        ld a,(files)
        inc a
        ld (files),a
        ld l,a
        ld h,0
        call ln_num3
        ld a,4
        call ln_col
        ld a,(HDR+8)            ; type
        call ln_type
        ld a,9
        call ln_col
        ld hl,HDR+9             ; the name (Sharp ASCII)
        ld b,17
        call ln_sharp
        ld a,27
        call ln_col
        ld hl,(HDR+8+20)        ; size
        push hl
        ld bc,(bytes)
        add hl,bc
        ld (bytes),hl
        pop hl
        call API_DEC16
        ld a,35
        call ln_col
        ld hl,(HDR+8+22)        ; load
        call ln_hex4
        ld a,41
        call ln_col
        ld hl,(HDR+8+24)        ; exec
        call ln_hex4
        jp ln_end

; mq_sync: Z = the 4 bytes at HL are 00 16 16 A5
mq_sync:
        ld de,s_sync
        ld b,4
ms_loop:
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz ms_loop
        ret

        include "imgview.inc"
        include "viewer.inc"

s_sync:
        defb 00h, 16h, 16h, 0A5h
s_head:
        defb '  # Type Name              Size    Load  Exec', 0
s_files:
        defb ' files, ', 0
s_bytes:
        defb ' bytes', 0
s_title:
        defb 'QD image ', 0
s_broken:
        defb ' (the image ends here: a block without its 00 16 16 A5)', 0
s_nofile:
        defb 'Select an MZQ file.', 0
s_err:
        defb 'Cannot read the file.', 0
s_notmzq:
        defb 'Not an MZQ image (no 00 16 16 A5 at the start).', 0

path:       defw 0
blocks:     defb 0
files:      defb 0
bytes:      defw 0
bsize:      defw 0
title:      defs 80

mod_end:
