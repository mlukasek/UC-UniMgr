; Module TERM: a simple ANSI terminal (telnet) over the TCP client of the card (commands 80h-89h: Unicard mk3b,
; MZ-UniPi, DPI-1; MZPico has none). B (BBS) in the browser, File menu.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; Row 0 is the status line, rows 1-24 the terminal (80x24, the HW scroll of the core for the whole screen). The
; ANSI parser and telnet come from SAPI-Term (the author's terminal for the SAPI-1, src/ansi.asm, src/telnet.asm),
; cut down. The screen keeps a copy of its text and attributes (SH_CH, SH_AT, a ring of rows turned with the HW
; scroll): partial scroll regions, inserted and deleted lines and characters are redrawn from it.
; Characters: a UTF-8 sequence is one character, other bytes 80h-FFh are CP437 (ANSI-BBS); both go to the font
; (CP852, the tables of tools/gentermtab.py). Colours: the 4 of the MZ-800 (white, red, yellow on black, black on
; white or yellow), mono: normal and reverse. The fonts (the author 2026-11-25, src/inc/fontvar.inc in E000h-F4FFh):
; SGR 1 bold, 3 italic, 4 underlined (the box drawing and the blocks stay as they are).
; Keys: BREAK = ESC, CTRL+letter, arrows ESC[A-D, SHIFT+LEFT/RIGHT ESC[H, ESC[K, SHIFT+UP/DOWN ESC[V, ESC[U,
; INST ESC[@, SHIFT+INST 7Fh, DEL = BS 08h, CR = CR NUL (telnet), F2-F5 ESC O Q-S, ESC[15~. F1 or CTRL+] the menu
; on the status line. The last host is kept in /unicard/umgr/term.cfg.

        include "umx.inc"

ROWS        equ 24              ; the terminal: rows 1-24 of the screen
COLS        equ 80
SH_CH       equ 6000h           ; the copy of the screen: characters (ROWS rows of COLS, a ring from sh_top)
SH_ATOFF    equ ROWS*COLS       ; their attributes follow
RX_RAW      equ 6F00h           ; TCPRECV (253 B)
IN_BUF      equ 7000h           ; received data after telnet (one TCPRECV)
TX_BUF      equ 7800h           ; to send (TX_SIZE)
LINE        equ 7880h           ; the status line being made (81 B)
CFG_BUF     equ 7900h           ; term.cfg read (64 B)
RX_CHUNK    equ 253
CS_AUTO     equ 0               ; cs_mode: the character set of the host
CS_UTF8     equ 1
CS_437      equ 2
TX_SIZE     equ 128
HOST_MAX    equ 63
FV_HI       equ 0E0h            ; the fonts of the styles (fontvar.inc): E000h-F4FFh, after the module

TS_FAILED   equ 3               ; TCPSTATUS byte 1 (fw 0.33, DPI-1): failed, closed by the server
TS_CLOSED   equ 4
DNS_RESOLVING equ 1
DNS_RESOLVED equ 2

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_FILE, 'B', 0
        defw mod_end-MOD_BASE
        defw tm_run, 0
        defw 0
        defb 'Terminal (telnet)'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_FKEY-$
        defb 10, 'Term', 0      ; F10 (SHIFT+F5)
        defs MOD_BASE+MH_LEN-$

; ---- tm_run ----
tm_run:
        call API_INFO           ; text is typed: SHIFT + letter a capital (the core clears it afterwards)
        ld de,CI_KBDTEXT
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (hl),1
        ld hl,tm_repaint
        call API_BASE
        call fv_build
        call cfg_load
tm_ask:
        call scr_new
        ld hl,s_intro
        call term_str
        call ask_host
        jr c,tm_end
        call parse_host
        jr c,tm_bad
        call net_connect
        jr c,tm_ask
        call cfg_save
        ld hl,s_cfg_err         ; (the card full: fw 0.34 reports it)
        call c,API_MSG
        call session
        jr tm_ask
tm_bad:
        ld hl,s_badhost
        call wait_msg
        jr tm_ask
tm_end:
        ld a,UC_TCPCLOSE
        out (UC_CMD),a
        jp API_UC_STATUS

s_intro:
        defb 'Simple ANSI terminal (telnet), 80 x 24.', 0Dh, 0Ah, 0Ah
        defb 'Type the host name or its IP address, :port when not 23 (bbs.example.com:2323).', 0Dh, 0Ah
        defb 'In the session: F1 or Ctrl+] the menu, BREAK sends ESC.', 0Dh, 0Ah
        defb 'Needs the TCP of the card: Unicard mk3b (firmware 0.33 and later without losing data), MZ-UniPi,'
        defb 0Dh, 0Ah, 'DPI-1.', 0

; ---- ask_host: the host on the status line (host_buf). CF = 1: ESC ----
ask_host:
        ld hl,s_ask
        call status
        ld hl,host_buf
        ld b,HOST_MAX
        ld de,0*256+13
        ld c,ST_W-14
        call API_INPUT
        ret c
        ld a,(host_buf)
        or a
        jr z,ask_host
        ret
s_ask:
        defb ' Connect to: ', 0

; ---- parse_host: host_buf "name[:port]" -> net_name, net_port (23), net_ip when it is an IP. CF = 1 bad ----
parse_host:
        ld hl,host_buf
        ld de,net_name
        ld b,0                  ; the length of the name
ph_name:
        ld a,(hl)
        or a
        jr z,ph_def
        cp ':'
        jr z,ph_port
        cp ' '
        jr z,ph_skip
        ld (de),a
        inc de
        inc b
ph_skip:
        inc hl
        jr ph_name
ph_def:
        ld hl,23
        jr ph_set
ph_port:
        inc hl
        ex de,hl                ; DE = digits, HL = end of the name
        ld (hl),0
        ex de,hl
        ld de,0
ph_digit:
        ld a,(hl)
        inc hl
        or a
        jr z,ph_num
        sub '0'
        ret c
        cp 10
        ccf
        ret c
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl               ; DE * 10
        ld e,a
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        jr ph_digit
ph_num:
        ex de,hl
        ld a,h
        or l
        scf
        ret z                   ; port 0
ph_set:
        ld (net_port),hl
        xor a
        ld (de),a               ; the end of the name (ph_def: DE is still on it)
        ld a,b
        or a
        scf
        ret z                   ; no name
        ; an IP? a.b.c.d with numbers 0-255
        ld hl,net_name
        ld de,net_ip
        ld c,4
ph_ipnum:
        ld b,0                  ; the number
        ld a,(hl)
        sub '0'
        jr c,ph_noip
        cp 10
        jr nc,ph_noip
ph_ipdig:
        ld a,(hl)
        sub '0'
        jr c,ph_ipend
        cp 10
        jr nc,ph_ipend
        push af
        ld a,b
        cp 26
        jr nc,ph_noip2
        add a,a
        add a,a
        add a,b
        add a,a
        ld b,a
        pop af
        add a,b
        jr c,ph_noip
        ld b,a
        inc hl
        jr ph_ipdig
ph_noip2:
        pop af
ph_noip:
        xor a
        ld (net_isip),a
        ret                     ; CF = 0: a name
ph_ipend:
        ld a,b
        ld (de),a
        inc de
        ld a,(hl)
        inc hl
        dec c
        jr z,ph_iplast
        cp '.'
        jr nz,ph_noip
        jr ph_ipnum
ph_iplast:
        or a
        jr nz,ph_noip
        inc a
        ld (net_isip),a
        xor a
        ret

; ---- net_connect: DNS when needed, TCPIP, TCPPORT, TCPOPEN, wait. CF = 1: failed or cancelled (said) ----
net_connect:
        call tcp_status
        ld hl,s_notcp
        jp c,wait_msg_c
        ld a,UC_TCPCLOSE        ; a connection left open
        out (UC_CMD),a
        call API_UC_STATUS
        ld a,(net_isip)
        or a
        jr nz,nc_ip
        ld hl,s_resolving       ; "Resolving name..."
        ld de,LINE
        call API_STRCPY
        ld hl,net_name
        call API_STRCPY
        ld hl,s_dots
        call API_STRCPY
        ld hl,LINE
        call status
        ld a,UC_DNSREQ
        out (UC_CMD),a
        ld hl,net_name
        call API_UC_SENDSTR
        call API_UC_STATUS
        rlca
        ld hl,s_nodns
        jp c,wait_msg_c
        ld a,10                 ; 10 s
        call secs_start
nc_dns:
        call wait_frame
        jp nz,nc_cancel
        ld a,UC_DNSRES
        out (UC_CMD),a
        call API_UC_STATUS
        ld hl,net_dns
        ld bc,5*256+UC_DATA
        inir
        ld a,(net_dns)
        cp DNS_RESOLVED
        jr z,nc_dnsok
        cp DNS_RESOLVING+1
        ld hl,s_unknown
        jp nc,wait_msg_c        ; unknown host, bad name
        call secs_left
        jr nz,nc_dns
        ld hl,s_nodns
        jp wait_msg_c
nc_dnsok:
        ld hl,net_dns+1
        ld de,net_ip
        ld bc,4
        ldir
nc_ip:
        call conn_text          ; "Connecting to a.b.c.d:port...  BREAK cancels"
        ld hl,s_connecting
        ld de,LINE
        call API_STRCPY
        ld hl,net_addr
        call API_STRCPY
        ld hl,s_cancel
        call API_STRCPY
        ld hl,LINE
        call status
        ld a,UC_TCPIP
        out (UC_CMD),a
        ld hl,net_ip
        ld bc,4*256+UC_DATA
        otir
        call API_UC_STATUS
        ld a,UC_TCPPORT
        out (UC_CMD),a
        ld a,(net_port)
        out (UC_DATA),a
        ld a,(net_port+1)
        out (UC_DATA),a
        call API_UC_STATUS
        ld a,UC_TCPOPEN
        out (UC_CMD),a
        call API_UC_STATUS
        ld a,15                 ; 15 s
        call secs_start
nc_wait:
        call wait_frame
        jr nz,nc_cancel
        call tcp_status
        ld a,(net_st)
        or a
        ret nz                  ; connected (CF = 0)
        ld a,(net_st+1)
        cp TS_CLOSED
        ret z                   ; connected and closed already: the session shows its data
        cp TS_FAILED
        jr z,nc_failed
        call secs_left
        jr nz,nc_wait
        call tcp_close
        ld hl,s_timeout
        jr wait_msg_c
nc_failed:
        call tcp_close
        ld hl,s_failed
        jr wait_msg_c
nc_cancel:
        call tcp_close
        call break_up
        scf
        ret

; secs_start: A seconds to wait (secs_left counts them by the card's clock: frames run faster in the emulator than
; the host's network). secs_left: NZ while some are left
secs_start:
        ld (secs_n),a
        call rtc_sec
        ld (secs_last),a
        ret
secs_left:
        call rtc_sec
        ld hl,secs_last
        cp (hl)
        jr z,sl_same
        ld (hl),a
        ld hl,secs_n
        dec (hl)
        ret
sl_same:
        or 1                    ; NZ (a card without the clock: no timeout, BREAK ends it)
        ret

; rtc_sec: A = the seconds of the card's clock (RTCGETT; an error: 0)
rtc_sec:
        ld a,UC_RTCGETT
        out (UC_CMD),a
        call API_UC_STATUS
        and 82h
        cp 02h
        ld a,0
        ret nz
        in a,(UC_DATA)
        in a,(UC_DATA)
        in a,(UC_DATA)
        ret

; wait_frame: a frame; NZ when BREAK is held. Keeps BC
wait_frame:
        push bc
        call API_FRAME
        call API_BREAK
        pop bc
        ret

; break_up: wait until BREAK is let go (else the next key would be it)
break_up:
        call API_FRAME
        call API_BREAK
        jr nz,break_up
        ret

; conn_text: net_addr = "a.b.c.d:port" (net_name instead of the IP when it is a name), shown in the session
conn_text:
        ld de,net_addr
        ld hl,net_ip
        ld b,4
ct_num:
        push bc
        push hl
        ld l,(hl)
        ld h,0
        call API_DEC16
        pop hl
        pop bc
        inc hl
        ld a,'.'
        ld (de),a
        inc de
        djnz ct_num
        dec de
        ld a,':'
        ld (de),a
        inc de
        ld hl,(net_port)
        call API_DEC16
        xor a
        ld (de),a
        ret

; wait_msg_c: the message HL on the status line, a key, CF = 1. wait_msg: the same with CF = 0
wait_msg_c:
        call wait_msg
        scf
        ret
wait_msg:
        call status
        call API_GETKEY
        or a
        ret

s_resolving: defb ' Resolving ', 0
s_dots:     defb '...', 0
s_connecting: defb ' Connecting to ', 0
s_cancel:   defb ' ...   BREAK cancels', 0
s_notcp:    defb ' The card has no TCP (Unicard mk3b, MZ-UniPi, DPI-1). Press a key.', 0
s_nodns:    defb ' No answer from the DNS (network, DNSADDR in network.cfg?). A key.', 0
s_unknown:  defb ' Unknown host. Press a key.', 0
s_timeout:  defb ' Connection timed out. Press a key.', 0
s_failed:   defb ' Connection refused or the host unreachable. Press a key.', 0
s_badhost:  defb ' Type name[:port], the port 1-65535. Press a key.', 0
s_closed:   defb ' Connection closed. Press a key.', 0

; ---- session: the terminal until disconnected ----
session:
        call scr_new
        call ansi_reset
        call tn_reset
        xor a
        ld (cs_need),a
        ld (cs_mode),a
        ld (ss_idle),a
        call status_conn
ss_loop:
        call net_rx
        push af
        call tx_flush           ; the answers of telnet
        pop af
        jr z,ss_quiet
        call cur_hide
        call feed_input         ; (a new key is latched every FI_LATCH bytes)
        call run_flush
        call tx_flush
        xor a
        ld (ss_idle),a
        call API_KEY_NOW        ; data flowing: the keys after every block, no frame waited
        jr z,ss_loop
        jr ss_got
ss_quiet:
        call cur_show
        ld hl,ss_idle           ; quiet: TCPSTATUS every half a second (the end of the connection)
        inc (hl)
        ld a,(hl)
        cp 25
        jr c,ss_key
        ld (hl),0
        call tcp_status
        jr c,ss_closed
        ld a,(net_st)
        or a
        jr nz,ss_key
        ld hl,(net_st+2)        ; not connected and nothing left to read
        ld a,h
        or l
        jr z,ss_closed
ss_key:
        call API_KEY            ; quiet: a frame
        jr z,ss_loop
ss_got:
        call key_send
        jr nc,ss_sent
        call menu
        ret c
        jr ss_loop
ss_sent:
        call tx_flush
        jr ss_loop
ss_closed:
        call cur_hide
        call tcp_close
        ld hl,s_closed
        jp wait_msg

; status_conn: " name:port (a.b.c.d)   F1 or Ctrl+] menu"
status_conn:
        ld de,LINE
        ld a,' '
        ld (de),a
        inc de
        ld hl,host_buf
        call API_STRCPY
        ld hl,s_conn_menu
        call API_STRCPY
        ld hl,LINE
        jp status
s_conn_menu:
        defb '   connected   F1 or Ctrl+]: menu', 0

; ---- menu: on the status line. CF = 1: disconnected ----
menu:
        call cur_hide
        ld hl,s_menu
        call status
        call API_GETKEY
        jr c,mn_back
        and 0DFh                ; upper case
        cp 'D'
        jr z,mn_disc
        ld c,CS_AUTO
        cp 'A'
        jr z,mn_cs
        inc c
        cp 'U'
        jr z,mn_cs
        inc c
        cp 'P'
        jr z,mn_cs
        cp 'C'
        jr nz,mn_back
        call scr_clear
        xor a
        ld (cur_row),a
        ld (cur_col),a
        jr mn_back
mn_cs:
        ld a,c
        ld (cs_mode),a
mn_back:
        call status_conn
        or a
        ret
mn_disc:
        call tcp_close
        scf
        ret
s_menu:
        defb ' D disconnect  C clear  characters: A auto U UTF-8 P CP437  other: back', 0

; ---- key_send: the key A (CF = special K_*) to the host. CF = 1: the menu ----
key_send:
        jr c,ks_special
        cp 1Dh                  ; CTRL+]
        jr z,ks_menu
        cp 7Fh
        ret nc                  ; (CF = 0) not ASCII: not sent
        call tx_data
        or a
        ret
ks_menu:
        scf
        ret
ks_special:
        cp K_F1
        jr z,ks_menu
        ld c,a
        ld hl,key_seq
ksp_find:
        ld a,(hl)
        inc hl
        or a
        ret z                   ; not in the table (CF = 0)
        cp c
        jr z,ksp_send
ksp_skip:
        ld a,(hl)
        inc hl
        or a
        jr nz,ksp_skip
        jr ksp_find
ksp_send:
        call tx_str
        or a
        ret
key_seq:                        ; K_*, the bytes (00h); as SAPI-Term and SyncTERM
        defb K_UP, 1Bh, '[A', 0
        defb K_DOWN, 1Bh, '[B', 0
        defb K_RIGHT, 1Bh, '[C', 0
        defb K_LEFT, 1Bh, '[D', 0
        defb K_LHOME, 1Bh, '[H', 0
        defb K_HOME, 1Bh, '[H', 0
        defb K_LEND, 1Bh, '[K', 0
        defb K_PGUP, 1Bh, '[V', 0
        defb K_PGDN, 1Bh, '[U', 0
        defb K_INS, 1Bh, '[@', 0
        defb K_DEL, 7Fh, 0
        defb K_F2, 1Bh, 'OQ', 0
        defb K_F3, 1Bh, 'OR', 0
        defb K_F4, 1Bh, 'OS', 0
        defb K_F5, 1Bh, '[15~', 0
        defb K_SCR, 0Dh, 0
        defb 0

; ---- the card ----

; tcp_status: TCPSTATUS to net_st (10 B). CF = 1: the card has no TCP. Out: A = byte 1 (the state)
tcp_status:
        ld a,UC_TCPSTATUS
        out (UC_CMD),a
        call API_UC_STATUS
        rlca
        ret c
        ld hl,net_st
        ld bc,10*256+UC_DATA
        inir
        ld a,(net_st+1)
        or a
        ret

tcp_close:
        ld a,UC_TCPCLOSE
        out (UC_CMD),a
        jp API_UC_STATUS

; tcp_recv: up to RX_CHUNK bytes to RX_RAW. Out: A = their number (0 = none)
tcp_recv:
        ld a,UC_TCPRECV
        out (UC_CMD),a
        ld a,RX_CHUNK
        out (UC_DATA),a
        xor a
        out (UC_DATA),a
        call API_UC_STATUS
        rlca
        jr c,trc_none
        in a,(UC_DATA)          ; WORD n (n <= 253)
        ld b,a
        in a,(UC_DATA)
        ld a,b
        or a
        ret z
        push af
        ld c,a
        ld b,0
        ld hl,RX_RAW
        call API_FREAD          ; a byte every 42 T (INIR made the card's VGA wave, docs/hw-otazky.md 40)
        pop af
        ret
trc_none:
        xor a
        ret

; net_rx: one TCPRECV (at most 253 B) through telnet into IN_BUF; the keys are read between the blocks (a stream
; of escape sequences, telehack's aquarium: about 30 bytes a character). NZ when there are data for the terminal
net_rx:
        ld hl,IN_BUF
        ld (in_ptr),hl
        ld (in_end),hl
        call tcp_recv
        or a
        jr z,nr_done
        ld b,a
        ld hl,RX_RAW
        call tn_filter
nr_done:
        ld hl,(in_end)
        ld de,IN_BUF
        or a
        sbc hl,de
        ld a,h
        or l
        ret

; feed_input: IN_BUF through the character set and ANSI; every FI_LATCH bytes a key gone down is latched (a short
; press during a long block is not lost)
FI_LATCH    equ 32
feed_input:
        ld hl,(in_ptr)
        ld de,(in_end)
        or a
        sbc hl,de
        ret z
        ld hl,fi_cnt
        dec (hl)
        jr nz,fi_byte
        ld (hl),FI_LATCH
        call API_KEY_LATCH
fi_byte:
        ld hl,(in_ptr)
        ld a,(hl)
        inc hl
        ld (in_ptr),hl
        call cs_in
        jr feed_input

; ---- term.cfg: the last host ----
cfg_load:
        xor a
        ld (host_buf),a
        ld hl,s_cfg
        ld a,FA_READ
        call API_FOPEN
        ret c
        ld hl,CFG_BUF
        ld bc,HOST_MAX
        call API_FREAD
        call API_FCLOSE
        ld hl,CFG_BUF
        ld de,host_buf
        ld b,HOST_MAX
cl_copy:
        ld a,(hl)
        cp ' '
        jr c,cl_end
        ld (de),a
        inc hl
        inc de
        djnz cl_copy
cl_end:
        xor a
        ld (de),a
        ret

; cfg_save: term.cfg = the host. Out: CF = 1 the write or CLOSE failed (a failed OPEN: CF = 0, no card)
cfg_save:
        ld hl,s_cfg
        ld a,FA_WRITE+FA_CREATE_ALWAYS
        call API_FOPEN
        ccf
        ret nc
        ld hl,host_buf
        call API_STRLEN
        ld c,b
        ld b,0
        call API_FWRITE
        push af
        ld hl,s_crlf
        ld bc,2
        call API_FWRITE
        push af
        call API_FCLOSE
        pop bc
        pop de
        ret c
        ld a,c
        or e
        rrca                    ; CF of either write
        ret
s_cfg:      defb '/unicard/umgr/term.cfg', 0
s_cfg_err:  defb 'Cannot save /unicard/umgr/term.cfg.', 0
s_crlf:     defb 0Dh, 0Ah

; ---- the status line (row 0) ----

; status: the text HL (00h) on row 0, columns 0-71 (the rest spaces); 72-79 empty: the core's clock while it
; waits for a key
ST_W        equ 72
status:
        ld (st_ptr),hl
status_redraw:
        ld a,A_BAR
        call API_ATTR
        ld de,0
        call API_GOTO
        ld hl,(st_ptr)
        ld b,ST_W
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        ld de,0*256+ST_W
        call API_GOTO
        ld b,COLS-ST_W
        jp API_SPACES

; tm_repaint: API_BASE: rows D..E again (after a window)
tm_repaint:
        push de
        ld a,d
        or a
        call z,status_redraw
        pop de
        ld a,d
        or a
        jr nz,trp_rows
        inc d
trp_rows:
        ld a,e
        cp d
        ret c
        dec d                   ; screen rows -> terminal rows
        dec e
        ld b,d
        ld c,e
        jp redraw_rows

; ---- characters: UTF-8 or CP437 -> the font ----

; cs_in: byte A from the host (after telnet). cs_mode: CS_AUTO decides on the first bytes 80h-FFh of a
; connection and stays: a UTF-8 sequence of a character of the font (2 bytes: CP852 has it; 3 bytes: U+2000-U+25FF,
; punctuation, arrows, boxes) means UTF-8, anything else CP437 (ANSI-BBS: the box characters C0h-DFh followed by
; B0h-BFh would often pass for UTF-8 one by one). The menu sets it by hand.
cs_in:
        ld c,a
        ld a,(cs_need)
        or a
        jr nz,cs_cont
        ld a,c
        cp 80h
        jp c,ansi_putc
        ld a,(cs_mode)
        cp CS_437
        ld a,c
        jr z,cs_437
        cp 0C2h
        jr c,cs_raw437          ; 80h-C1h: not a lead byte
        cp 0F5h
        jr nc,cs_raw437
        ld (cs_buf),a
        ld b,1                  ; C2h-DFh: one more byte, bits 4-0
        ld e,1Fh
        cp 0E0h
        jr c,cs_lead_set
        inc b                   ; E0h-EFh: two more, bits 3-0
        ld e,0Fh
        cp 0F0h
        jr c,cs_lead_set
        inc b                   ; F0h-F4h: three more, bits 2-0
        ld e,07h
cs_lead_set:
        and e
        ld l,a
        ld h,0
        ld (cs_cp),hl
        ld a,b
        ld (cs_need),a
        ld a,1
        ld (cs_cnt),a
        ret
cs_raw437:
        call cs_auto437
        ld a,c
cs_437:
        call cp437_glyph
        jp ans_glyph
cs_cont:
        ld a,c
        and 0C0h
        cp 80h
        jr nz,cs_bad
        ld hl,cs_cnt            ; the byte kept (CP437 after all: cs_flush437)
        ld a,(hl)
        inc (hl)
        ld hl,cs_buf
        call add_hl_a
        ld (hl),c
        ld hl,(cs_cp)           ; code point * 64 + the 6 bits
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,c
        and 3Fh
        or l
        ld l,a
        ld (cs_cp),hl
        ld hl,cs_need
        dec (hl)
        ret nz
        ld a,(cs_buf)           ; 4 bytes: beyond the BMP
        cp 0F0h
        jr nc,cs_impl
        ld hl,(cs_cp)
        call uni_glyph
        ld b,a
        ld a,(cs_mode)
        or a
        jr nz,cs_out            ; UTF-8 by hand
        ld a,(cs_cnt)
        cp 3
        jr z,cs_p3
        ld a,b                  ; 2 bytes: a character CP852 has (not a substitute)
        cp 80h
        jr c,cs_impl
        jr cs_utf
cs_p3:
        ld a,(cs_cp+1)          ; 3 bytes: U+2000-U+25FF
        cp 20h
        jr c,cs_impl
        cp 26h
        jr nc,cs_impl
cs_utf:
        ld a,CS_UTF8
        ld (cs_mode),a
cs_out:
        ld a,b
        jp ans_glyph
cs_impl:                        ; not a text character: auto: the bytes were CP437; UTF-8: '?'
        ld a,(cs_mode)
        or a
        jr z,csi_437
        ld a,'?'
        jp ans_glyph
csi_437:
        call cs_auto437
        jr cs_flush437
cs_bad:                         ; no continuation: the bytes so far as CP437, then this byte again
        xor a
        ld (cs_need),a
        call cs_auto437
        push bc
        call cs_flush437
        pop bc
        ld a,c
        jp cs_in

; cs_auto437: CS_AUTO -> CS_437. Keeps BC
cs_auto437:
        ld a,(cs_mode)
        or a
        ret nz
        ld a,CS_437
        ld (cs_mode),a
        ret

; cs_flush437: the bytes of cs_buf (cs_cnt) as CP437
cs_flush437:
        xor a
        ld (cs_need),a
        ld a,(cs_cnt)
        ld b,a
        ld hl,cs_buf
cf4_byte:
        push bc
        push hl
        ld a,(hl)
        call cp437_glyph
        call ans_glyph
        pop hl
        pop bc
        inc hl
        djnz cf4_byte
        ret

; ans_glyph: a character of the font from cs_in (inside an escape sequence: dropped)
ans_glyph:
        ld c,a
        ld a,(ans_state)
        or a
        ret nz
        ld a,c
        jp tp_char

; cp437_glyph: A (80h-FFh) -> the font
cp437_glyph:
        sub 80h
        ld hl,tt_cp437
        call add_hl_a
        ld a,(hl)
        ret

; uni_glyph: the code point HL -> A, the font
uni_glyph:
        ld a,h
        or a
        jr nz,ug_high
        ld a,l
        cp 0A0h
        jr c,ug_q               ; C1 controls (and overlong ASCII)
        sub 0A0h
        jr ug_lat
ug_high:
        dec a
        jr nz,ug_box
        ld a,l                  ; U+0100-U+017F
        cp 80h
        jr nc,ug_misc
        add a,60h
ug_lat:
        ld hl,tt_lat
        call add_hl_a
        ld a,(hl)
        ret
ug_box:
        ld a,h
        cp 25h
        jr nz,ug_misc
        ld a,l
        cp 0A0h
        jr nc,ug_misc
        ld hl,tt_box
        call add_hl_a
        ld a,(hl)
        ret
ug_misc:
        ex de,hl
        ld hl,tt_misc
ugm_next:
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld c,a
        or b
        jr z,ug_q
        ld a,(hl)
        inc hl
        ld (ug_code),a
        ld a,c
        cp e
        jr nz,ugm_next
        ld a,b
        cp d
        jr nz,ugm_next
        ld a,(ug_code)
        ret
ug_q:
        ld a,'?'
        ret

; add_hl_a: HL += A. Keeps A
add_hl_a:
        push af
        add a,l
        ld l,a
        jr nc,aha_end
        inc h
aha_end:
        pop af
        ret

; term_str: the text HL (00h) through the terminal (CR, LF work)
term_str:
        ld a,(hl)
        or a
        jp z,run_flush
        inc hl
        push hl
        call ansi_putc
        pop hl
        jr term_str

; ======== the screen ========

; scr_new: a cleared screen: the status line empty, the terminal rows 1-24 the HW scroll area, the copy blank
scr_new:
        call API_CLS
        ld de,1*256+ROWS
        call API_SCROLL_AREA
        xor a
        ld (sh_top),a
        ld (run_len),a
        ld (cur_vis),a
        ld (cur_row),a
        ld (cur_col),a
        ld (wrap_pend),a
        ld a,A_NORM
        ld (cur_att),a
        ld (era_att),a
        ld hl,SH_CH
        ld de,SH_CH+1
        ld bc,SH_ATOFF-1
        ld (hl),' '
        ldir
        ld hl,SH_CH+SH_ATOFF
        ld de,SH_CH+SH_ATOFF+1
        ld bc,SH_ATOFF-1
        ld (hl),A_NORM
        ldir
        ld hl,s_empty
        jp status
s_empty:    defb 0

; scr_clear: all rows erased (the current background), the cursor stays
scr_clear:
        call run_flush
        ld d,0
scc_row:
        push de
        ld e,0
        ld b,COLS
        call scr_erase
        pop de
        inc d
        ld a,d
        cp ROWS
        jr c,scc_row
        ret

; sh_row: HL = the copy of the characters of terminal row A (the ring from sh_top). Keeps BC, DE
sh_row:
        push de
        ld e,a
        ld a,(sh_top)
        add a,e
        cp ROWS
        jr c,shr_mul
        sub ROWS
shr_mul:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; * 20
        add hl,hl
        add hl,hl               ; * 80
        ld de,SH_CH
        add hl,de
        pop de
        ret

; tp_char: the font character A at the cursor with cur_att (the copy at once, the screen in runs: run_flush)
tp_char:
        ld c,a
        ld a,(wrap_pend)
        or a
        jr z,tpc_put
        xor a
        ld (wrap_pend),a
        ld a,(wrap_off)
        or a
        jr nz,tpc_put
        push bc
        call run_flush
        xor a
        ld (cur_col),a
        call scr_lf
        pop bc
tpc_put:
        ld a,(cur_row)
        call sh_row
        ld a,(cur_col)
        call add_hl_a
        ld (hl),c
        ld de,SH_ATOFF
        add hl,de
        ld a,(cur_att)
        ld (hl),a
        ld b,a
        ld a,(run_len)          ; the run goes on: same row and attribute, the next column
        or a
        jr z,tpc_new
        ld a,(run_att)
        cp b
        jr nz,tpc_flush
        ld a,(run_row)
        ld hl,cur_row
        cp (hl)
        jr nz,tpc_flush
        ld a,(run_col)
        ld hl,run_len
        add a,(hl)
        ld hl,cur_col
        cp (hl)
        jr nz,tpc_flush
        ld hl,run_len
        inc (hl)
        jr tpc_adv
tpc_flush:
        push bc
        call run_flush
        pop bc
tpc_new:
        ld a,b
        ld (run_att),a
        ld a,(cur_row)
        ld (run_row),a
        ld a,(cur_col)
        ld (run_col),a
        ld a,1
        ld (run_len),a
tpc_adv:
        ld a,(cur_col)
        cp COLS-1
        jr nc,tpc_last
        inc a
        ld (cur_col),a
        ret
tpc_last:
        ld a,1
        ld (wrap_pend),a
        ret

; run_flush: the run of characters to the screen. Keeps BC, DE, HL
run_flush:
        ld a,(run_len)
        or a
        ret z
        push bc
        push de
        push hl
        ld b,a
        xor a
        ld (run_len),a
        ld a,(run_att)
        call att_set
        ld a,(run_row)
        call sh_row
        ld a,(run_col)
        ld e,a
        call add_hl_a
        ld a,(run_row)
        inc a
        ld d,a
        call API_GOTO
        call API_PUTSN
        call font_core
        pop hl
        pop de
        pop bc
        ret

; att_set: the attribute A of the cells: its colour (bits 0-3) and its font (the style, bits 4-6). Keeps BC
att_set:
        push af
        and 0Fh
        call API_ATTR
        pop af
        jp fv_font
; font_core: the core's font again (the status line, the dialogs). Keeps BC, DE, HL
font_core:
        push hl
        ld hl,0
        call API_FONT
        pop hl
        ret

; scr_erase: B cells from terminal row D, column E: spaces with era_att (the copy and the screen)
scr_erase:
        ld a,b
        or a
        ret z
        call run_flush
        push bc
        push de
        ld a,d
        call sh_row
        ld a,e
        call add_hl_a
        push hl
        ld a,' '
se_ch:
        ld (hl),a
        inc hl
        djnz se_ch
        pop hl
        pop de
        pop bc
        push bc
        push de
        ld de,SH_ATOFF
        add hl,de
        ld a,(era_att)
se_at:
        ld (hl),a
        inc hl
        djnz se_at
        pop de
        pop bc
        ld a,(era_att)
        call API_ATTR
        inc d
        call API_GOTO
        jp API_SPACES

; scr_cls: all erased, the cursor home (ANSI-BBS)
scr_cls:
        call scr_clear
        xor a
        ld (cur_row),a
        ld (cur_col),a
        ld (wrap_pend),a
        ret

; scr_lf: the cursor a row down; on the bottom of the region the region up
scr_lf:
        ld a,(reg_bot)
        ld b,a
        ld a,(cur_row)
        cp b
        jr z,lf_scroll
        cp ROWS-1
        ret nc
        inc a
        ld (cur_row),a
        ret
lf_scroll:
        ld a,(reg_top)
        ld b,a
        ld a,(reg_bot)
        ld c,a
        jr scr_region_up

; scr_ri: the cursor a row up; on the top of the region the region down
scr_ri:
        ld a,(reg_top)
        ld b,a
        ld a,(cur_row)
        cp b
        jr z,ri_scroll
        or a
        ret z
        dec a
        ld (cur_row),a
        ret
ri_scroll:
        ld a,(reg_bot)
        ld c,a
        jr scr_region_down

; scr_scroll, scr_scroll_down: the region a row up or down (CSI S, T)
scr_scroll:
        ld a,(reg_top)
        ld b,a
        ld a,(reg_bot)
        ld c,a
        jr scr_region_up
scr_scroll_down:
        ld a,(reg_top)
        ld b,a
        ld a,(reg_bot)
        ld c,a
        jr scr_region_down

; scr_region_up: rows B+1..C one up, row C blank (the whole screen: the HW scroll)
scr_region_up:
        call run_flush
        ld a,b
        or a
        jr nz,sru_soft
        ld a,c
        cp ROWS-1
        jr nz,sru_soft
        ld a,1
        call API_SCROLL
        ld a,(sh_top)
        inc a
        cp ROWS
        jr c,sru_top
        xor a
sru_top:
        ld (sh_top),a
        ld d,ROWS-1
sr_blank:
        ld e,0
        ld b,COLS
        jp scr_erase
sru_soft:
        push bc
sru_copy:
        ld a,b
        cp c
        jr nc,sru_last
        push bc
        inc a
        call sh_row             ; the source: row B+1
        ex de,hl
        ld a,b
        call sh_row             ; the destination: row B
        ex de,hl
        call row_copy
        pop bc
        inc b
        jr sru_copy
sru_last:
        pop bc
        push bc
        ld a,c
        call row_blank
        pop bc
        jp redraw_rows

; scr_region_down: rows B..C-1 one down, row B blank (the whole screen: the HW scroll)
scr_region_down:
        call run_flush
        ld a,b
        or a
        jr nz,srd_soft
        ld a,c
        cp ROWS-1
        jr nz,srd_soft
        ld a,0FFh
        call API_SCROLL
        ld a,(sh_top)
        or a
        jr nz,srd_top
        ld a,ROWS
srd_top:
        dec a
        ld (sh_top),a
        ld d,0
        jr sr_blank
srd_soft:
        push bc
        ld a,c
srd_copy:                       ; A = the destination row, from C down to B+1
        cp b
        jr z,srd_last
        jr c,srd_last
        push af
        push bc
        dec a
        call sh_row             ; the source: row A-1
        ex de,hl
        pop bc
        pop af
        push af
        push bc
        call sh_row             ; the destination: row A
        ex de,hl
        call row_copy
        pop bc
        pop af
        dec a
        jr srd_copy
srd_last:
        pop bc
        push bc
        ld a,b
        call row_blank
        pop bc
        jp redraw_rows

; row_copy: the row HL (characters, attributes) to the row DE
row_copy:
        push hl
        push de
        ld bc,COLS
        ldir
        pop de
        pop hl
        ld bc,SH_ATOFF
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,COLS
        ldir
        ret

; row_blank: terminal row A blank in the copy (spaces, era_att), not drawn
row_blank:
        call sh_row
        ld b,COLS
        push hl
rb_ch:
        ld (hl),' '
        inc hl
        djnz rb_ch
        pop hl
        ld de,SH_ATOFF
        add hl,de
        ld a,(era_att)
        ld b,COLS
rb_at:
        ld (hl),a
        inc hl
        djnz rb_at
        ret

; redraw_rows: terminal rows B..C from the copy
redraw_rows:
        ld a,b
rrs_row:
        push af
        push bc
        call redraw_row
        pop bc
        pop af
        cp c
        ret nc
        inc a
        jr rrs_row

; redraw_row: terminal row A from the copy, in runs of one attribute
redraw_row:
        ld (rr_row),a
        call sh_row
        ld e,0
rr_run:
        push hl
        ld bc,SH_ATOFF
        add hl,bc
        ld c,(hl)               ; the attribute of the run
        ld b,0
rr_len:
        ld a,(hl)
        cp c
        jr nz,rr_draw
        inc b
        inc hl
        ld a,e
        add a,b
        cp COLS
        jr c,rr_len
rr_draw:
        pop hl
        push bc
        push de
        push hl
        ld a,c
        call att_set
        pop hl
        pop de
        ld a,(rr_row)
        inc a
        ld d,a
        call API_GOTO
        pop bc
        call API_PUTSN
        call font_core
        ld a,b
        call add_hl_a
        ld a,e
        add a,b
        ld e,a
        cp COLS
        jr c,rr_run
        ret

; scr_insert_chars, scr_delete_chars: B cells at terminal row D, column E (CSI @, P)
scr_insert_chars:
        ld hl,ins_part
        jr sic_do
scr_delete_chars:
        ld hl,del_part
sic_do:
        ld (ed_fn),hl
        call run_flush
        ld a,e
        ld (ed_col),a
        ld a,d
        ld (ed_row),a
        ld a,COLS
        sub e
        cp b
        jr nc,sic_n
        ld b,a
sic_n:
        ld a,b
        or a
        ret z
        ld (ed_n),a
        ld a,(ed_row)
        call sh_row
        push hl
        ld a,' '
        call ed_call
        pop hl
        ld de,SH_ATOFF
        add hl,de
        ld a,(era_att)
        call ed_call
        ld a,(ed_row)
        jp redraw_row
ed_call:
        push hl
        ld hl,(ed_fn)
        ex (sp),hl
        ret

; ins_part: in the row HL (characters or attributes) the cells from ed_col ed_n right (the end falls off), the
; gap = A
ins_part:
        ld (ed_fill),a
        push hl
        ld a,(ed_col)
        ld b,a
        ld a,(ed_n)
        add a,b
        ld b,a
        ld a,COLS
        sub b                   ; cells to move
        jr z,ipt_fill
        ld c,a
        ld b,0
        ld a,COLS-1
        call add_hl_a
        ld d,h
        ld e,l                  ; DE = the last cell
        push bc
        ld a,(ed_n)
        ld c,a
        ld b,0
        or a
        sbc hl,bc               ; HL = the last cell - ed_n
        pop bc
        lddr
ipt_fill:
        pop hl
        ld a,(ed_col)
        call add_hl_a
        ld a,(ed_n)
        ld b,a
        ld a,(ed_fill)
ipt_f:
        ld (hl),a
        inc hl
        djnz ipt_f
        ret

; del_part: in the row HL the cells from ed_col + ed_n left by ed_n, the last ed_n = A
del_part:
        ld (ed_fill),a
        ld a,(ed_col)
        call add_hl_a
        ld d,h
        ld e,l                  ; DE = ed_col
        ld a,(ed_n)
        call add_hl_a           ; HL = ed_col + ed_n
        ld a,(ed_col)
        ld b,a
        ld a,(ed_n)
        add a,b
        ld b,a
        ld a,COLS
        sub b
        jr z,dpt_fill
        ld c,a
        ld b,0
        ldir
dpt_fill:
        ld a,(ed_n)
        ld b,a
        ld a,(ed_fill)
dpt_f:
        ld (de),a
        inc de
        djnz dpt_f
        ret

scr_reset_region:
        xor a
        ld (reg_top),a
        ld a,ROWS-1
        ld (reg_bot),a
        ret

; the cursor: one inverted cell when nothing is coming (hidden before drawing)
cur_show:
        ld a,(cur_vis)
        or a
        ret nz
        ld a,(cur_off)
        or a
        ret nz
        ld a,(cur_row)
        inc a
        ld d,a
        ld (cur_vr),a
        ld a,(cur_col)
        ld e,a
        ld (cur_vc),a
        ld b,1
        call API_INVERT
        ld a,1
        ld (cur_vis),a
        ret
cur_hide:
        ld a,(cur_vis)
        or a
        ret z
        xor a
        ld (cur_vis),a
        ld a,(cur_vr)
        ld d,a
        ld a,(cur_vc)
        ld e,a
        ld b,1
        jp API_INVERT

; ======== ANSI (from SAPI-Term src/ansi.asm, cut down) ========
; Controls: CR, LF (and VT), BS, TAB, FF (clear, as ANSI-BBS), BEL (nothing); others are dropped. ESC 7/8 save
; and restore the cursor, ESC D index, ESC M reverse index, ESC E next line, ESC c reset; ESC ( ) * + # % skip one
; byte. CSI: A B C D E F G ` a d e H f (cursor), J K (erase, J 2 homes as ANSI-BBS), L M (lines), @ P X
; (characters), S T (scroll), m (SGR), r (scroll region), s u (save, restore), n c (replies), ? 7 h/l (wrap),
; ? 25 h/l (the cursor). Other sequences are swallowed.

ANS_NORMAL  equ 0
ANS_ESC     equ 1
ANS_CSI     equ 2
ANS_SKIP    equ 3
ANS_PARAMS  equ 8
SGR_SIZE    equ 8

; ansi_reset: parser, SGR, modes, scroll region and the saved cursor to their defaults (the screen stays)
ansi_reset:
        xor a
        ld (ans_state),a
        ld (wrap_off),a
        ld (cur_off),a
        ld hl,sgr_fg
        ld (hl),7
        inc hl
        ld b,SGR_SIZE-1
ar_sgr:
        ld (hl),0
        inc hl
        djnz ar_sgr
        ld hl,sgr_fg
        ld de,sv_sgr
        ld bc,SGR_SIZE
        ldir
        xor a
        ld (sv_row),a
        ld (sv_col),a
        call scr_reset_region
        jp sgr_apply

; ansi_putc: byte A (00h-7Fh) from the host
ansi_putc:
        ld c,a
        ld a,(ans_state)
        or a
        jr nz,ans_seq
        ld a,c
        cp 20h
        jr c,ans_control
        cp 7Fh
        jp c,tp_char
        ret                     ; DEL
ans_control:
        call run_flush
        ld a,c
        cp 1Bh
        jr z,ans_esc_start
        cp 0Dh
        jp z,ans_cr
        cp 0Ah
        jp z,ans_lf
        cp 0Bh
        jp z,ans_lf
        cp 08h
        jp z,ans_bs
        cp 09h
        jp z,ans_tab
        cp 0Ch
        jp z,scr_cls
        ret                     ; BEL and the others: nothing
ans_esc_start:
        ld a,ANS_ESC
        ld (ans_state),a
        ret

ans_seq:
        push af
        call run_flush
        pop af
        cp ANS_CSI
        jp z,ans_csi
        cp ANS_SKIP
        jr z,ans_to_normal
        ld a,ANS_NORMAL         ; after ESC
        ld (ans_state),a
        ld a,c
        cp '['
        jr z,ans_csi_start
        cp '7'
        jp z,ans_save
        cp '8'
        jp z,ans_restore
        cp 'D'
        jp z,ans_lf
        cp 'M'
        jp z,ans_ri
        cp 'E'
        jp z,ans_nel
        cp 'c'
        jp z,ans_ris
        cp '('
        jr z,ans_skip_next
        cp ')'
        jr z,ans_skip_next
        cp '*'
        jr z,ans_skip_next
        cp '+'
        jr z,ans_skip_next
        cp '#'
        jr z,ans_skip_next
        cp '%'
        jr z,ans_skip_next
        cp 1Bh
        jr z,ans_esc_start
        ret
ans_skip_next:
        ld a,ANS_SKIP
        ld (ans_state),a
        ret
ans_to_normal:
        xor a
        ld (ans_state),a
        ret
ans_csi_start:                  ; the parameters cleared
        ld a,ANS_CSI
        ld (ans_state),a
        xor a
        ld (ans_np),a
        ld (ans_priv),a
        ld (ans_inter),a
        ld h,a
        ld l,a
        ld (ans_par),hl
        ld (ans_par+2),hl
        ld (ans_par+4),hl
        ld (ans_par+6),hl
        ld hl,ans_par
        ld (ans_pp),hl
        ret

; CSI: parameters, then the final byte runs the command
ans_csi:
        ld a,c
        cp '0'
        jr c,csi_other
        cp '9'+1
        jr nc,csi_other
        sub '0'                 ; a digit: param * 10 + digit, at most 255
        ld e,a
        ld hl,(ans_pp)
        ld a,(hl)
        cp 26
        jr nc,csi_max
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        add a,e
        jr nc,csi_store
csi_max:
        ld a,255
csi_store:
        ld (hl),a
        ret
csi_other:
        cp ';'
        jr z,csi_next
        cp ':'
        jr z,csi_next
        cp 3Ch                  ; < = > ?: a private sequence
        jr c,csi_ctl
        cp 40h
        jr nc,csi_final
        ld (ans_priv),a
        ret
csi_next:
        ld a,(ans_np)
        cp ANS_PARAMS-1
        ret nc
        inc a
        ld (ans_np),a
        ld hl,(ans_pp)
        inc hl
        ld (ans_pp),hl
        ret
csi_ctl:
        cp 20h
        jr c,csi_c0
        ld (ans_inter),a        ; 20h-2Fh: an intermediate byte
        ret
csi_c0:
        cp 1Bh
        jp z,ans_esc_start
        cp 18h                  ; CAN, SUB: abort
        jp z,ans_to_normal
        cp 1Ah
        jp z,ans_to_normal
        ret
csi_final:
        ld b,a
        xor a
        ld (ans_state),a
        ld a,b
        cp 7Fh
        ret nc
        ld a,(ans_inter)
        or a
        ret nz
        ld a,(ans_priv)
        cp '?'
        jp z,csi_private
        or a
        ret nz
        ld c,b
        ld a,b                  ; final bytes 40h-7Eh: their routine from csi_jump
        sub 40h
        ret c
        add a,a
        ld l,a
        ld h,0
        ld de,csi_jump
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)
csi_none:
        ret

csi_jump:
        defw csi_ich, csi_cuu, csi_cud, csi_cuf, csi_cub, csi_cnl, csi_cpl, csi_cha     ; @ A B C D E F G
        defw csi_cup, csi_none, csi_ed, csi_el, csi_il, csi_dl, csi_none, csi_none      ; H I J K L M N O
        defw csi_dch, csi_none, csi_none, csi_su, csi_sd, csi_none, csi_none, csi_none  ; P Q R S T U V W
        defw csi_ech, csi_none, csi_none, csi_none, csi_none, csi_none, csi_none, csi_none ; X Y Z [ \ ] ^ _
        defw csi_cha, csi_cuf, csi_none, csi_da, csi_vpa, csi_cud, csi_cup, csi_none    ; ` a b c d e f g
        defw csi_none, csi_none, csi_none, csi_none, csi_none, csi_sgr, csi_dsr, csi_none ; h i j k l m n o
        defw csi_none, csi_none, csi_stbm, ans_save, csi_none, ans_restore, csi_none, csi_none ; p q r s t u v w
        defw csi_none, csi_none, csi_none, csi_none, csi_none, csi_none, csi_none       ; x y z { | } ~

; p0: A = parameter 0. p1: parameter 0, 1 when 0 (counts). p1b: the same for parameter 1
p0:
        ld a,(ans_par)
        ret
p1:
        ld a,(ans_par)
        or a
        ret nz
        inc a
        ret
p1b:
        ld a,(ans_par+1)
        or a
        ret nz
        inc a
        ret

ans_cr:
        xor a
        ld (cur_col),a
        ld (wrap_pend),a
        ret
ans_lf:
        xor a
        ld (wrap_pend),a
        jp scr_lf
ans_ri:
        xor a
        ld (wrap_pend),a
        jp scr_ri
ans_nel:
        call ans_cr
        jp scr_lf
ans_bs:
        xor a
        ld (wrap_pend),a
        ld a,(cur_col)
        or a
        ret z
        dec a
        ld (cur_col),a
        ret
ans_tab:
        xor a
        ld (wrap_pend),a
        ld a,(cur_col)
        add a,8
        and 0F8h
        cp COLS
        jr c,at_set
        ld a,COLS-1
at_set:
        ld (cur_col),a
        ret
ans_ris:
        call ansi_reset
        jp scr_cls

; set_row: the cursor row A (clamped). set_col: the column. Both end a pending wrap
set_row:
        cp ROWS
        jr c,sr_ok
        ld a,ROWS-1
sr_ok:
        ld (cur_row),a
        xor a
        ld (wrap_pend),a
        ret
set_col:
        cp COLS
        jr c,sc_ok
        ld a,COLS-1
sc_ok:
        ld (cur_col),a
        xor a
        ld (wrap_pend),a
        ret

csi_cuu:
        call p1
        ld b,a
        ld a,(cur_row)
        sub b
        jr nc,set_row
        xor a
        jr set_row
csi_cud:
        call p1
        ld b,a
        ld a,(cur_row)
        add a,b
        jr nc,set_row
        ld a,255
        jr set_row
csi_cuf:
        call p1
        ld b,a
        ld a,(cur_col)
        add a,b
        jr nc,set_col
        ld a,255
        jr set_col
csi_cub:
        call p1
        ld b,a
        ld a,(cur_col)
        sub b
        jr nc,set_col
        xor a
        jr set_col
csi_cnl:
        call csi_cud
        jp ans_cr
csi_cpl:
        call csi_cuu
        jp ans_cr
csi_cha:
        call p1
        dec a
        jr set_col
csi_vpa:
        call p1
        dec a
        jr set_row
csi_cup:
        call p1b
        dec a
        call set_col
        call p1
        dec a
        jp set_row

ans_save:
        ld a,(cur_row)
        ld (sv_row),a
        ld a,(cur_col)
        ld (sv_col),a
        ld hl,sgr_fg
        ld de,sv_sgr
        ld bc,SGR_SIZE
        ldir
        ret
ans_restore:
        ld a,(sv_row)
        call set_row
        ld a,(sv_col)
        call set_col
        ld hl,sv_sgr
        ld de,sgr_fg
        ld bc,SGR_SIZE
        ldir
        jp sgr_apply

csi_ed:
        call p0
        cp 1
        jr z,ed_above
        jr c,ed_below
        jp scr_cls              ; 2 (and 3): all, the cursor home (ANSI-BBS)
ed_below:
        call csi_el0
        ld a,(cur_row)
edb_row:
        inc a
        cp ROWS
        ret nc
        push af
        ld d,a
        ld e,0
        ld b,COLS
        call scr_erase
        pop af
        jr edb_row
ed_above:
        call csi_el1
        ld a,(cur_row)
eda_row:
        or a
        ret z
        dec a
        push af
        ld d,a
        ld e,0
        ld b,COLS
        call scr_erase
        pop af
        jr eda_row

csi_el:
        call p0
        or a
        jr z,csi_el0
        cp 1
        jr z,csi_el1
        ld a,(cur_row)          ; 2: the whole row
        ld d,a
        ld e,0
        ld b,COLS
        jp scr_erase
csi_el0:                        ; the cursor to the end of the row
        call cur_de
        ld a,COLS
        sub e
        ld b,a
        jp scr_erase
csi_el1:                        ; the start of the row to the cursor
        call cur_de
        ld b,e
        inc b
        ld e,0
        jp scr_erase

cur_de:
        ld a,(cur_row)
        ld d,a
        ld a,(cur_col)
        ld e,a
        ret

csi_ech:
        call p1
        ld b,a
        call cur_de
        ld a,COLS
        sub e
        cp b
        jr nc,ech_go
        ld b,a
ech_go:
        jp scr_erase
csi_ich:
        call p1
        ld b,a
        call cur_de
        jp scr_insert_chars
csi_dch:
        call p1
        ld b,a
        call cur_de
        jp scr_delete_chars

; lines: only with the cursor inside the scroll region; the cursor goes to column 0
csi_il:
        call in_region
        ret c
        call ans_cr
        call rep_count
ilr_loop:
        push bc
        ld a,(cur_row)
        ld b,a
        ld a,(reg_bot)
        ld c,a
        call scr_region_down
        pop bc
        djnz ilr_loop
        ret
csi_dl:
        call in_region
        ret c
        call ans_cr
        call rep_count
dlr_loop:
        push bc
        ld a,(cur_row)
        ld b,a
        ld a,(reg_bot)
        ld c,a
        call scr_region_up
        pop bc
        djnz dlr_loop
        ret
csi_su:
        call rep_count
sur_loop:
        push bc
        call scr_scroll
        pop bc
        djnz sur_loop
        ret
csi_sd:
        call rep_count
sdr_loop:
        push bc
        call scr_scroll_down
        pop bc
        djnz sdr_loop
        ret

; rep_count: B = parameter 0 (1 when 0), at most ROWS
rep_count:
        call p1
        cp ROWS
        jr c,rc_ok
        ld a,ROWS
rc_ok:
        ld b,a
        ret

; in_region: CF = 1 when the cursor row is outside the scroll region
in_region:
        ld a,(reg_top)
        ld b,a
        ld a,(cur_row)
        cp b
        ret c
        ld b,a
        ld a,(reg_bot)
        cp b
        ret

; csi_stbm: the scroll region from row p0 (1) to p1 (the last); a valid one homes the cursor
csi_stbm:
        call p1
        dec a
        ld b,a
        ld a,(ans_par+1)
        or a
        jr nz,stbm_bot
        ld a,ROWS
stbm_bot:
        cp ROWS
        jr c,stbm_dec
        ld a,ROWS
stbm_dec:
        dec a
        ld c,a
        ld a,b
        cp c
        ret nc
        ld (reg_top),a
        ld a,c
        ld (reg_bot),a
        xor a
        ld (cur_row),a
        ld (cur_col),a
        ld (wrap_pend),a
        ret

csi_private:
        ld a,b
        cp 'h'
        ld c,0
        jr z,cp_set
        cp 'l'
        ret nz
        ld c,1
cp_set:                         ; C = 1 for reset ('l')
        ld a,(ans_par)
        cp 7
        jr nz,cp_25
        ld a,c
        ld (wrap_off),a
        xor a
        ld (wrap_pend),a
        ret
cp_25:
        cp 25
        ret nz
        ld a,c
        ld (cur_off),a
        ret

; csi_dsr: 6 = the cursor (ESC [ row ; column R), 5 = status (ESC [ 0 n)
csi_dsr:
        call p0
        cp 5
        jr z,dsr_ok
        cp 6
        ret nz
        ld hl,ans_reply
        ld (hl),1Bh
        inc hl
        ld (hl),'['
        inc hl
        ld a,(cur_row)
        inc a
        call dec_to_hl
        ld (hl),';'
        inc hl
        ld a,(cur_col)
        inc a
        call dec_to_hl
        ld (hl),'R'
        inc hl
        ld (hl),0
        jr reply
dsr_ok:
        ld hl,txt_dsr_ok
        jr reply_hl
csi_da:
        call p0
        or a
        ret nz
        ld hl,txt_da
reply_hl:
        ld de,ans_reply
rh_copy:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,rh_copy
; reply: ans_reply (00h) to the host
reply:
        ld hl,ans_reply
        jp tx_str

; dec_to_hl: A (1-255) in decimal at HL, HL after it
dec_to_hl:
        ld b,'0'-1
dth_100:
        inc b
        sub 100
        jr nc,dth_100
        add a,100
        push af
        ld a,b
        cp '0'
        jr z,dth_tens
        ld (hl),b
        inc hl
        pop af
        ld b,'0'-1
dth_10b:
        inc b
        sub 10
        jr nc,dth_10b
        add a,10
        ld (hl),b
        inc hl
        jr dth_units
dth_tens:
        pop af
        ld b,'0'-1
dth_10:
        inc b
        sub 10
        jr nc,dth_10
        add a,10
        push af
        ld a,b
        cp '0'
        jr z,dth_skip
        ld (hl),b
        inc hl
dth_skip:
        pop af
dth_units:
        add a,'0'
        ld (hl),a
        inc hl
        ret

txt_dsr_ok:
        defb 1Bh, '[0n', 0
txt_da:
        defb 1Bh, '[?1;0c', 0

; --- SGR ---
csi_sgr:
        ld a,(ans_np)
        inc a
        ld b,a
        ld hl,ans_par
sgr_loop:
        ld a,(hl)
        inc hl
        cp 38
        jr z,sgr_ext
        cp 48
        jr z,sgr_ext
        push bc
        push hl
        call sgr_one
        pop hl
        pop bc
sgr_next:
        djnz sgr_loop
        jp sgr_apply
sgr_ext:                        ; 38/48 ; 5 ; n  or  38/48 ; 2 ; r ; g ; b: skipped
        dec b
        jr z,sgr_done
        ld a,(hl)
        inc hl
        ld c,1
        cp 5
        jr z,sgr_skip
        ld c,3
        cp 2
        jr nz,sgr_next
sgr_skip:
        dec b
        jr z,sgr_done
        inc hl
        dec c
        jr nz,sgr_skip
        jr sgr_next
sgr_done:
        jp sgr_apply

; sgr_one: one SGR parameter A
sgr_one:
        or a
        jr z,so_reset_all
        cp 30
        jr c,so_1
        cp 50
        jr nc,so_bright
        sub 30
        cp 8
        jr c,so_fg              ; 30-37
        cp 9
        jr z,so_fg_default      ; 39
        sub 10
        cp 8
        jr c,so_bg              ; 40-47
        cp 9
        jr z,so_bg_default      ; 49
        ret
so_bright:
        sub 90
        ret c
        cp 8
        jr c,so_fg_bright       ; 90-97
        sub 10
        ret c
        cp 8
        ret nc
        ld (sgr_bg),a           ; 100-107
        ld a,1
        ld (sgr_bghi),a
        ret
so_reset_all:
        ld hl,sgr_fg
        ld (hl),7
        inc hl
        ld b,SGR_SIZE-1
so_reset:
        ld (hl),0
        inc hl
        djnz so_reset
        ret
so_1:
        ld hl,sgr_bold
        cp 1
        jr z,so_set
        cp 22
        jr z,so_clear
        ld hl,sgr_blink
        cp 5
        jr z,so_set
        cp 6
        jr z,so_set
        cp 25
        jr z,so_clear
        ld hl,sgr_rev
        cp 7
        jr z,so_set
        cp 27
        jr z,so_clear
        ld hl,sgr_ital
        cp 3
        jr z,so_set
        cp 23
        jr z,so_clear
        ld hl,sgr_ul
        cp 4
        jr z,so_set
        cp 24
        jr z,so_clear
        ret
so_set:
        ld (hl),1
        ret
so_clear:
        ld (hl),0
        ret
so_fg_default:
        ld a,7
so_fg:
        ld (sgr_fg),a
        ret
so_fg_bright:                   ; (bright: the same colour class; not bold, bold is a font)
        ld (sgr_fg),a
        ret
so_bg_default:
        xor a
so_bg:
        ld (sgr_bg),a
        xor a
        ld (sgr_bghi),a
        ret

; sgr_apply: cur_att and era_att from the SGR state. The 8 colours in 4 classes (black, white, red, yellow; bold
; does not change the class), reverse swaps them. On black: white A_NORM, red A_RED, yellow A_HI; on white or red
; A_REV, on yellow A_EDIT (mono: normal or reverse). cur_att gets the style of the font too (ST_BOLD, ST_ITAL,
; ST_UL), era_att not (an erased cell is blank)
sgr_apply:
        ld a,(sgr_fg)
        and 7
        ld hl,fg_class
        call add_hl_a
        ld b,(hl)
        ld a,(sgr_bg)
        and 7
        ld hl,bg_class
        call add_hl_a
        ld c,(hl)
        ld a,(sgr_rev)
        or a
        jr z,sa_map
        ld a,b
        ld b,c
        ld c,a
sa_map:
        ld a,c
        or a
        jr nz,sa_bg
        ld a,b
        ld hl,att_black
        call add_hl_a
        ld a,A_NORM
        ld (era_att),a
        ld a,(hl)
        jr sa_style
sa_bg:
        ld hl,att_bg
        call add_hl_a
        ld a,(hl)
        ld (era_att),a
sa_style:                       ; A = the colour: the style of the font with it
        ld c,a
        ld a,(sgr_bold)
        or a
        jr z,sa_ital
        set 4,c                 ; ST_BOLD
sa_ital:
        ld a,(sgr_ital)
        or a
        jr z,sa_ul
        set 5,c                 ; ST_ITAL
sa_ul:
        ld a,(sgr_ul)
        or a
        jr z,sa_set
        set 6,c                 ; ST_UL
sa_set:
        ld a,c
        ld (cur_att),a
        ret
fg_class:   defb 0, 2, 3, 3, 1, 2, 1, 1   ; black red green yellow blue magenta cyan white
bg_class:   defb 0, 2, 1, 3, 0, 1, 1, 1
att_black:  defb A_NORM, A_NORM, A_RED, A_HI
att_bg:     defb A_NORM, A_REV, A_REV, A_EDIT

; ======== telnet (from SAPI-Term src/telnet.asm) ========
; Received bytes go through tn_filter: data to IN_BUF (in_end), commands answered. An option is answered only
; when its state changes (RFC 1143 in short): the server may DO TTYPE ("ANSI"), NAWS (80 x 24), BINARY, SGA, else
; WONT; it may WILL ECHO, SGA, BINARY (we DO them), else DONT. Sent bytes go to TX_BUF: IAC doubled, CR followed
; by NUL (RFC 854) unless binary. tx_flush sends TX_BUF through TCPSEND.

TN_SE       equ 0F0h
TN_SB       equ 0FAh
TN_WILL     equ 0FBh
TN_WONT     equ 0FCh
TN_DO       equ 0FDh
TN_DONT     equ 0FEh
TN_IAC      equ 0FFh
OPT_BINARY  equ 0
OPT_ECHO    equ 1
OPT_SGA     equ 3
OPT_TTYPE   equ 24
OPT_NAWS    equ 31
TN_OPTS     equ 32
TN_SB_MAX   equ 16

tn_reset:
        xor a
        ld (tn_state),a
        ld (tx_len),a
        ld (tn_cr),a
        ld hl,tn_us
        ld b,2*TN_OPTS
tr_clear:
        ld (hl),a
        inc hl
        djnz tr_clear
        ret

; tn_filter: B received bytes at HL (B > 0). Outside a command the data are copied at once up to an IAC or a NUL
tn_filter:
tf_next:
        ld a,(tn_state)
        or a
        jr nz,tf_byte
        ld de,(in_end)
tf_copy:
        ld a,(hl)
        cp TN_IAC
        jr z,tf_stop
        or a
        jr z,tf_stop
        ld (de),a
        inc de
        inc hl
        djnz tf_copy
        jr tf_cr
tf_stop:
        call tf_cr
tf_byte:
        ld a,(hl)
        inc hl
        push hl
        push bc
        call tn_byte
        pop bc
        pop hl
        djnz tf_next
        ret

; tf_cr: after tf_copy: in_end = DE, tn_cr = the last byte copied was CR (nothing copied: tn_cr stays)
tf_cr:
        push hl
        ld hl,(in_end)
        or a
        sbc hl,de
        pop hl
        ret z
        ld (in_end),de
        dec de
        ld a,(de)
        inc de
        sub 0Dh
        jr z,tc_set
        ld a,0FFh
tc_set:
        inc a
        ld (tn_cr),a
        ret

; tn_byte: one received byte A
tn_byte:
        ld c,a
        ld a,(tn_state)
        or a
        jr nz,tb_command
        ld a,c
        cp TN_IAC
        jr z,tb_state1
tb_data:
        ld a,c                  ; CR NUL from a server not in binary mode: the NUL is not data (RFC 854)
        or a
        jr nz,tb_store
        ld a,(tn_cr)
        or a
        jr z,tb_store
        ld a,(tn_them+OPT_BINARY)
        or a
        jr nz,tb_store
        xor a
        ld (tn_cr),a
        ret
tb_store:
        ld a,c
        sub 0Dh
        jr z,tb_cr
        ld a,1
tb_cr:
        xor 1
        ld (tn_cr),a
        ld hl,(in_end)
        ld (hl),c
        inc hl
        ld (in_end),hl
        ret
tb_state1:
        ld a,1
        ld (tn_state),a
        ret
tb_command:
        cp 1
        jr z,tb_after_iac
        cp 2
        jp z,tb_option
        cp 3
        jr z,tb_sb
        ld a,c                  ; 4: IAC inside SB
        cp TN_SE
        jr z,tb_sb_end
        cp TN_IAC
        jr z,tb_sb_store
        ld a,3
        ld (tn_state),a
        ret
tb_after_iac:
        xor a
        ld (tn_state),a
        ld a,c
        cp TN_IAC
        jr z,tb_data            ; IAC IAC = the data byte FFh
        cp TN_SB
        jr z,tb_sb_start
        cp TN_WILL
        ret c
        ld (tn_verb),a
        ld a,2
        ld (tn_state),a
        ret
tb_sb_start:
        ld a,3
        ld (tn_state),a
        xor a
        ld (tn_sb_len),a
        ret
tb_sb:
        ld a,c
        cp TN_IAC
        jr nz,tb_sb_store
        ld a,4
        ld (tn_state),a
        ret
tb_sb_store:
        ld a,3
        ld (tn_state),a
        ld a,(tn_sb_len)
        cp TN_SB_MAX
        ret nc
        ld hl,tn_sb_buf
        call add_hl_a
        ld (hl),c
        inc a
        ld (tn_sb_len),a
        ret
tb_sb_end:
        xor a
        ld (tn_state),a
        ld a,(tn_sb_len)        ; TTYPE SEND -> TTYPE IS "ANSI"
        cp 2
        ret c
        ld a,(tn_sb_buf)
        cp OPT_TTYPE
        ret nz
        ld a,(tn_sb_buf+1)
        cp 1
        ret nz
        ld hl,tn_ttype
        ld b,TN_TTYPE_LEN
        jp tx_raw_n
tn_ttype:
        defb TN_IAC, TN_SB, OPT_TTYPE, 0, 'ANSI', TN_IAC, TN_SE
TN_TTYPE_LEN equ 10

tb_option:                      ; C = the option after WILL / WONT / DO / DONT
        xor a
        ld (tn_state),a
        ld a,c
        cp TN_OPTS
        jr nc,tb_refuse
        ld hl,tn_us
        call add_hl_a           ; HL = our state of the option, + TN_OPTS = theirs
        ld a,(tn_verb)
        cp TN_DO
        jr z,tb_do
        cp TN_DONT
        jr z,tb_dont
        ld de,TN_OPTS
        add hl,de
        cp TN_WILL
        jr z,tb_will
        ld a,(hl)               ; WONT: we stop asking for it
        or a
        ret z
        ld (hl),0
        ld b,TN_DONT
        jr tb_send
tb_do:
        ld a,c                  ; we do TTYPE, NAWS, BINARY, SGA
        cp OPT_TTYPE
        jr z,tb_do_yes
        cp OPT_NAWS
        jr z,tb_do_yes
        cp OPT_BINARY
        jr z,tb_do_yes
        cp OPT_SGA
        jr z,tb_do_yes
        ld b,TN_WONT
        jr tb_send
tb_do_yes:
        ld a,(hl)
        or a
        ret nz
        ld (hl),1
        ld b,TN_WILL
        call tb_send
        ld a,c
        cp OPT_NAWS
        ret nz
        jp tn_naws
tb_dont:
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        ld b,TN_WONT
        jr tb_send
tb_will:
        ld a,c                  ; the server may ECHO, SGA, BINARY
        cp OPT_ECHO
        jr z,tb_will_yes
        cp OPT_SGA
        jr z,tb_will_yes
        cp OPT_BINARY
        jr z,tb_will_yes
        ld b,TN_DONT
        jr tb_send
tb_will_yes:
        ld a,(hl)
        or a
        ret nz
        ld (hl),1
        ld b,TN_DO
        jr tb_send
tb_refuse:                      ; options 32 and up: DO -> WONT, WILL -> DONT
        ld a,(tn_verb)
        ld b,TN_WONT
        cp TN_DO
        jr z,tb_send
        ld b,TN_DONT
        cp TN_WILL
        ret nz
; tb_send: IAC, the verb B, the option C
tb_send:
        ld a,TN_IAC
        call tx_raw
        ld a,b
        call tx_raw
        ld a,c
        jp tx_raw

; tn_naws: the size (IAC SB NAWS 0 80 0 24 IAC SE), when NAWS is agreed
tn_naws:
        ld a,(tn_us+OPT_NAWS)
        or a
        ret z
        push bc
        ld hl,tn_naws_seq
        ld b,9
        call tx_raw_n
        pop bc
        ret
tn_naws_seq:
        defb TN_IAC, TN_SB, OPT_NAWS, 0, COLS, 0, ROWS, TN_IAC, TN_SE

; tx_data: the data byte A to the host (FFh doubled, CR + NUL unless binary)
tx_data:
        cp TN_IAC
        jr nz,td_cr
        call tx_raw
        ld a,TN_IAC
        jr tx_raw
td_cr:
        cp 0Dh
        jr nz,tx_raw
        call tx_raw
        ld a,(tn_us+OPT_BINARY)
        or a
        ret nz
        xor a
; tx_raw: the byte A to TX_BUF as it is (a full buffer is sent first)
tx_raw:
        push af
        ld a,(tx_len)
        cp TX_SIZE
        call nc,tx_flush
        ld a,(tx_len)
        ld hl,TX_BUF
        call add_hl_a
        inc a
        ld (tx_len),a
        pop af
        ld (hl),a
        ret

; tx_raw_n: B bytes at HL as they are
tx_raw_n:
        ld a,(hl)
        inc hl
        push hl
        call tx_raw
        pop hl
        djnz tx_raw_n
        ret

; tx_str: the data bytes at HL up to 00h
tx_str:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        call tx_data
        pop hl
        jr tx_str

; tx_flush: TX_BUF through TCPSEND (bit 15: send now)
tx_flush:
        ld a,(tx_len)
        or a
        ret z
        push bc
        push hl
        ld b,a
        xor a
        ld (tx_len),a
        ld a,UC_TCPSEND
        out (UC_CMD),a
        ld a,b
        out (UC_DATA),a
        ld a,80h
        out (UC_DATA),a
        ld hl,TX_BUF
        ld c,UC_DATA
        otir
        call API_UC_STATUS
        pop hl
        pop bc
        ret

        include "termtab.inc"
        include "fontvar.inc"

; ======== variables ========
host_buf:   defs HOST_MAX+1
net_name:   defs HOST_MAX+1
net_addr:   defs 24
net_ip:     defs 4
net_port:   defw 23
net_isip:   defb 0
net_st:     defs 10
net_dns:    defs 5
st_ptr:     defw s_empty
in_ptr:     defw IN_BUF
in_end:     defw IN_BUF
fi_cnt:     defb FI_LATCH
secs_n:     defb 0
secs_last:  defb 0
ss_idle:    defb 0
cs_need:    defb 0
cs_mode:    defb 0
cs_cnt:     defb 0
cs_buf:     defs 4
cs_cp:      defw 0
ug_code:    defb 0
cur_row:    defb 0
cur_col:    defb 0
wrap_pend:  defb 0
wrap_off:   defb 0
cur_off:    defb 0
cur_vis:    defb 0
cur_vr:     defb 0
cur_vc:     defb 0
sh_top:     defb 0
reg_top:    defb 0
reg_bot:    defb ROWS-1
cur_att:    defb A_NORM
era_att:    defb A_NORM
run_len:    defb 0
run_row:    defb 0
run_col:    defb 0
run_att:    defb 0
rr_row:     defb 0
ed_fn:      defw 0
ed_row:     defb 0
ed_col:     defb 0
ed_n:       defb 0
ed_fill:    defb 0
sgr_fg:     defb 7              ; SGR_SIZE bytes in this order
sgr_bg:     defb 0
sgr_bold:   defb 0
sgr_blink:  defb 0
sgr_rev:    defb 0
sgr_bghi:   defb 0
sgr_ital:   defb 0
sgr_ul:     defb 0
sv_row:     defb 0
sv_col:     defb 0
sv_sgr:     defs SGR_SIZE
ans_state:  defb 0
ans_np:     defb 0
ans_priv:   defb 0
ans_inter:  defb 0
ans_par:    defs ANS_PARAMS
ans_pp:     defw ans_par
ans_reply:  defs 16
tn_state:   defb 0
tn_verb:    defb 0
tn_cr:      defb 0
tn_sb_len:  defb 0
tn_sb_buf:  defs TN_SB_MAX
tn_us:      defs TN_OPTS
tn_them:    defs TN_OPTS
tx_len:     defb 0

mod_end:
