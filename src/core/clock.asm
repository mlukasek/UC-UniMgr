; Clock: the time of the card's RTC shown at the right end of the title line. The RTC is read twice a second
; from the main loop (the card holds the Z80 in WAIT for a few microseconds); the display changes only when the
; second changes.

CLK_ROW     equ 0
CLK_COL     equ COLS-8          ; columns 72-79: ends as "Reboot" below it
CLK_PERIOD  equ 25              ; frames between two RTC reads

; ---- uc_rtc_time: read the time. Out: CF = 0 and clk_new = hours, minutes, seconds; CF = 1 on an error ----
uc_rtc_time:
        ld a,UC_RTCGETT
        out (UC_CMD),a
        call uc_status4
        and 82h
        cp 02h
        scf
        ret nz
        ld hl,clk_new
        ld bc,3*256+UC_DATA
        inir
        or a
        ret

; ---- clock_tick: every frame from the main loop ----
clock_tick:
        ld hl,clk_div
        dec (hl)
        ret p                   ; counts down to FFh
        ld (hl),CLK_PERIOD-1
        ld a,(uc_present)
        or a
        ret z
        ld a,(uc_stream)        ; a directory or file stream is open: leave the card alone
        or a
        ret nz
        call uc_rtc_time
        ret c
        ld hl,clk_new
        ld de,clk_time
        ld b,3
ct_cmp:
        ld a,(de)
        cp (hl)
        jr nz,ct_changed
        inc hl
        inc de
        djnz ct_cmp
        ret
ct_changed:
        ld hl,clk_new
        ld de,clk_time
        ld bc,3
        ldir
        call net_tick
        jp clock_draw

; ---- net_tick: every second (with the clock): the pictograms of the network and the cloud when they changed.
;      GETCONFIG STATUS every NET_PERIOD seconds, a Wi-Fi card's WIFISTATUS every second (1 byte). Only under the
;      browser: a module may use the card, and row 0 is its own ----
NET_COL     equ CLK_COL-3       ; two cells, one free before the clock
CLOUD_COL   equ NET_COL-3       ; two cells, one free before the network
MX_COL      equ CLOUD_COL-3     ; MemExt: two cells, one free before the cloud
GL_MEMEXT   equ 10h             ; the chip with P (PEHU), 12h with L (Luftner), two cells each
GL_CROSS    equ 04h             ; the cross over a pictogram, two cells (data/glyphs.txt)
GL_XEDGE    equ 0Eh             ; its edge: cleared first
NET_GRACE   equ 15              ; s after the start: LINK 0 blinks (the PHY link takes seconds after power-on)
GL_CLOUD    equ 0Ch             ; the cloud, two cells
NET_PERIOD  equ 5
NET_REC     equ WORK_AREA+380h  ; a GETCONFIG record (the browser leaves the work area free)

net_tick:
        call net_browser
        ret nz
        ld hl,net_grace         ; the seconds after the start (net_now: the cable blinks meanwhile)
        ld a,(hl)
        cp NET_GRACE
        jr nc,nt_cnt
        inc (hl)
nt_cnt:
        ld hl,net_cnt           ; GETCONFIG STATUS (LINK, RSSI) every NET_PERIOD seconds
        ld a,(hl)
        or a
        jr z,nt_status
        dec (hl)
        jr nt_state
nt_status:
        ld (hl),NET_PERIOD-1
        ld a,(uc_caps)
        and CAP_REV2
        call nz,net_status
nt_state:
        call net_now            ; C = the state now (Wi-Fi: WIFISTATUS every second)
        call cloud_now          ; B = the cloud's
        ld hl,net_state
        ld a,(hl)
        cp c
        jr nz,nt_new
        ld a,(cloud_state)
        cp b
        ret z
nt_new:
        ld (hl),c
        ld a,b
        ld (cloud_state),a
        ; fall through

; ---- net_draw: the pictograms of the network, the cloud and MemExt left of the clock (only the browser shows them).
;      Cursor and attribute kept ----
net_draw:
        call net_browser
        ret nz
        ld hl,(scr_col)
        push hl
        ld a,(scr_attr)
        push af
        ld a,(net_state)
        ld e,a
        ld d,0
        ld hl,net_glyphs
        add hl,de
        ld a,(hl)
        ld de,CLK_ROW*256+NET_COL
        call nd_pair
        ld a,(net_state)        ; 2 cable out, 3 Wi-Fi not connected: crossed out in red (mono white)
        sub 2
        cp 2
        call c,nd_cross
        ld a,(cloud_state)      ; 0 none, 1 the cloud
        or a
        jr z,nd_cloud
        ld a,GL_CLOUD
nd_cloud:
        ld de,CLK_ROW*256+CLOUD_COL
        call nd_pair
        ld a,(memext)           ; 0 none, 1 PEHU, 2 Luftner
        or a
        jr z,nd_mx
        add a,a
        add a,GL_MEMEXT-2
nd_mx:
        ld de,CLK_ROW*256+MX_COL
        call nd_pair
        pop af
        ld (scr_attr),a
        pop hl
        ld (scr_col),hl
        ret
net_glyphs:                     ; (data/glyphs.txt) none, wired up, wired down, Wi-Fi off (+ the cross), 1-3 bars
        defb 0, 02h, 02h, 0Ah, 06h, 08h, 0Ah

; nd_pair: at row D, column E the glyphs A and A + 1 (A = 0: two spaces), A_NORM. Keeps DE
nd_pair:
        ld c,a
        xor a                   ; A_NORM
        ld (scr_attr),a
        call scr_goto
        ld a,c
        or a
        jr nz,ndp_glyph
        ld a,' '
        call scr_putc
        ld a,' '
        jp scr_putc
ndp_glyph:
        call scr_putc
        ld a,c
        inc a
        jp scr_putc

; nd_cross: the cross in red (mono white) with a black edge over the two cells at row D, column E. Keeps DE
nd_cross:
        ld a,A_XCLR
        ld b,GL_XEDGE
        call ndc_two
        ld a,A_XRED
        ld b,GL_CROSS
ndc_two:
        ld (scr_attr),a
        call scr_goto
        ld a,b
        call scr_putc
        ld a,b
        inc a
        jp scr_putc

; cloud_now: B = the cloud's pictogram from STATUS CLOUD (the author: it blinks, is there or is not): OK the
; cloud (1), WAIT the cloud every other second (with a blinking network), FAIL, OFF or none nothing (0). Keeps C
cloud_now:
        ld b,0
        ld a,(net_cloud)        ; 0 OFF or none, 1 WAIT, 2 OK, 3 FAIL
        cp 2
        jr z,cn_on
        dec a
        ret nz
        ld a,(clk_time+2)       ; WAIT
        rrca
        ret c
cn_on:
        inc b
        ret

; net_browser: Z when the browser is the screen
net_browser:
        ld hl,(ui_base)
        ld de,br_repaint
        or a
        sbc hl,de
        ret

; net_status: GETCONFIG STATUS: net_link (LINK + 1: 1 down, 2 up; 0 none), net_rssi (RSSI without its sign, 0 none),
; net_cloud (CLOUD: 1 WAIT, 2 OK, 3 FAIL; 0 OFF or none)
net_status:
        xor a
        ld (net_link),a
        ld (net_rssi),a
        ld (net_cloud),a
        ld a,UC_GETCONFIG
        out (UC_CMD),a
        ld hl,s_np_status
        call uc_send_str
        call uc_status4
        rlca
        ret c
np_rec:
        call uc_status4
        and 04h                 ; status bit 2: a record is there
        ret z
        ld hl,NET_REC
        ld bc,80*256+UC_DATA
        inir
        ld hl,NET_REC
        ld de,s_np_link
        call str_eq
        jr nz,np_rssi
        ld a,(NET_REC+16)
        sub '0'-1
        ld (net_link),a
        jr np_rec
np_rssi:
        ld hl,NET_REC
        ld de,s_np_rssi
        call str_eq
        jr nz,np_cloud
        ld hl,NET_REC+16        ; "-51": the number after '-'
        ld a,(hl)
        cp '-'
        jr nz,np_rec
        ld b,0
np_dig:
        inc hl
        ld a,(hl)
        sub '0'
        jr c,np_num
        cp 10
        jr nc,np_num
        ld e,a
        ld a,b
        add a,a
        add a,a
        add a,b
        add a,a                 ; B * 10
        add a,e
        ld b,a
        jr np_dig
np_num:
        ld a,b
        ld (net_rssi),a
        jr np_rec
np_cloud:
        ld hl,NET_REC
        ld de,s_np_cloud
        call str_eq
        jr nz,np_rec
        ld hl,NET_REC+16        ; WAIT 1, OK 2, FAIL 3, OFF 0
        ld a,(hl)
        ld b,1
        cp 'W'
        jr z,np_cl
        ld b,3
        cp 'F'
        jr z,np_cl
        inc hl
        ld a,(hl)
        ld b,2
        cp 'K'
        jr z,np_cl
        ld b,0
np_cl:
        ld a,b
        ld (net_cloud),a
        jr np_rec

; net_now: C = the network's state: wired from LINK (0 after the start: blinking until the link comes up, at most
; NET_GRACE s, then the cross); Wi-Fi from WIFISTATUS 93h as MZPico's Explorer (3 connected: the bars from RSSI,
; none: all three; 0-2 starting, connecting: the fan blinking every second; 4, 5 disconnected, an error: the cross;
; 6 none), without WIFISTATUS from LINK
net_now:
        ld c,0
        ld a,(uc_caps)
        and CAP_WIFI
        jr nz,nn_wifi
        ld a,(net_link)         ; wired: 1 down, 2 up, 0 nothing known (no STATUS, fw 0.26)
        or a
        ret z
        inc c
        cp 2
        jr z,nn_up
        ld a,(net_grace)        ; down: blinking after the start, then the cross
        cp NET_GRACE
        jr c,nn_blink
        inc c
        ret
nn_up:
        ld a,NET_GRACE          ; it was up: from now on down = the cross
        ld (net_grace),a
        ret
nn_blink:                       ; C every other second, else nothing
        ld a,(clk_time+2)
        rrca
        ret nc
        ld c,0
        ret
nn_wifi:
        ld a,UC_WIFISTATUS
        out (UC_CMD),a
        call uc_status4
        and 82h
        cp 02h
        jr nz,nn_link
        in a,(UC_DATA)
        cp 3
        jr z,nn_bars
        cp 6
        ret nc                  ; no Wi-Fi
        ld c,3
        cp 4
        ret nc                  ; 4, 5: the cross
        ld c,6                  ; 0-2: the fan every other second
        jr nn_blink
nn_link:                        ; no WIFISTATUS: LINK
        ld a,UC_STORNO
        out (UC_CMD),a
        ld a,(net_link)
        or a
        ret z                   ; nothing known
        ld c,3
        dec a
        ret z                   ; LINK 0: the cross
nn_bars:                        ; connected: the bars from the RSSI (none: all three)
        ld c,6
        ld a,(net_rssi)
        or a
        ret z
        cp 61
        ret c                   ; -60 dBm or more: 3
        dec c
        cp 73
        ret c                   ; -72 dBm or more: 2
        dec c
        ret

s_np_status:
        defb 'STATUS', 0
s_np_link:
        defb 'LINK', 0
s_np_rssi:
        defb 'RSSI', 0
s_np_cloud:
        defb 'CLOUD', 0

; ---- clock_draw: the time at CLK_ROW, CLK_COL ("HH:MM:SS"), cursor and attribute kept ----
clock_draw:
        ld a,(uc_present)
        or a
        ret z
        ld de,clk_text
        ld a,(clk_time)
        call fmt_dec2
        ld a,':'
        ld (de),a
        inc de
        ld a,(clk_time+1)
        call fmt_dec2
        ld a,':'
        ld (de),a
        inc de
        ld a,(clk_time+2)
        call fmt_dec2
        xor a
        ld (de),a
        ld hl,(scr_col)
        push hl
        ld a,(scr_attr)
        push af
        ld a,A_REV
        ld (scr_attr),a
        ld de,CLK_ROW*256+CLK_COL
        call scr_goto
        ld hl,clk_text
        call scr_puts
        pop af
        ld (scr_attr),a
        pop hl
        ld (scr_col),hl
        ret
