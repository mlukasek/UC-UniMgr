; Bus load test (ALPHA+L in the browser, Help menu). A test module as diag: in the beta, not in the final release (the
; author 2026-11-16: "je to dobrý pokusný kus softwaru"). The author 2026-11-16: the map of mzrview (1 MB through the
; data port 51h, about 2800 bytes a frame) makes the card's VGA image wave and its HTTP slow; the demos reading the
; RAM disk (port EAh,
; 1024-1378 bytes a frame, measured in the emulator) and RAM Disk Tester 2.3 do not. Is it the rate, or the
; repository (a file) against the emulated RAM disk? The same reads through both:
;   port 51h: the file at the cursor of the browser (opened as the map opens it, API_FOPEN);
;   port EAh: the RAM disk mounted as R: (bank 0, 1, 2 ... a bank 64 KB, as the demos);
;   1-5 x 512 bytes a frame spread over it (INIR of 256 bytes, then a pause; the demos read all over the frame),
;   or all the time as fast as the Z80 reads (INIR after INIR, as the map).
; Each second the bytes read in it; when reading all the time, the frames are counted by VBLN.
; The author: it waves at all of them, through both ports. Since then (the same day) also the density: 6-9 read all
; the time a byte every 43, 59, 91 or 187 T (IN, a pause; the demos read 51-69 T a byte on average, not 256 at
; 21 T), and M switches the screen to 320x200 (as the demos) and back. The author: "6-9 se nevlní vůbec" (43 T and
; more). Then 6-9 became the loops the manager could read with, INI and a pause, to find the threshold between
; 21 and 42 T: a byte every 42, 34, 30 or 26 T.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

        include "umx.inc"

TBUF        equ 6000h           ; INIR writes here (the work area)
BUDGET      equ 60300           ; T states of a frame for the reads (a PAL frame has 70937): 85 %
CHUNK_T     equ 5500            ; INIR of 256 bytes and its loop (more with the card's wait states)
LOOP_T      equ 26              ; a pass of delay
P_RDBANK    equ 0E9h            ; the RAM disk: out the bank
P_RDDATA    equ 0EAh            ; in the data, the address + 1
P_RDADDR    equ 0EBh            ; out (C): the address, B = high, the data = low

        org MOD_BASE
        defb 'UMX', ABI
        defb 0, MENU_NONE, 'L', 0       ; SHIFT+L; in no menu (the author 2026-12-01: a development tool)
        defw mod_end-MOD_BASE
        defw bl_run, 0
        defw 0
        defb 'Bus load test'
        defs MOD_BASE+MH_EXTS-$
        defs MOD_BASE+MH_LEN-$

; ---- bl_run: HL = the entry at the cursor (its file for the port 51h) ----
bl_run:
        ld de,fpath
        call API_STRCPY
        ld hl,bl_repaint
        call API_BASE
        call bl_repaint
bl_idle:
        call API_GETKEY
        jr c,bl_idle
        cp 1Bh
        jr z,bl_end
        cp 'p'
        jr z,bl_port
        cp 'm'
        jr z,bl_scr
        cp ' '
        jp z,bl_go
        sub '0'
        jr c,bl_idle
        cp 10
        jr nc,bl_idle
        ld (rate),a
        call bl_mode
        jr bl_idle
bl_end:                         ; ESC: the screen 640x200 again, back to the browser
        xor a
        ld (scr320),a
        jp set_dmd
bl_scr:                         ; M: 640x200 <-> 320x200
        ld a,(scr320)
        xor 1
        ld (scr320),a
        call set_dmd
        jr bl_idle
bl_port:
        ld a,(port)
        xor 0BBh                ; 51h <-> EAh
        ld (port),a
        call bl_mode
        jr bl_idle

; ---- bl_go: read until a key ----
bl_go:
        ld a,(port)
        cp 51h
        jr nz,bg_ram
        ld hl,fpath
        ld a,FA_READ
        call API_FOPEN
        jr nc,bg_start
        ld hl,s_noopen
        call API_MSG
        jp bl_idle
bg_ram:
        xor a
        ld (bank),a
        call ram_bank           ; bank 0, the address 0
bg_start:
        ld hl,0
        ld (tbytes),hl
        ld (tbytes+2),hl
        ld (sbytes),hl
        ld (sbytes+2),hl
        xor a
        ld (sframes),a
        ld (nchunk),a
        ld (spacing),a
        ld hl,s_running
        call bl_state
        ld a,(rate)
        or a
        jr z,bg_max
        cp 6
        jr c,bg_spread
        sub 5                   ; 6-9: all the time, INI and a pause: the variant 1-4 (42, 34, 30, 26 T)
        ld (spacing),a
        jr bg_max
bg_spread:
        add a,a                 ; 2-10 chunks of 256 bytes a frame
        ld (chunks),a
        sub 2                   ; (rate - 1) * 2 = chunks - 2: the pause after a chunk
        ld e,a
        ld d,0
        ld hl,gaps
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (gap),de
bg_frame:                       ; a frame: the chunks spread over it
        call API_FRAME
        ld a,(chunks)
        ld b,a
bg_chunk:
        push bc
        call chunk
        ld bc,(gap)
        call delay
        pop bc
        djnz bg_chunk
        call frame_done
        call API_KEY_NOW
        jr z,bg_frame
        jr bg_stop
bg_max:                         ; all the time: INIR after INIR, the frames by VBLN
        in a,(P_DMD)
        and 1 << VBLN_BIT
        ld (vbl),a
bm_loop:
        call chunk
        call vbl_poll
bm_keys:
        ld a,(spacing)          ; a key: every 1 KB with the pauses (up to 0.6 frame),
        or a
        ld a,(nchunk)
        jr z,bm_k16
        and 3
        jr nz,bm_loop
        jr bm_key
bm_k16:
        and 15                  ; every 4 KB with INIR (1.2 frames)
        jr nz,bm_loop
bm_key:
        call API_KEY_NOW
        jr z,bm_loop
bg_stop:
        ld a,(port)
        cp 51h
        call z,API_FCLOSE
        ld hl,s_stopped
        call bl_state
        jp bl_idle

; ---- chunk: 256 bytes from the port (INIR, or with spacing K a byte every 27 + 16 K T); the counters; the RAM disk:
;      after 64 KB the next bank ----
chunk:
        ld a,(port)
        ld c,a
        ld b,0
        ld hl,TBUF
        ld a,(spacing)
        or a
        jr nz,ch_spaced
        inir
        jr ch_count
ch_spaced:                      ; INI (16), NOPs, JP NZ (10): a byte every 42, 34, 30 or 26 T
        ld e,a                  ; the variant 1-4
        ld d,8                  ; 8 x 32 bytes, VBLN between them (256 bytes can be longer than the blanking)
ch_group:
        ld b,32
        ld hl,TBUF
        ld a,e
        dec a
        jr z,ch_ini42
        dec a
        jr z,ch_ini34
        dec a
        jr z,ch_ini30
ch_ini26:
        ini
        jp nz,ch_ini26
        jr ch_gend
ch_ini30:
        ini
        nop
        jp nz,ch_ini30
        jr ch_gend
ch_ini34:
        ini
        nop
        nop
        jp nz,ch_ini34
        jr ch_gend
ch_ini42:
        ini
        nop
        nop
        nop
        nop
        jp nz,ch_ini42
ch_gend:
        push de
        push bc
        call vbl_poll
        pop bc
        pop de
        dec d
        jr nz,ch_group
ch_count:
        ld hl,tbytes
        call add256
        ld hl,sbytes
        call add256
        ld hl,nchunk
        inc (hl)
        ld a,(port)
        cp P_RDDATA
        ret nz
        ld a,(hl)
        or a
        ret nz
        ld hl,bank
        inc (hl)
ram_bank:                       ; the bank (bank), the address 0
        ld a,(bank)
        out (P_RDBANK),a
        xor a
        ld bc,P_RDADDR
        out (c),a
        ret

; vbl_poll: a frame when the blanking began since the last look (VBLN 0)
vbl_poll:
        in a,(P_DMD)
        and 1 << VBLN_BIT
        ld hl,vbl
        cp (hl)
        ret z
        ld (hl),a
        or a
        ret nz
        jp frame_done

; add256: the 32-bit number at HL += 256
add256:
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; delay: BC passes (1 or more) of LOOP_T
delay:
        dec bc
        ld a,b
        or c
        jr nz,delay
        ret

; frame_done: a frame; after 50 of them (a second) the line of the rate
frame_done:
        ld hl,sframes
        inc (hl)
        ld a,(hl)
        cp 50
        ret c
        ld (hl),0
        call show
        ld hl,0
        ld (sbytes),hl
        ld (sbytes+2),hl
        ret

; show: "Last second: 143360 bytes, 2867 a frame. Read so far: 1234 KB." on row 11
show:
        ld de,lbuf
        ld hl,s_last
        call API_STRCPY
        ld hl,sbytes
        call API_DEC32
        ld hl,s_bytes
        call API_STRCPY
        push de
        ld hl,(sbytes+1)        ; a frame = bytes / 50 = (bytes / 256) * 64 / 25 * 2
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld c,25
        call API_DIV8
        add hl,hl
        pop de
        call API_DEC16
        ld hl,s_sofar
        call API_STRCPY
        ld hl,(tbytes+1)        ; KB = bytes >> 10
        ld a,(tbytes+3)
        srl a
        rr h
        rr l
        srl a
        rr h
        rr l
        call API_DEC16
        ld hl,s_kb
        call API_STRCPY
        ld hl,lbuf
        ld de,11*256+0
        jp line

; ---- the screen ----
bl_repaint:
        call API_CLS
        ld a,A_BAR
        call API_ATTR
        ld hl,s_head
        ld de,0
        call line
        ld a,A_NORM
        call API_ATTR
        ld de,lbuf
        ld hl,s_file
        call API_STRCPY
        ld hl,fpath
        call API_STRCPY
        ld hl,lbuf
        ld de,2*256+0
        call line
        ld hl,s_ram
        ld de,3*256+0
        call line
        ld hl,s_key_p
        ld de,4*256+0
        call line
        ld hl,s_key_15
        ld de,5*256+0
        call line
        ld hl,s_key_0
        ld de,6*256+0
        call line
        ld hl,s_key_69
        ld de,7*256+0
        call line
        ld hl,s_key_m
        ld de,8*256+0
        call line
        ld hl,s_key_sp
        ld de,12*256+0
        call line
        call bl_mode
        ld hl,s_stopped
        call bl_state
        ld d,13                 ; the pattern: horizontal waves show on vertical edges
pat_row:
        push de
        ld hl,lbuf
        ld b,80
        bit 0,d
        jr z,pat_bars
pat_blk:
        ld (hl),0DBh            ; full block, space
        inc hl
        ld (hl),' '
        inc hl
        dec b
        djnz pat_blk
        jr pat_put
pat_bars:
        ld (hl),0BAh            ; double vertical line
        inc hl
        djnz pat_bars
pat_put:
        pop de
        push de
        ld e,0
        ld hl,lbuf
        call line
        pop de
        inc d
        ld a,d
        cp 24
        jr c,pat_row
        ret

; bl_mode: "Now: port 51h (the file), 1024 bytes a frame, spread over it" on row 9
bl_mode:
        ld de,lbuf
        ld hl,s_now51
        ld a,(port)
        cp 51h
        jr z,bmo_port
        ld hl,s_nowea
bmo_port:
        call API_STRCPY
        ld a,(rate)
        or a
        ld hl,s_allt
        jr z,bmo_rate
        cp 6
        jr nc,bmo_space
        add a,a                 ; rate * 512
        ld h,a
        ld l,0
        call API_DEC16
        ld hl,s_aframe
        jr bmo_rate
bmo_space:                      ; "all the time, INI a byte every 42 T"
        push de
        sub 6
        ld e,a
        ld d,0
        ld hl,tvals
        add hl,de
        ld l,(hl)
        ld h,d
        pop de
        push hl
        ld hl,s_every
        call API_STRCPY
        pop hl
        call API_DEC16
        ld hl,s_tstates
bmo_rate:
        call API_STRCPY
        ld hl,lbuf
        ld de,9*256+0
        jr line

; set_dmd: the screen by scr320: 320x200 (00h) or the core's 640x200 (2 or 4 colours)
set_dmd:
        ld a,(scr320)
        or a
        ld a,DMD_320x4
        jr nz,sd_out
        call API_INFO
        ld de,CI_COLOR
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)               ; scr_color
        or a
        ld a,DMD_640x2
        jr z,sd_out
        ld a,DMD_640x4
sd_out:
        out (P_DMD),a
        ret

; bl_state: the text HL on row 10
bl_state:
        ld de,10*256+0
; line: the text HL on row D from column E, 80 characters (padded)
line:
        call API_GOTO
        ld b,80
        jp API_PUTSN

gaps:                           ; the pause after a chunk: 2, 4, 6, 8, 10 chunks a frame
        defw (BUDGET/2-CHUNK_T)/LOOP_T
        defw (BUDGET/4-CHUNK_T)/LOOP_T
        defw (BUDGET/6-CHUNK_T)/LOOP_T
        defw (BUDGET/8-CHUNK_T)/LOOP_T
        defw (BUDGET/10-CHUNK_T)/LOOP_T

s_head:
        defb ' Bus load test: the VGA and the network of the card while the Z80 reads its port', 0
s_file:
        defb 'Port 51h reads the file at the cursor: ', 0
s_ram:
        defb 'Port EAh reads the RAM disk mounted as R: (banks of 64 KB from 0 on, as the demos).', 0
s_key_p:
        defb 'P      port 51h (the file, as the mzrview map) or EAh (the RAM disk)', 0
s_key_15:
        defb '1-5    1 to 5 x 512 bytes a frame, INIR of 256 bytes spread over it', 0
s_key_0:
        defb '0      all the time, INIR after INIR: a byte every 21 T (as the map)', 0
s_key_69:
        defb '6-9    all the time, INI a byte every 42, 34, 30 or 26 T (INIR: 21 T)', 0
s_key_m:
        defb 'M      the screen 640x200 or 320x200 (as the demos); ESC: 640x200 again', 0
s_key_sp:
        defb 'SPACE  start; any key stops it; ESC back', 0
s_now51:
        defb 'Now: port 51h (the file), ', 0
s_nowea:
        defb 'Now: port EAh (the RAM disk), ', 0
s_allt:
        defb 'all the time, INIR after INIR (a byte every 21 T)', 0
s_aframe:
        defb ' bytes a frame, INIR of 256 bytes spread over it', 0
s_every:
        defb 'all the time, INI a byte every ', 0
s_tstates:
        defb ' T', 0
s_stopped:
        defb 'Stopped.', 0
s_running:
        defb 'Running: watch the VGA image, try the HTTP of the card. Any key stops it.', 0
s_last:
        defb 'Last second: ', 0
s_bytes:
        defb ' bytes, ', 0
s_sofar:
        defb ' a frame. Read so far: ', 0
s_kb:
        defb ' KB.', 0
s_noopen:
        defb 'Cannot open the file at the cursor.', 0Dh
        defb 'For the port 51h choose a big file (an MZR image).', 0

tvals:                          ; 6-9: INI a byte every ... T (chunk: ch_ini42 .. ch_ini26)
        defb 42, 34, 30, 26
port:       defb 51h
spacing:    defb 0
scr320:     defb 0
rate:       defb 2
chunks:     defb 0
gap:        defw 0
bank:       defb 0
nchunk:     defb 0
sframes:    defb 0
vbl:        defb 0
tbytes:     defs 4
sbytes:     defs 4
lbuf:       defs 84
fpath:      defs 128

mod_end:
