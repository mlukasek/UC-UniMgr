; Module PROG: the records of a program file (MZF, M12: one record; MZT: a tape, records one after another), each a
; 128-byte header (type, name, size, load and exec address) and its body. V or F3 (the module view hands the file
; over), CR on an MZT in the browser (VA_OPEN: one record is run as before, more give the list). The list: a bar on
; the records, CR runs the chosen one (API_RUN_AT: from its offset in the file), TAB the file as text. A tape speed
; record of UniCMT (type 00h, "CMTSPEED") and an empty body are not run; the file ending inside a body cuts it short.
; An MZF or M12 with one record shows its information instead (the author 2026-12-02: "MZT ať zobrazuje seznam
; vložených souborů, ale MZF ať zobrazí informace o daném souboru", as the module mzfinfo did before 2026-11-25):
; the file, the Sharp name, the type, the size, the load, end and exec addresses and the header in hex; CR runs it.
; V on a record of the list shows the same in a window over the list (the author 2026-12-02: "dá se nějak prohlédnout
; soubor z MZT seznamu?"), CR in it runs the record, ESC back to the list.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

IV_LINES    equ 6000h           ; imgview.inc: the lines (00h-ended) up to IV_LINES_END,
IV_LINES_END equ 7700h
IV_IDX      equ 7700h           ; their starts (IV_MAX words: 7700h-797Fh), IV_SCRATCH 256 bytes
IV_MAX      equ 320
IV_SCRATCH  equ 7F00h
REC         equ 7980h           ; the records: offset (4 bytes), kind (REC_MAX x 5 bytes)
REC_MAX     equ 100
HDR         equ 7E80h           ; a record header (128 bytes)
NAME_COL    equ 9               ; the name in a line (for the question)

K_RUN       equ 0               ; the kinds of a record
K_SPEED     equ 1
K_EMPTY     equ 2
K_CUT       equ 3

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_VIEW, MENU_NONE, 0, 0     ; (a viewer: V, F3; CR on an MZT)
        defw mod_end-MOD_BASE
        defw pr_run, pr_run
        defw 0
        defb 'Program file'
        defs MOD_BASE+MH_EXTS-$
        defb 'MZF', 'MZT', 'M12', 0, 0, 0
        defs MOD_BASE+MH_LEN-$

; ---- pr_run: HL = full path, A = type, B = flags ----
pr_run:
        bit 0,b
        jr z,pr_file
        ld hl,s_nofile
        jp API_MSG
pr_file:
        ld (path),hl
        call vw_arg
        ld (arg),a
        call iv_lines_init
        ld hl,(path)
        call iv_open
        ld hl,s_err
        jp c,API_MSG
        ld hl,fsize
        call API_FSIZE
        xor a
        ld (nrec),a
        ld (nrun),a
        ld (cut),a
        ld hl,s_head
        call ln_text
pr_rec:                         ; cur = iv_pos: the next record, if a header still fits
        ld hl,iv_pos
        ld de,cur
        ld bc,4
        ldir
        ld hl,fsize             ; the rest of the file
        ld de,cur
        call sub32
        jp c,pr_done
        ld hl,(tmp32+1)
        ld a,(tmp32+3)
        or h
        or l
        jr nz,pr_hdr
        ld a,(tmp32)
        cp 128
        jp c,pr_done            ; (a rest under 128 bytes: padding)
pr_hdr:
        ld a,(nrec)
        cp REC_MAX
        jp nc,pr_more
        ld hl,HDR
        ld bc,128
        call iv_read
        call rec_ptr            ; the record: its offset, its kind
        ex de,hl
        ld hl,cur
        ld bc,4
        ldir
        call pr_kind            ; A = the kind; iv_tgt = the record's end
        ld (de),a
        or a
        jr nz,pr_line
        ld hl,nrun
        inc (hl)
        ld a,(nrec)
        ld (lastrun),a
        xor a                   ; (K_RUN for the line)
pr_line:
        call pr_text
        ld hl,nrec
        inc (hl)
        ld a,(cut)
        or a
        jr nz,pr_done
        call iv_goto            ; past the body
        jr nc,pr_rec
        ld a,1                  ; (a read error: the end)
        ld (cut),a
        jr pr_done
pr_more:
        ld hl,s_more
        call ln_text
pr_done:
        call API_FCLOSE
        ld a,(nrec)
        or a
        jr nz,pr_some
        ld hl,s_none
        jp API_MSG
pr_some:
        ld a,(arg)              ; CR in the browser on one record that runs: the question at once, as before
        cp VA_OPEN
        jr nz,pr_list
        ld a,(nrec)
        dec a
        jr nz,pr_list
        ld a,(nrun)
        or a
        jr z,pr_list
        ld a,1                  ; (the file's name in the question, as the core asks)
        ld (qfile),a
        xor a
        jp pr_ask
pr_list:
        ld a,(nrec)             ; an MZF or M12 with one record: its information; an MZT: the list
        dec a
        jr nz,pr_list2
        call is_mzt
        jp nz,pr_info
pr_list2:
        ld hl,pr_key            ; V on a record: its information
        ld (pg_mkey),hl
        ld hl,s_lkeys
        ld (pg_keys),hl
        call ln_new             ; "N records, M runnable"
        call ln_end
        call ln_new
        ld a,(nrec)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_recs
        call API_STRCPY
        ld a,(nrun)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_runs
        call API_STRCPY
        call ln_end
        ld a,(cut)
        or a
        jr z,pr_title
        ld hl,s_cutend
        call ln_text
pr_title:
        ld de,title             ; "Program file PATH"
        ld hl,s_title
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 60
        jr c,pr_tpath
        ld c,a
        ld b,0
        add hl,bc
pr_tpath:
        call API_STRCPY
        ld hl,pr_cr             ; the bar on the records, CR runs one
        ld (pg_cr),hl
        ld hl,1
        ld (pg_sfirst),hl
        ld a,(nrec)
        ld l,a
        ld h,0
        ld (pg_slast),hl
        ld hl,title
        jp pg_show

; pr_info: the information page of the one record (record 0, its header in HDR); the bar on the name line (line 1:
; CR runs the record as in the list, the name at NAME_COL for the question)
pr_info:
        call iv_lines_init
        xor a
        ld (imode),a
        ld (irec),a
        call pi_build
        ld hl,s_keys
        ld (pg_keys),hl
        jp pr_title

; pi_build: the information of the record irec (its header in HDR) as the lines of the pager (imode 0) or as the text
; of a window from DE (imode 1: the lines end with 0Dh, the last with 00h)
pi_build:
        call il_new
        ld a,(imode)
        or a
        jr nz,pi_recl
        ld hl,s_i_file          ; File:    PATH (at most 70 characters: its end)
        call API_STRCPY
        ld hl,(path)
        call API_STRLEN
        ld a,b
        sub 70
        jr c,pi_path
        ld c,a
        ld b,0
        add hl,bc
pi_path:
        call API_STRCPY
        jr pi_l1
pi_recl:                        ; (the window) Record:  2 of 3, offset 0001B3h
        ld hl,s_i_rec
        call API_STRCPY
        ld a,(irec)
        ld l,a
        ld h,0
        inc hl
        call API_DEC16
        ld hl,s_i_of
        call API_STRCPY
        ld a,(nrec)
        ld l,a
        ld h,0
        call API_DEC16
        ld hl,s_i_off
        call API_STRCPY
        ld a,(irec)
        call rec_ptr_a          ; its offset: 6 hex digits
        inc hl
        inc hl
        ld a,(hl)
        call API_HEX2
        dec hl
        ld a,(hl)
        call API_HEX2
        dec hl
        ld a,(hl)
        call API_HEX2
        ld a,'h'
        ld (de),a
        inc de
pi_l1:
        call il_end
        call il_new             ; Name:    the Sharp name
        ld hl,s_i_name
        call API_STRCPY
        ld hl,HDR+1
        ld b,17
        call ln_sharp
        call il_end
        call il_new             ; Type:    01h OBJ
        ld hl,s_i_type
        call API_STRCPY
        ld a,(HDR)
        call API_HEX2
        ld hl,s_i_hsp
        call API_STRCPY
        ld a,(HDR)
        call ln_type
        call il_end
        call il_new             ; Size:    12345 bytes (3039h)
        ld hl,s_i_size
        call API_STRCPY
        ld hl,(HDR+12h)
        call API_DEC16
        ld hl,s_i_bytes
        call API_STRCPY
        ld hl,(HDR+12h)
        call ln_hex4
        ld hl,s_i_hclose
        call API_STRCPY
        call il_end
        call il_new             ; Load:    1200h   End: 4238h   Exec: 1200h
        ld hl,s_i_load
        call API_STRCPY
        ld hl,(HDR+14h)
        call ln_hex4
        ld hl,s_i_end
        call API_STRCPY
        ld hl,(HDR+14h)
        ld bc,(HDR+12h)
        add hl,bc
        dec hl
        call ln_hex4
        ld hl,s_i_exec
        call API_STRCPY
        ld hl,(HDR+16h)
        call ln_hex4
        ld a,'h'
        ld (de),a
        inc de
        call il_end
        ld a,(irec)             ; not a program: why
        call rec_ptr_a
        ld bc,4
        add hl,bc
        ld a,(hl)
        or a
        jr z,pi_hdr
        ld hl,s_k_speed_m
        dec a
        jr z,pi_note
        ld hl,s_k_empty_m
        dec a
        jr z,pi_note
        ld hl,s_k_cut_m
pi_note:
        call il_text
pi_hdr:
        ld hl,s_i_blank
        call il_text
        ld hl,s_i_header
        call il_text
        ld hl,HDR               ; 8 lines of 16 bytes: the offset, the bytes, the characters (Sharp ASCII)
        ld c,0
pi_line:
        push hl
        push bc
        call il_new
        pop bc
        pop hl
        ld a,c
        call API_HEX2
        ld a,':'
        ld (de),a
        inc de
        push hl
        ld b,16
pi_hex:
        ld a,' '
        ld (de),a
        inc de
        ld a,(hl)
        call API_HEX2
        inc hl
        djnz pi_hex
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        pop hl
        ld b,16
pi_chr:
        ld a,(hl)
        call iv_sharp
        ld (de),a
        inc de
        inc hl
        djnz pi_chr
        push hl
        push bc
        call il_end
        pop bc
        pop hl
        ld a,c
        add a,16
        ld c,a
        cp 128
        jr c,pi_line
        ld a,(imode)
        or a
        ret z
        dec de                  ; (the window's text: the last line ends with 00h)
        xor a
        ld (de),a
        ret

; il_new, il_end, il_text: as ln_new, ln_end, ln_text for the pager's lines (imode 0), else the window's text in DE
il_new:
        ld a,(imode)
        or a
        jp z,ln_new
        ret
il_end:
        ld a,(imode)
        or a
        jp z,ln_end
        ld a,0Dh
        ld (de),a
        inc de
        ret
il_text:
        push hl
        call il_new
        pop hl
        call API_STRCPY
        jr il_end

; ---- pr_key: another key in the list (A; HL = the bar's line, the record HL - 1): V shows the information of the
;      record in a window over the list (its header read again), CR in it runs the record, ESC closes it ----
pr_key:
        or 20h
        cp 'v'
        ret nz
        dec hl
        ld a,l
        ld (irec),a
        call rec_ptr_a          ; its offset
        ld de,iv_tgt
        ld bc,4
        ldir
        ld hl,(path)
        call iv_open
        jr c,pv_err
        call iv_goto
        jr c,pv_errc
        ld hl,HDR
        ld bc,128
        call iv_read
        call API_FCLOSE
        ld a,1
        ld (imode),a
        ld de,DTEXT
        call pi_build
        ld hl,DTEXT
        ld de,s_dkeys
        call API_DLG_OPEN
pv_wait:
        call API_GETKEY
        jr c,pv_wait
        cp 1Bh
        jp z,API_WIN_CLOSE
        cp 0Dh
        jr nz,pv_wait
        call API_WIN_CLOSE
        ld a,(irec)
        jp pr_cr_rec            ; (as CR in the list)
pv_errc:
        call API_FCLOSE
pv_err:
        ld hl,s_err
        jp API_MSG

; is_mzt: Z when the path ends with .MZT (any case)
is_mzt:
        ld hl,(path)
        call API_STRLEN
        ld a,b
        cp 4
        jr c,im_no
        sub 4
        ld e,a
        ld d,0
        add hl,de
        ld de,s_mzt
        ld b,4
im_cmp:
        ld a,(hl)
        cp 'a'
        jr c,im_up
        cp 'z'+1
        jr nc,im_up
        sub 20h
im_up:
        ex de,hl
        cp (hl)
        ex de,hl
        ret nz
        inc hl
        inc de
        djnz im_cmp
        ret
im_no:
        or 1
        ret

; pr_kind: the kind of the record in HDR at cur (K_*), iv_tgt = its end (cur + 128 + size); a body past the end of
; the file: K_CUT and cut = 1. Keeps DE
pr_kind:
        push de
        ld hl,cur
        ld de,iv_tgt
        ld bc,4
        ldir
        ld de,128
        call iv_add_tgt
        ld de,(HDR+12h)
        call iv_add_tgt
        ld hl,fsize             ; past the end?
        ld de,iv_tgt
        call sub32
        pop de
        jr nc,pk_in
        ld a,1
        ld (cut),a
        ld a,K_CUT
        ret
pk_in:
        ld a,(HDR)              ; UniCMT's tape speed: type 00h, "CMTSPEED"
        or a
        jr nz,pk_size
        push de
        ld hl,HDR+1
        ld de,s_speed
        ld b,8
pk_cmp:
        ld a,(de)
        cp (hl)
        jr nz,pk_nospeed
        inc hl
        inc de
        djnz pk_cmp
        pop de
        ld a,K_SPEED
        ret
pk_nospeed:
        pop de
pk_size:
        ld hl,(HDR+12h)
        ld a,h
        or l
        ld a,K_EMPTY
        ret z
        xor a                   ; K_RUN
        ret

; pr_text: the line of the record (its kind in A): "  1 OBJ  NAME              12345   1200  1200  001DCB  note"
pr_text:
        push af
        call ln_new
        ld a,(nrec)
        ld l,a
        ld h,0
        inc hl
        call ln_num3
        ld a,4
        call ln_col
        ld a,(HDR)
        call ln_type
        ld a,NAME_COL
        call ln_col
        ld hl,HDR+1
        ld b,17
        call ln_sharp
        ld a,27
        call ln_col
        ld hl,(HDR+12h)
        call API_DEC16
        ld a,35
        call ln_col
        ld hl,(HDR+14h)
        call ln_hex4
        ld a,41
        call ln_col
        ld hl,(HDR+16h)
        call ln_hex4
        ld a,47
        call ln_col
        ld a,(cur+2)            ; the offset: 6 hex digits
        call API_HEX2
        ld hl,(cur)
        call ln_hex4
        pop af
        or a
        jr z,pt_end
        push af
        ld a,55
        call ln_col
        pop af
        ld hl,s_k_speed
        dec a
        jr z,pt_note
        ld hl,s_k_empty
        dec a
        jr z,pt_note
        ld hl,s_k_cut
pt_note:
        call API_STRCPY
pt_end:
        jp ln_end

; ---- pr_cr: CR on the line HL (the record HL - 1): run it ----
pr_cr:
        dec hl
        ld a,l
pr_cr_rec:                      ; (A = the record: CR in the window of its information)
        push af
        call rec_ptr_a
        ld de,4
        add hl,de
        ld a,(hl)               ; its kind
        pop bc
        or a
        ld c,b
        jr z,pc_run
        ld hl,s_k_speed_m
        dec a
        jp z,API_MSG
        ld hl,s_k_empty_m
        dec a
        jp z,API_MSG
        ld hl,s_k_cut_m
        jp API_MSG
pc_run:
        ld a,c

; ---- pr_ask: "Run NAME?" Y / N (J: the Japanese characters when /unicard/umgr/fonts/japan.cgf exists) for the record
;      A, then API_RUN_AT (back only after an error) ----
pr_ask:
        ld (sel),a
        ld de,qbuf              ; "Run NAME?": the name from the record's line
        ld hl,s_run
        call API_STRCPY
        ld a,(qfile)
        or a
        jr z,pa_rec
        ld hl,(path)            ; the file's name: after the last '/'
        push de
        ld d,h
        ld e,l
pa_last:
        ld a,(hl)
        inc hl
        or a
        jr z,pa_lastend
        cp '/'
        jr nz,pa_last
        ld d,h
        ld e,l
        jr pa_last
pa_lastend:
        ex de,hl
        pop de
        ld b,40
        jr pa_name
pa_rec:
        ld a,(sel)
        inc a
        ld l,a
        ld h,0
        add hl,hl
        ld bc,IV_IDX
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld bc,NAME_COL
        add hl,bc
        ld b,17
pa_name:
        ld a,(hl)
        or a
        jr z,pa_trim
        ld (de),a
        inc hl
        inc de
        djnz pa_name
pa_trim:
        dec de                  ; the spaces after the name off
        ld a,(de)
        cp ' '
        jr z,pa_trim
        inc de
        ld a,'?'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld (jfont),a
        ld hl,s_jfont           ; the Japanese font there?
        ld a,FA_READ
        call API_FOPEN
        jr c,pa_nofont
        call API_FCLOSE
        ld a,1
        ld (jfont),a
        jr pa_dlg
pa_nofont:
        ld a,UC_STORNO          ; (the error cleared)
        out (UC_CMD),a
pa_dlg:
        ld hl,qbuf
        ld de,s_yn
        ld a,(jfont)
        or a
        jr z,pa_open
        ld de,s_ynj
pa_open:
        call API_DLG_OPEN
        call API_CHOOSE         ; (Yes marked: the arrows, CR, a joystick; J only with its button)
        cp 'Y'
        jr z,pa_yes
        cp 'J'
        jr nz,pa_no
        ld a,2
        jr pa_go
pa_no:
        jp API_WIN_CLOSE
pa_yes:
        xor a
pa_go:
        push af
        call API_WIN_CLOSE
        ld a,(sel)
        call rec_ptr_a
        ex de,hl                ; DE = its offset
        pop af
        ld hl,(path)
        jp API_RUN_AT           ; (back only after an error, shown)

; rec_ptr: HL = the record nrec in REC (rec_ptr_a: the record A). Keeps DE
rec_ptr:
        ld a,(nrec)
rec_ptr_a:
        ld l,a
        ld h,0
        ld c,l
        ld b,h
        add hl,hl
        add hl,hl
        add hl,bc               ; x 5
        ld bc,REC
        add hl,bc
        ret

; sub32: tmp32 = (HL) - (DE), 32 bits. Out: CF = 1 negative
sub32:
        ld bc,tmp32
        push bc
        pop ix
        ld b,4
        or a
s32_loop:
        ld a,(de)
        ld c,a
        ld a,(hl)
        sbc a,c
        ld (ix+0),a
        inc hl
        inc de
        inc ix
        djnz s32_loop
        ret

        include "imgview.inc"
        include "viewer.inc"

s_head:
        defb '  # Type Name              Size    Load  Exec  Offset', 0
s_recs:
        defb ' records, ', 0
s_runs:
        defb ' to run', 0
s_more:
        defb ' (more records not listed)', 0
s_cutend:
        defb ' (the file ends inside the last record)', 0
s_speed:
        defb 'CMTSPEED'
s_k_speed:
        defb 'tape speed', 0
s_k_empty:
        defb 'empty', 0
s_k_cut:
        defb 'cut short', 0
s_k_speed_m:
        defb 'A tape speed record of UniCMT, not a program.', 0
s_k_empty_m:
        defb 'The record is empty (size 0).', 0
s_k_cut_m:
        defb 'The file ends inside this record.', 0
s_title:
        defb 'Program file ', 0
s_mzt:
        defb '.MZT'
s_i_file:
        defb 'File:    ', 0
s_i_name:
        defb 'Name:    ', 0             ; (the name at NAME_COL: the question takes it from there)
s_i_type:
        defb 'Type:    ', 0
s_i_hsp:
        defb 'h ', 0
s_i_size:
        defb 'Size:    ', 0
s_i_bytes:
        defb ' bytes (', 0
s_i_hclose:
        defb 'h)', 0
s_i_load:
        defb 'Load:    ', 0
s_i_end:
        defb 'h   End: ', 0
s_i_exec:
        defb 'h   Exec: ', 0
s_i_blank:
        defb 0
s_i_header:
        defb 'The header (128 bytes):', 0
s_i_rec:
        defb 'Record:  ', 0
s_i_of:
        defb ' of ', 0
s_i_off:
        defb ', offset ', 0
s_keys:
        defb '    CR run    TAB text    ESC back', 0
s_lkeys:
        defb '    CR run    V info    TAB text    ESC back', 0
s_dkeys:
        defb 'CR run    ESC back', 0
s_run:
        defb 'Run ', 0
s_yn:
        defb '[Y]es   [N]o', 0
s_ynj:
        defb '[Y]es   [N]o   [J]apanese characters', 0
s_jfont:
        defb '/unicard/umgr/fonts/japan.cgf', 0
s_nofile:
        defb 'Select a program file.', 0
s_err:
        defb 'Cannot read the file.', 0
s_none:
        defb 'No program in the file (shorter than a header).', 0

path:       defw 0
arg:        defb 0
fsize:      defs 4
cur:        defs 4
tmp32:      defs 4
nrec:       defb 0
nrun:       defb 0
lastrun:    defb 0
cut:        defb 0
sel:        defb 0
jfont:      defb 0
qfile:      defb 0              ; 1 = the file's name in the question (CR in the browser on one record)
imode:      defb 0              ; the information: 0 the page (an MZF), 1 a window over the list (V)
irec:       defb 0              ; its record
title:      defs 80
qbuf:       defs 64

mod_end:
DTEXT       equ mod_end         ; the window's text (about 1.2 KB, after the module: not in its file; defined after
                                ; mod_end: pasmo's forward references go one level only)
