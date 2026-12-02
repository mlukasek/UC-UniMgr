; Module FTPCFG: the FTP servers of the volume ftp: in /unicard/ftp.cfg (P in the browser, Setup menu): a list
; of them, CR edits one, INST (F7) adds one, F8 (SHIFT+INST) deletes one after a question (not DEL: on the MZ-800
; it is the backspace, the author does not want DEL to delete); every change is written to the file at once.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; ftp.cfg as the mk3b firmware 0.38 reads it (..\unicard-mk3b\src\emu_FTPC.c, cfg_scan): a section [name] is a
; server (the name at most 16 characters, no '/'), its keys HOST, PORT (21 when missing), USER (anonymous when
; missing), PASS; names and keys in any case, the values trimmed, '#' and ';' start a comment line. The file is
; written anew: the lines before the first section stay as they are, then the servers (comments and other keys
; inside the sections are not kept). MF_DIRAREA: the core reads the directory again afterwards, so that "ftp:"
; in the root and the servers in ftp:/ show the change.

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_DIRAREA, MENU_SETUP, 'P', 0
        defw mod_end-MOD_BASE
        defw ft_run, 0
        defw CAP_FTP            ; (a card without the volume ftp: does not list the module)
        defb 'FTP servers'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

BUF         equ 6000h           ; the file (the work area), 00h after it
BUF_MAX     equ 1C00h           ; it must be smaller (7 KB)
NMAX        equ 16              ; servers
R_NAME      equ 16              ; the room of the values (characters, as the firmware's buffers less their 00h)
R_HOST      equ 63
R_PORT      equ 5
R_USER      equ 31
R_PASS      equ 31
E_NAME      equ 0               ; a server in the table (E_LEN bytes; the values 00h-ended)
E_HOST      equ E_NAME+R_NAME+1
E_PORT      equ E_HOST+R_HOST+1
E_USER      equ E_PORT+R_PORT+1
E_PASS      equ E_USER+R_USER+1
E_LEN       equ E_PASS+R_PASS+1
LIST_W      equ 72              ; the list window
LW          equ LIST_W-4        ; its line
C_HOST      equ 18              ; columns of the line
C_PORT      equ 50
C_USER      equ 57

ft_run:
        call ft_load
        ret c                   ; (a message was shown)
ftl_open:                       ; the list window for the servers (its height follows their number)
        ld ix,ftl_win
        call ftl_rows
        add a,5
        ld (ix+W_H),a
        ld b,a
        ld a,25
        sub b
        srl a
        ld (ix+W_ROW),a
        ld (ix+W_COL),0+(80-LIST_W)/2   ; (0+: pasmo)
        ld (ix+W_W),LIST_W
        ld hl,s_title
        ld (ix+W_TITLE),l
        ld (ix+W_TITLE+1),h
        ld hl,ftl_draw
        ld (ix+W_DRAW),l
        ld (ix+W_DRAW+1),h
        call API_WIN_OPEN
ftl_key:
        call API_GETKEY
        jr c,ftl_special
        cp 1Bh
        jp z,API_WIN_CLOSE      ; ESC: back to the browser
        cp 0Dh
        jp z,fte_edit
        jr ftl_key
ftl_special:
        cp K_INS
        jp z,fte_new
        cp K_F7
        jp z,fte_new
        cp K_DEL                ; (SHIFT+INST)
        jp z,ftd_del
        cp K_F8
        jp z,ftd_del
        ld c,a
        ld a,(sel)
        ld b,a                  ; B = the old line
        ld a,c
        cp K_UP
        jr nz,ftl_down
        ld a,b
        or a
        jr z,ftl_key
        dec a
        jr ftl_move
ftl_down:
        cp K_DOWN
        jr nz,ftl_key
        ld a,(nsrv)
        or a
        jr z,ftl_key            ; (no servers)
        dec a
        cp b
        jr z,ftl_key
        ld a,b
        inc a
ftl_move:
        push af                 ; the bar off the old line, on the new one
        ld a,b
        call ftl_invert
        pop af
        ld (sel),a
        call ftl_invert
        jr ftl_key

; ftl_rows: A = lines of the list (at least 1: "no servers")
ftl_rows:
        ld a,(nsrv)
        or a
        ret nz
        inc a
        ret

; ftl_invert: the line of the server A inverted
ftl_invert:
        ld ix,ftl_win
        add a,(ix+W_ROW)
        add a,2
        ld d,a
        ld a,(ix+W_COL)
        add a,2
        ld e,a
        ld b,LW
        jp API_INVERT

; ftl_draw: the header, the servers, the keys (IX = the window)
ftl_draw:
        ld de,0
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,s_head
        ld b,LW
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        ld a,(nsrv)
        or a
        jr nz,ftd_lines
        ld de,1*256+0
        call API_WIN_GOTO
        ld hl,s_none
        call API_PUTS
        jr ftd_keys
ftd_lines:
        ld b,0
ftd_line:
        push bc
        ld a,b
        call row_text
        pop bc
        push bc
        ld d,b
        inc d
        ld e,0
        call API_WIN_GOTO
        ld a,(sel)
        cp b
        ld a,A_NORM
        jr nz,ftd_attr
        ld a,A_BAR
ftd_attr:
        call API_ATTR
        ld hl,lbuf
        ld b,LW
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        ld a,(nsrv)
        cp b
        jr nz,ftd_line
ftd_keys:
        call ftl_rows
        add a,2
        ld d,a
        ld e,0
        call API_WIN_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,s_keys
        call API_PUTS
        ld a,A_NORM
        jp API_ATTR

; row_text: lbuf = the line of the server A (name, host, port, user)
row_text:
        call entry
        ld (srvp),hl
        ld hl,lbuf
        ld (hl),' '
        ld de,lbuf+1
        ld bc,LW-1
        ldir
        ld a,E_NAME
        call fld
        ld de,lbuf
        ld b,R_NAME
        call put
        ld a,E_HOST
        call fld
        ld de,lbuf+C_HOST
        ld b,C_PORT-C_HOST-1
        call put
        ld a,E_PORT
        call fld
        ld de,lbuf+C_PORT
        ld b,R_PORT
        call put
        ld a,E_USER
        call fld
        ld a,(hl)
        or a
        jr nz,rw_user
        ld hl,s_anon
rw_user:
        ld de,lbuf+C_USER
        ld b,LW-C_USER
put:                            ; at most B characters of HL to DE (no 00h)
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        djnz put
        ret

; ---- CR: edit the server; INST, F7: a new one ----
fte_edit:
        ld a,(nsrv)
        or a
        jr z,fte_new            ; (no servers: a new one)
        ld a,(sel)
        ld (cur),a
        call entry
        ld de,ed
        ld bc,E_LEN
        ldir
        ld hl,s_ftitle
        jr fte_form
fte_new:
        ld a,(nsrv)
        cp NMAX
        jr c,fte_room
        ld hl,s_full
        call API_MSG
        jp ftl_key
fte_room:
        ld (cur),a              ; at the end
        ld hl,ed
        ld (hl),0
        ld de,ed+1
        ld bc,E_LEN-1
        ldir
        ld hl,s_21
        ld de,ed+E_PORT
        call API_STRCPY
        ld hl,s_ntitle
fte_form:
        ld (form),hl
fte_again:
        ld iy,form
        call form_run
        jp c,ftl_key            ; ESC: nothing changes (the list is still open)
        call check
        jr c,fte_again          ; (the message was shown)
        ld a,(cur)              ; into the table
        call entry
        ex de,hl
        ld hl,ed
        ld bc,E_LEN
        ldir
        ld a,(nsrv)
        ld b,a
        ld a,(cur)
        ld (sel),a
        cp b
        jr nz,fte_save
        inc b                   ; a new one
        ld a,b
        ld (nsrv),a
fte_save:
        call save
        call API_WIN_CLOSE      ; the list anew (its size)
        jp ftl_open

; ---- F8, SHIFT+INST: delete the server (asks) ----
ftd_del:
        ld a,(nsrv)
        or a
        jp z,ftl_key
        ld a,(sel)
        call entry
        push hl
        ld hl,s_delq
        ld de,qbuf
        call API_STRCPY
        pop hl
        call API_STRCPY
        ld hl,s_qend
        call API_STRCPY
        ld hl,qbuf
        call API_YESNO
        jp c,ftl_key
        ld a,(nsrv)                ; the servers after it one place down
        call entry
        push hl                 ; the end of the table
        ld a,(sel)
        inc a
        call entry              ; HL = the next one
        pop de
        ex de,hl
        or a
        sbc hl,de               ; HL = the bytes after the deleted one
        ld b,h
        ld c,l
        ex de,hl                ; HL = the next one
        ld de,0-E_LEN
        push hl
        add hl,de
        ex de,hl                ; DE = the deleted one
        pop hl
        ld a,b
        or c
        jr z,ftd_moved
        ldir
ftd_moved:
        ld hl,nsrv
        dec (hl)
        ld a,(sel)              ; the bar on the next one, or the last one
        cp (hl)
        jr c,ftd_sel
        ld a,(hl)
        or a
        jr z,ftd_sel
        dec a
ftd_sel:
        ld (sel),a
        call save
        call API_WIN_CLOSE
        jp ftl_open

; ---- check: the values of ed. CF = 1 a message was shown ----
check:
        ld hl,ed+E_NAME         ; the name: no spaces at its ends, no '/', '[', ']'
        call rtrim
        ld hl,ed+E_NAME
        ld a,(hl)
        or a
        jr z,ck_name
        cp ' '+1
        jr c,ck_name
ck_nchar:
        ld a,(hl)
        or a
        jr z,ck_unique
        inc hl
        cp '/'
        jr z,ck_name
        cp '['
        jr z,ck_name
        cp ']'
        jr z,ck_name
        jr ck_nchar
ck_unique:                      ; no other server of this name (any case)
        ld b,0
ck_other:
        ld a,(nsrv)
        cp b
        jr z,ck_host
        ld a,(cur)
        cp b
        jr z,ck_next
        push bc
        ld a,b
        call entry
        ld de,ed+E_NAME
        call str_ieq
        pop bc
        jr z,ck_twice
ck_next:
        inc b
        jr ck_other
ck_host:
        ld hl,ed+E_HOST         ; the host: not empty, no spaces
        call rtrim
        ld hl,ed+E_HOST
        ld a,(hl)
        or a
        jr z,ck_hbad
ck_hchar:
        ld a,(hl)
        or a
        jr z,ck_port
        inc hl
        cp ' '+1
        jr nc,ck_hchar
ck_hbad:
        ld hl,s_bad_host
        jr ck_msg
ck_port:
        call port_ok
        jr c,ck_pbad
        ld hl,ed+E_USER
        call rtrim
        ld hl,ed+E_PASS         ; (the firmware trims the values too)
        call rtrim
        or a
        ret
ck_name:
        ld hl,s_bad_name
        jr ck_msg
ck_twice:
        ld hl,s_twice
        jr ck_msg
ck_pbad:
        ld hl,s_bad_port
ck_msg:
        call API_MSG
        scf
        ret

; port_ok: the port of ed 1-65535 (empty: 21). CF = 1 not right
port_ok:
        ld hl,ed+E_PORT
        call rtrim
        ld hl,ed+E_PORT
        ld a,(hl)
        or a
        jr nz,po_num
        ex de,hl
        ld hl,s_21
        call API_STRCPY
        or a
        ret
po_num:
        ld de,0
po_digit:
        ld a,(hl)
        or a
        jr z,po_end
        sub '0'
        jr c,po_bad
        cp 10
        jr nc,po_bad
        push hl                 ; DE = DE * 10 + the digit, CF = over 65535
        ld h,d
        ld l,e
        add hl,hl
        jr c,po_over
        ld b,h
        ld c,l
        add hl,hl
        jr c,po_over
        add hl,hl
        jr c,po_over
        add hl,bc
        jr c,po_over
        ld c,a
        ld b,0
        add hl,bc
        jr c,po_over
        ex de,hl
        pop hl
        inc hl
        jr po_digit
po_end:
        ld a,d
        or e
        ret nz                  ; CF = 0 (OR)
po_bad:
        scf
        ret
po_over:
        pop hl
        scf
        ret

; str_ieq: Z when the strings HL and DE are equal in any case (letters a-z)
str_ieq:
        ld a,(de)
        call upper
        ld c,a
        ld a,(hl)
        call upper
        cp c
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr str_ieq

; upper: A in upper case (letters a-z)
upper:
        cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; rtrim: the spaces (and control characters) at the end of the string HL away
rtrim:
        ld d,h
        ld e,l
rtr_end:
        ld a,(hl)
        or a
        jr z,rtr_back
        inc hl
        jr rtr_end
rtr_back:
        or a
        push hl
        sbc hl,de
        pop hl
        ret z                   ; at the start
        dec hl
        ld a,(hl)
        cp ' '+1
        ret nc
        ld (hl),0
        jr rtr_back

; entry: HL = the server A in the table
entry:
        ld hl,tab
        or a
        ret z
        ld de,E_LEN
        ld b,a
en_loop:
        add hl,de
        djnz en_loop
        ret

; fld: HL = the value A (E_*) of the server srvp. Keeps DE
fld:
        push de
        ld hl,(srvp)
        ld e,a
        ld d,0
        add hl,de
        pop de
        ret

; ---- ft_load: ftp.cfg into the table (a missing file: none). CF = 1 a message was shown ----
ft_load:
        xor a
        ld (nsrv),a
        ld (sel),a
        ld (BUF),a
        ld hl,BUF
        ld (pre_end),hl
        ld hl,s_path
        ld a,FA_READ
        call API_FOPEN
        jr c,ld_none
        ld hl,fsize
        call API_FSIZE
        ld hl,(fsize+2)
        ld a,h
        or l
        jr nz,ld_big
        ld hl,(fsize)
        ld de,BUF_MAX
        or a
        sbc hl,de
        jr nc,ld_big
        ld bc,(fsize)
        ld hl,BUF
        call API_FREAD
        ld (hl),0               ; (HL past the file)
        call API_FCLOSE
        jr parse
ld_big:
        call API_FCLOSE
        ld hl,s_big
ld_msg:
        call API_MSG
        scf
        ret
ld_none:
        ld a,UC_STORNO          ; the error of the missing file away
        out (UC_CMD),a
        or a
        ret

; parse: the servers of the text in BUF (00h-ended) into the table; pre_end = the first section's line
parse:
        xor a
        ld (pre_set),a
        ld hl,0
        ld (srvp),hl
        ld hl,BUF
pa_line:
        ld a,(hl)
        or a
        jr z,pa_done
        ld (lstart),hl
        call skip_sp
        ld a,(hl)
        cp '['
        jr z,pa_sec
        or a
        jr z,pa_done
        cp '#'
        jr z,pa_next
        cp ';'
        jr z,pa_next
        ld de,(srvp)              ; KEY=value in a server's section
        ld a,d
        or e
        jr z,pa_next
        ld ix,keys
pk_loop:
        ld e,(ix+0)
        ld d,(ix+1)
        ld a,d
        or e
        jr z,pa_next            ; another key
        call key_is
        jr z,pk_take
        ld de,4
        add ix,de
        jr pk_loop
pk_take:
        push hl
        ld hl,(srvp)
        ld e,(ix+2)
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        ld b,(ix+3)
        call take
pa_next:                        ; to the next line
        ld a,(hl)
        or a
        jr z,pa_done
        inc hl
        cp 0Ah
        jr z,pa_line
        cp 0Dh
        jr nz,pa_next
        ld a,(hl)
        cp 0Ah
        jr nz,pa_line
        inc hl
        jr pa_line
pa_done:
        ld a,(pre_set)          ; no section: the whole file stays before the servers
        or a
        ret nz                  ; CF = 0 (OR)
        ld (pre_end),hl
        ret
pa_sec:
        ld a,(pre_set)
        or a
        jr nz,ps_set
        inc a
        ld (pre_set),a
        ld de,(lstart)
        ld (pre_end),de
ps_set:
        ld de,0                 ; keys of an unknown section are not taken
        ld (srvp),de
        ld a,(nsrv)
        cp NMAX
        jr nc,ps_full
        push hl
        call entry
        ld (srvp),hl
        ld (hl),0
        ld d,h
        ld e,l
        inc de
        ld bc,E_LEN-1
        ldir
        pop hl
        inc hl                  ; the name up to ']'
        call skip_sp
        ld de,(srvp)
        ld b,R_NAME
ps_char:
        ld a,(hl)
        cp ']'
        jr z,ps_end
        or a
        jr z,ps_bad
        cp 0Dh
        jr z,ps_bad
        cp 0Ah
        jr z,ps_bad
        cp '/'
        jr z,ps_bad
        inc b
        dec b
        jr z,ps_bad             ; too long: the firmware does not take it either
        ld (de),a
        inc hl
        inc de
        dec b
        jr ps_char
ps_end:
        xor a
        ld (de),a
        push hl
        ld hl,(srvp)
        call rtrim
        ld hl,(srvp)
        ld a,(hl)
        pop hl
        or a
        jr z,ps_bad
        ld a,(nsrv)
        inc a
        ld (nsrv),a
        jp pa_next
ps_bad:
        ld de,0
        ld (srvp),de
        jp pa_next
ps_full:
        ld hl,s_many
        jp ld_msg

; skip_sp: HL past spaces and tabs
skip_sp:
        ld a,(hl)
        cp ' '
        jr z,ssp_next
        cp 09h
        ret nz
ssp_next:
        inc hl
        jr skip_sp

; key_is: Z when the text HL is the key DE (upper case, 00h-ended; any case in the text) and '='; then HL is on
;         its value (spaces skipped). NZ: HL stays
key_is:
        push hl
ki_char:
        ld a,(de)
        or a
        jr z,ki_end
        ld c,a
        ld a,(hl)
        call upper
        cp c
        jr nz,ki_no
        inc hl
        inc de
        jr ki_char
ki_end:
        call skip_sp
        ld a,(hl)
        cp '='
        jr nz,ki_no
        inc hl
        call skip_sp
        pop af                  ; (the kept HL away)
        xor a
        ret
ki_no:
        pop hl
        or 1
        ret

; take: the value HL (to the line end) to DE, at most B characters, the spaces at its end away
take:
        push de
tk_char:
        ld a,(hl)
        or a
        jr z,tk_end
        cp 0Dh
        jr z,tk_end
        cp 0Ah
        jr z,tk_end
        inc b
        dec b
        jr z,tk_end
        ld (de),a
        inc de
        inc hl
        dec b
        jr tk_char
tk_end:
        xor a
        ld (de),a
        pop de
        push hl
        ex de,hl
        call rtrim
        pop hl
        ret

; ---- save: ftp.cfg anew (the lines before the first section, the servers). CF = 1 a message was shown ----
save:
        ld hl,s_path
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        jp c,sv_err
        ld hl,(pre_end)
        ld de,BUF
        or a
        sbc hl,de
        ld a,h
        or l
        jr z,sv_comment
        ld b,h
        ld c,l
        ld hl,BUF
        call API_FWRITE
        jr c,sv_close_err
        ld hl,(pre_end)         ; its last line ended?
        dec hl
        ld a,(hl)
        cp 0Ah
        jr z,sv_servers
        cp 0Dh
        jr z,sv_servers
        ld hl,s_crlf
        jr sv_head
sv_comment:
        ld hl,s_comment
sv_head:
        call wr_str
        jr c,sv_close_err
sv_servers:
        xor a
sv_server:
        ld (idx),a
        ld b,a
        ld a,(nsrv)
        cp b
        jr z,sv_close
        ld a,b
        call entry
        ld (srvp),hl
        ld de,obuf              ; [name] HOST PORT USER PASS (USER, PASS only when set), an empty line
        ld a,'['
        ld (de),a
        inc de
        call API_STRCPY
        ld hl,s_rb
        call API_STRCPY
        ld hl,k_host
        ld a,E_HOST
        call kv
        ld hl,k_port
        ld a,E_PORT
        call kv
        ld hl,k_user
        ld a,E_USER
        call kv
        ld hl,k_pass
        ld a,E_PASS
        call kv
        ld hl,s_crlf
        call API_STRCPY
        ex de,hl
        ld de,obuf
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,obuf
        call API_FWRITE
        jr c,sv_close_err
        ld a,(idx)
        inc a
        jr sv_server
sv_close:
        call API_FCLOSE
        ret nc
        jr sv_err
sv_close_err:
        call API_FCLOSE
sv_err:
        ld hl,s_err
        call API_MSG
        scf
        ret

; kv: "KEY=value" CR LF to DE (the key HL, the value A of the server srvp; an empty one is left out). DE past it
kv:
        push hl
        call fld
        ld a,(hl)
        or a
        ex (sp),hl
        jr z,kv_none
        call API_STRCPY
        ld a,'='
        ld (de),a
        inc de
        pop hl
        call API_STRCPY
        ld hl,s_crlf
        jp API_STRCPY
kv_none:
        pop hl
        ret

; wr_str: the string HL (at most 255 characters) into the file. CF = 1 error
wr_str:
        call API_STRLEN
        ld c,b
        ld b,0
        jp API_FWRITE

        include "form.inc"

form:
        defw s_ftitle
        defb 5, 0
        defw fields
fields:
        defb FK_TEXT, R_NAME
        defw l_name, ed+E_NAME, 0, 0
        defb FK_TEXT, R_HOST
        defw l_host, ed+E_HOST, 0, 0
        defb FK_NUM, R_PORT
        defw l_port, ed+E_PORT, 0, 0
        defb FK_TEXT, R_USER
        defw l_user, ed+E_USER, 0, 0
        defb FK_TEXT, R_PASS
        defw l_pass, ed+E_PASS, 0, 0
keys:                           ; the keys of a section: the name, the value's offset and room
        defw k_host
        defb E_HOST, R_HOST
        defw k_port
        defb E_PORT, R_PORT
        defw k_user
        defb E_USER, R_USER
        defw k_pass
        defb E_PASS, R_PASS
        defw 0
k_host:
        defb 'HOST', 0
k_port:
        defb 'PORT', 0
k_user:
        defb 'USER', 0
k_pass:
        defb 'PASS', 0
s_path:
        defb '/unicard/ftp.cfg', 0
s_title:
        defb 'FTP servers (/unicard/ftp.cfg)', 0
s_ftitle:
        defb 'FTP server', 0
s_ntitle:
        defb 'New FTP server', 0
s_head:
        defb 'Name'
        defs C_HOST-4,' '
        defb 'Host'
        defs C_PORT-C_HOST-4,' '
        defb 'Port'
        defs C_USER-C_PORT-4,' '
        defb 'User', 0
s_none:
        defb 'No servers yet: INST adds one.', 0
s_keys:
        defb 'CR edit, INST new, F8 delete, ESC back', 0
s_anon:
        defb 'anonymous', 0
s_21:
        defb '21', 0
l_name:
        defb 'Name (ftp:/name)', 0
l_host:
        defb 'Host (name or IP)', 0
l_port:
        defb 'Port', 0
l_user:
        defb 'User', 0
l_pass:
        defb 'Password', 0
s_delq:
        defb 'Delete the server ', 0
s_qend:
        defb '?', 0
s_rb:
        defb ']'
s_crlf:
        defb 0Dh, 0Ah, 0
s_comment:
        defb '# The servers of the volume ftp: (ftp:/name/...), Unicard Manager: Setup, FTP servers.', 0Dh, 0Ah
        defb 0Dh, 0Ah, 0
s_full:
        defb 'There is room for 16 servers.', 0
s_many:
        defb 'ftp.cfg has more than 16 servers:', 0Dh
        defb 'edit it as text.', 0
s_big:
        defb 'ftp.cfg is too big to edit here.', 0
s_err:
        defb 'Cannot write /unicard/ftp.cfg.', 0
s_bad_name:
        defb 'The name: 1-16 characters, no / [ ]', 0Dh
        defb 'and no space at its start.', 0
s_twice:
        defb 'A server of this name is already there.', 0
s_bad_host:
        defb 'The host: a name or an IP address', 0Dh
        defb 'without spaces.', 0
s_bad_port:
        defb 'The port: a number 1-65535.', 0
nsrv:       defb 0              ; servers
sel:        defb 0              ; the bar
cur:        defb 0              ; the server in the form
idx:        defb 0
pre_set:    defb 0
pre_end:    defw 0              ; the end of the lines before the first section (BUF + their length)
srvp:       defw 0              ; a server (parse, row_text, save)
lstart:     defw 0
fsize:      defs 4
ftl_win:    defs 8
qbuf:       defs 48
lbuf:       defs LW
            defb 0
obuf:       defs 192
mod_end:
tab         equ mod_end         ; NMAX servers and the one in the form: after the module (not in its file)
ed          equ mod_end+NMAX*E_LEN
