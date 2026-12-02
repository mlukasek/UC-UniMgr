; Module VGM: the player of VGM files on the PSG of the MZ-800 (a viewer of the extension VGM: V, F3, CR; the author
; 2026-11-25: "VGM player ... zařadit jako viewer ... nějakou pěknou vizualizaci, ať to není jen nudné o hudbě, ale
; i o obrazu"). The MZ-800 has the SN76489 of the Sega Master System, the Game Gear, the BBC Micro: their VGM files
; play as they are (of others, e.g. the Mega Drive, only their PSG part).
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
;   - The file is read on into a ring of 16 KB (8000h-BFFFh, MF_DIRAREA), 512 bytes when there is room; a jump (the
;     loop, a big data block) opens it again at the offset (SEEK with the UC API rev 2, else read and dropped).
;   - Commands: 50h a PSG write, 61h, 62h, 63h, 7xh waits (44100 Hz samples), 66h the end (the loop once more, then
;     the end), 67h a data block skipped, the commands of other chips skipped by their length.
;   - The time: counter 1 of the 8253 (15611 Hz, as the keyboard driver): the music runs while its time is behind
;     the real time, so a drawing longer than a frame does not slow it.
;   - The tone dividers are made for the PSG clock of the MZ-800 (3546895 Hz): the VGM's clock (3579545 Hz on the
;     SMS) would play 16 cents low (p' = p * f / 65536, f from the two clocks).
;   - The picture (a font of the core with bar glyphs, API_FONT): the notes fall from the top in the colour of their
;     channel (HW scroll of rows 1-15, the shade by the volume), the keyboard below lights the keys played, the
;     meters of the four channels fall smoothly (eighths of a cell), the time and the progress, the GD3 tag.
; Keys: ESC back (the PSG silent), SPACE pause (and play again at the end), TAB the file as text (view).

        include "umx.inc"

        org MOD_BASE
        defb 'UMX', ABI
        defb MF_FILE+MF_VIEW+MF_DIRAREA, MENU_NONE, 0, 0     ; (a viewer: V, F3; the ring in 8000h-BFFFh)
        defw mod_end-MOD_BASE
        defw vg_run, vg_run
        defw 0
        defb 'VGM player'
        defs MOD_BASE+MH_EXTS-$
        defb 'VGM', 0, 0, 0, 0, 0, 0, 0, 0, 0
        defs MOD_BASE+MH_LEN-$

RING        equ 8000h
RSIZE       equ 4000h
RMASK       equ 3FFFh
GBUF        equ 6000h           ; the GD3 tag read (600 bytes)
GMAX        equ 600
MZCLK8      equ 13855           ; the PSG clock of the MZ-800 / 256 (3546895)
TICKS_F     equ 23199           ; 65536 * 15611 / 44100: a sample in 1/65536 of a step of counter 1
WF_TOP      equ 1               ; the falling notes: rows 1-15
WF_BOT      equ 15
KB_ROW      equ 16              ; the keyboard
LB_ROW      equ 17              ; the octaves
VU_ROW      equ 18              ; the meters: rows 18-21
INFO_ROW    equ 22
TIME_ROW    equ 23
NCOLS       equ 72              ; the notes MIDI 45 (A2) .. 116 (G#8), a column each
NOISE_COL   equ 74              ; the noise: columns 74-79
BAR_COL     equ 12              ; the meters: their bar from here, BAR_W cells
BAR_W       equ 40
RC_MAX      equ 48              ; the commands a turn at most
WF_STEP     equ 960
DRAW_T      equ 156             ; a part of the picture every 10 ms at most
VU_FALL     equ 16              ; the meters fall by 2 cells a turn (60 ms)             ; a row of the falling notes every 960 steps (61 ms)
GL_FULL     equ 08h
GL_DARK     equ 10h             ; 11h-18h: the same in the raster of 0B2h (the noise, the progress)
PB_COL      equ 30              ; the progress: row 23, columns 30-79
PB_W        equ 50             ; the bar glyphs 01h-08h: 1/8 .. 8/8 of a cell from the left

; ---- vg_run: HL = full path, B = flags ----
vg_run:
        bit 0,b
        jr z,vg_file
        ld hl,s_nofile
        jp API_MSG
vg_file:
        ld (path),hl
        call API_INFO           ; SEEK with the UC API rev 2
        ld de,CI_CAPS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        and CAP_REV2
        ld (seekok),a
        ld hl,zero32            ; the header
        call open_at
        jp c,vg_err
        ld hl,fsize
        call API_FSIZE
        ld hl,hdr
        ld bc,256
        call API_FREAD
        call API_FCLOSE
        ld hl,hdr               ; "Vgm "
        ld de,s_magic
        ld b,4
vf_magic:
        ld a,(de)
        cp (hl)
        jp nz,vg_notvgm
        inc hl
        inc de
        djnz vf_magic
        ld hl,(hdr+0Ch)         ; the SN76489 clock (bits 30, 31: T6W28, dual)
        ld de,(hdr+0Eh)
        ld a,d
        and 3Fh
        ld d,a
        or e
        or h
        or l
        jp z,vg_nopsg
        ld l,h                  ; clock / 256 (16 bits)
        ld h,e
        ld (clk8),hl
        call clock_f
        ld hl,(hdr+34h)         ; the data: 34h + its offset (version 1.50 and newer, not 0), else 40h
        ld de,(hdr+36h)
        ld a,(hdr+09h)          ; (the version 1.xx: hdr+8 = xx BCD, hdr+9 = 1)
        or a
        jr z,vf_d40
        ld a,(hdr+08h)
        cp 50h
        jr c,vf_d40
        ld a,h
        or l
        or d
        or e
        jr z,vf_d40
        ld bc,34h
        add hl,bc
        jr nc,vf_dset
        inc de
        jr vf_dset
vf_d40:
        ld hl,40h
        ld de,0
vf_dset:
        ld (dstart),hl
        ld (dstart+2),de
        ld hl,(hdr+1Ch)         ; the loop: 1Ch + its offset (0: none)
        ld de,(hdr+1Eh)
        ld a,h
        or l
        or d
        or e
        jr z,vf_noloop
        ld bc,1Ch
        add hl,bc
        jr nc,vf_loop
        inc de
vf_loop:
        ld a,1
vf_noloop:
        ld (hasloop),a
        ld (lstart),hl
        ld (lstart+2),de
        call gd3_read
        ld hl,hdr+18h           ; the length: all the samples (+ the loop once more)
        ld de,tmp32
        call cpy32
        ld a,(hasloop)
        or a
        jr z,vf_len
        ld hl,hdr+20h
        ld de,tmp32
        call add32
vf_len:
        ld hl,tmp32
        call secs_of
        ld (tsecs),hl
        call font_make
        call notes_make
        ld hl,pl_repaint
        call API_BASE
; ---- the playing ----
pl_start:
        call psg_quiet
        call play_init
        call pl_repaint
pl_loop:
        call refill
        call time_now
        ld a,(paused)
        or a
        jr nz,pl_draw
        ld a,(ended)
        or a
        jr nz,pl_draw
        call run_cmds
pl_draw:
        call draw_step
        call API_KEY_NOW
        jr z,pl_loop
        jr c,pl_special
        cp 1Bh
        jr z,pl_quit
        cp ' '
        jr z,pl_space
        cp 09h
        jr z,pl_tab
        or 20h                  ; T, t: the original pitch on or off
        cp 't'
        jr z,pl_tune
        jr pl_loop
pl_tune:
        ld a,(ptype)
        dec a
        jr nz,pl_loop           ; (only a retuned one)
        ld a,(fcorr)
        xor 1
        ld (fcorr),a
        call retune
        call draw_clock
        jr pl_loop
pl_special:
        cp K_STAB
        jr z,pl_tab
        jr pl_loop
pl_space:
        ld a,(ended)            ; at the end: from the start again
        or a
        jr nz,pl_again
        ld a,(paused)
        xor 1
        ld (paused),a
        jr z,pl_resume
        call psg_quiet
        call draw_state
        jr pl_loop
pl_resume:
        call psg_restore
        call draw_state
        jr pl_loop
pl_again:
        call API_FCLOSE
        jp pl_start
pl_tab:
        call pl_close
        call vw_text            ; the file as text (the module view)
        ret
pl_quit:
pl_close:
        call psg_quiet
        call API_FCLOSE
        ld hl,0
        call API_FONT
        ret
vg_err:
        ld hl,s_err
        jp API_MSG
vg_notvgm:
        ld hl,s_notvgm
        jp API_MSG
vg_nopsg:
        ld hl,s_nopsg
        jp API_MSG

; play_init: the data from its start, the times 0, the PSG state empty
play_init:
        xor a
        ld (paused),a
        ld (ended),a
        ld (looped),a
        ld (latched),a
        ld hl,0
        ld (secs),hl
        ld (shown),hl
        ld (mfrac),hl
        ld hl,mtick
        call clr32
        ld hl,rtick
        call clr32
        ld hl,per               ; the dividers 0, the volumes off (15)
        ld b,6
pi_per:
        ld (hl),0
        inc hl
        djnz pi_per
        ld hl,vol
        ld b,4
pi_vol:
        ld (hl),0Fh
        inc hl
        djnz pi_vol
        xor a
        ld (noise),a
        ld hl,kbcol
        ld b,3
pi_kb:
        ld (hl),0FFh
        inc hl
        djnz pi_kb
        call kt_now
        ld (tlast),hl
        ld (twf),hl
        ld (tdraw),hl
        ld hl,dstart
        jp seek_to

; ---- the file: the ring ----
; seek_to: the data from the file offset (HL: 4 bytes): opened there, the ring empty
seek_to:
        push hl
        call API_FCLOSE
        pop hl
        push hl
        ld de,fpos
        call cpy32
        pop hl
        call open_at
        ld hl,0
        ld (rpos),hl
        ld (avail),hl
        ret nc
        ld a,1                  ; (cannot: the end)
        ld (ended),a
        ret

; refill: 512 bytes more into the ring when there is room and the file goes on
refill:
        ld hl,RSIZE-512
        ld de,(avail)
        or a
        sbc hl,de
        ret c
        ld hl,fsize             ; left = fsize - fpos
        ld de,tmp32
        call cpy32
        ld hl,fpos
        ld de,tmp32
        call sub32
        ret c
        ld hl,(tmp32+2)
        ld a,h
        or l
        ld bc,512
        jr nz,rf_n
        ld hl,(tmp32)
        ld a,h
        or l
        ret z
        sbc hl,bc
        jr nc,rf_n
        ld bc,(tmp32)
rf_n:
        ld hl,(rpos)            ; the write position, at most to the ring's end
        ld de,(avail)
        add hl,de
        ld a,h
        and high RMASK
        ld h,a
        push hl
        ld de,RSIZE
        ex de,hl
        or a
        sbc hl,de               ; RSIZE - w
        sbc hl,bc
        jr nc,rf_fits
        add hl,bc
        ld b,h
        ld c,l
rf_fits:
        pop hl
        ld de,RING
        add hl,de
        push bc
        call API_FREAD
        pop bc
        ld hl,(avail)
        add hl,bc
        ld (avail),hl
        ld h,b
        ld l,c
        ld de,fpos
        jp add_hl32

; getb: A = the next byte of the data. CF = 1 at the end of the file
getb:
        ld hl,(avail)
        ld a,h
        or l
        jr nz,gb_have
        call refill
        ld hl,(avail)
        ld a,h
        or l
        scf
        ret z
gb_have:
        dec hl
        ld (avail),hl
        ld hl,(rpos)
        ld de,RING
        add hl,de
        ld a,(hl)
        ld hl,(rpos)
        inc hl
        push af
        ld a,h
        and high RMASK
        ld h,a
        pop af
        ld (rpos),hl
        or a
        ret

; skip_n: B bytes of the data away. CF = 1 at the end
skip_n:
        push bc
        call getb
        pop bc
        ret c
        djnz skip_n
        ret

; ---- the time ----
; kt_now: HL = counter 1 of the 8253 (counts down, 15611 Hz). Keeps BC, DE
kt_now:
        ld a,40h                ; latch counter 1
        out (P_PIT_CTL),a
        in a,(P_PIT0+1)
        ld l,a
        in a,(P_PIT0+1)
        ld h,a
        ret

; time_now: rtick += the steps since the last time (not while paused)
time_now:
        call kt_now
        ex de,hl
        ld hl,(tlast)
        ld (tlast),de
        or a
        sbc hl,de               ; (counting down: last - now)
        ld a,(paused)           ; (paused, at the end: the time stands)
        ld b,a
        ld a,(ended)
        or b
        ret nz
        ld de,rtick
        jp add_hl32

; secs_now: secs = the seconds played (rtick / 15611)
secs_now:
        ld hl,(rtick)
        ld de,(rtick+2)
        ld bc,15611
        call div32_16
        ld (secs),hl
        ret

; ---- the commands ----
; run_cmds: the commands due (the music's time not ahead of the real time: checked after each wait), at most RC_MAX a
; call: with a file denser than the CPU can play the music lags, but the picture and the keys go on
run_cmds:
        ld a,RC_MAX
        ld (budget),a
rc_due:
        ld hl,mtick             ; mtick > rtick: not yet
        ld de,rtick
        call cmp32_de_hl        ; CF = rtick < mtick
        ret c
rc_next:
        ld hl,budget
        dec (hl)
        ret z
        call getb
        jp c,rc_end
        cp 50h
        jr z,rc_psg
        cp 61h
        jr z,rc_wait
        cp 62h
        jp z,rc_60
        cp 63h
        jp z,rc_50
        cp 66h
        jp z,rc_end
        cp 67h
        jp z,rc_block
        ld c,a
        and 0F0h
        cp 70h
        jr z,rc_short
        cp 80h
        jp z,rc_dac
        ld a,c                  ; the commands of other chips: skipped by their length
        ld b,1
        cp 30h
        jr c,rc_unknown
        cp 40h
        jr c,rc_skip
        ld b,2
        cp 4Fh
        jr z,rc_skip1
        cp 60h
        jr c,rc_skip
        cp 90h
        jr c,rc_unknown
        cp 96h
        jr c,rc_stream
        cp 0A0h
        jr c,rc_unknown
        cp 0C0h
        jr c,rc_skip
        ld b,3
        cp 0E0h
        jr c,rc_skip
        ld b,4
rc_skip:
        call skip_n
        jp c,rc_end
        jr rc_next
rc_skip1:
        ld b,1
        jr rc_skip
rc_stream:                      ; 90h-95h: 4, 4, 5, 10, 1, 4
        sub 90h
        ld e,a
        ld d,0
        ld hl,stream_len
        add hl,de
        ld b,(hl)
        jr rc_skip
rc_unknown:                     ; (do not guess: the end)
        jp rc_end
rc_psg:
        call getb
        jp c,rc_end
        call psg_out
        jp rc_next
rc_wait:
        call getb
        jp c,rc_end
        ld l,a
        push hl
        call getb
        pop hl
        jp c,rc_end
        ld h,a
        jr rc_waithl
rc_60:
        ld hl,w60
        jr rc_waitc
rc_50:
        ld hl,w50
rc_waitc:
        call wait_c
        jp rc_due
rc_short:                       ; 7xh: x + 1 samples
        ld a,c
        and 0Fh
rc_wtab:
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,w7n
        add hl,de
        jr rc_waitc
rc_dac:                         ; 8xh: YM2612 DAC + a wait of x (the DAC is not here)
        ld a,c
        and 0Fh
        jp z,rc_next
        dec a
        jr rc_wtab
rc_waithl:
        call wait_hl
        jp rc_due
rc_block:                       ; 67h 66h tt ssssssss: a data block skipped
        call getb               ; (66h)
        jp c,rc_end
        call getb               ; tt
        jp c,rc_end
        ld b,4
        ld hl,bsize
rb_size:
        push hl
        push bc
        call getb
        pop bc
        pop hl
        jp c,rc_end
        ld (hl),a
        inc hl
        djnz rb_size
        call skip32
        jp rc_next
rc_end:                         ; the end: the loop once more, then quiet
        ld a,(hasloop)
        or a
        jr z,re_stop
        ld a,(looped)
        or a
        jr nz,re_stop
        inc a
        ld (looped),a
        ld hl,lstart
        call seek_to
        ld a,(ended)
        or a
        ret nz
        call draw_state
        jp rc_next
re_stop:
        ld a,1
        ld (ended),a
        call psg_quiet
        ld hl,vol               ; the picture silent too: the notes fall away, the meters down, the keys off (the
        ld b,4                  ; author 2026-11-25: the last notes stood in full columns)
rs_vol:
        ld (hl),0Fh
        inc hl
        djnz rs_vol
        jp draw_state

; skip32: bsize bytes of the data away: from the ring, else by opening the file further on
skip32:
        ld hl,(bsize+2)         ; within the ring?
        ld a,h
        or l
        jr nz,sk_file
        ld hl,(bsize)
        ld de,(avail)
        or a
        sbc hl,de
        jr nc,sk_file
        ld hl,(bsize)           ; yes
        ld de,(rpos)
        add hl,de
        ld a,h
        and high RMASK
        ld h,a
        ld (rpos),hl
        ld hl,(avail)
        ld de,(bsize)
        or a
        sbc hl,de
        ld (avail),hl
        ret
sk_file:                        ; the file offset of the next data byte = fpos - avail, + bsize
        ld hl,(avail)
        ld (tmp2),hl
        ld hl,0
        ld (tmp2+2),hl
        ld hl,fpos
        ld de,tmp3
        call cpy32
        ld hl,tmp2
        ld de,tmp3
        call sub32
        ld hl,bsize
        ld de,tmp3
        call add32
        ld hl,tmp3
        jp seek_to

; wait_hl: HL samples: the music's time on (mtick, mfrac += HL * TICKS_F)
wait_hl:
        ld de,TICKS_F
        call mul16              ; DEHL = HL * TICKS_F
wh_add:
        ld bc,(mfrac)
        add hl,bc
        ld (mfrac),hl
        ld hl,(mtick)
        adc hl,de
        ld (mtick),hl
        ret nc
        ld hl,(mtick+2)
        inc hl
        ld (mtick+2),hl
        ret
; wait_c: the wait of the constant at HL (4 bytes: n * TICKS_F)
wait_c:
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex de,hl                ; HL = its low word, DE = its high word
        jr wh_add

; ---- the PSG ----
; psg_out: a byte for the SN76489 (A), the tone dividers made for the clock of the MZ-800
psg_out:
        bit 7,a
        jr z,po_data
        ld c,a                  ; latch: the register (channel x 2 + type)
        rrca
        rrca
        rrca
        rrca
        and 07h
        ld (latched),a
        ld b,a
        bit 0,a
        jp nz,po_vol
        cp 6
        jp z,po_noise
        ld a,b                  ; tone: its low 4 bits
        rrca
        and 03h
        call per_ptr
        ld a,c
        and 0Fh
        ld b,a
        ld a,(hl)
        and 0F0h
        or b
        ld (hl),a
        call peek_hi            ; (its data byte next, as the drivers write them: taken now, one write to the PSG)
        jr po_tone
po_data:
        ld c,a
        ld a,(latched)
        ld b,a
        bit 0,a
        jr nz,po_vol
        cp 6
        jr z,po_noise
        ld a,b                  ; tone: its high 6 bits
        rrca
        and 03h
        call per_ptr
        call merge_hi
po_tone:                        ; the divider of the channel latched, made for the MZ-800, to the PSG
        ld a,(latched)
        rrca
        and 03h
        ld (pch),a
        call per_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl                ; HL = the divider of the VGM
        ld a,(fcorr)
        or a
        jr z,po_out
        add hl,hl               ; the table of the corrected ones
        ld de,CT_HI*256
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
po_out:
        ld (cur_p),hl
        ld a,(pch)              ; 1cc0 llll
        rrca
        rrca
        rrca
        or 80h
        ld b,a
        ld a,l
        and 0Fh
        or b
        out (P_PSG),a
        ld a,l                  ; 00hh hhhh
        srl h
        rra
        srl h
        rra
        srl h
        rra
        srl h
        rra
        and 3Fh
        out (P_PSG),a
        ld a,(pch)              ; for the picture: its corrected divider
        add a,a
        ld e,a
        ld d,0
        ld hl,cper
        add hl,de
        ld de,(cur_p)
        ld (hl),e
        inc hl
        ld (hl),d
        ret
po_vol:                         ; a volume: as it is (the latch or a data byte of it)
        ld a,c
        out (P_PSG),a
        ld a,b
        rrca
        and 03h
        ld e,a
        ld d,0
        ld hl,vol
        add hl,de
        ld a,c
        and 0Fh
        ld (hl),a
        ret
po_noise:
        ld a,c
        out (P_PSG),a
        and 07h
        ld (noise),a
        ret

; merge_hi: the divider at HL (per) gets the high 6 bits of the data byte C
merge_hi:
        ld a,c                  ; per = (data & 3Fh) << 4 | (per & 0Fh)
        and 3Fh
        ld b,a
        ld a,(hl)
        and 0Fh
        ld e,a
        ld a,b
        rlca
        rlca
        rlca
        rlca
        ld d,a
        and 0F0h
        or e
        ld (hl),a
        inc hl
        ld a,d
        and 03h
        ld (hl),a
        ret

; peek_hi: the next command is 50h with a data byte (bit 7 = 0): taken from the ring, its bits to the divider at HL
peek_hi:
        ld de,(avail)
        ld a,d
        or a
        jr nz,ph_two
        ld a,e
        cp 2
        ret c
ph_two:
        push hl
        ld hl,(rpos)
        ld de,RING
        add hl,de
        ld a,(hl)
        cp 50h
        jr nz,ph_no
        ld hl,(rpos)
        inc hl
        ld a,h
        and high RMASK
        ld h,a
        add hl,de
        ld a,(hl)
        bit 7,a
        jr nz,ph_no
        ld c,a                  ; taken: rpos + 2, avail - 2
        ld hl,(rpos)
        inc hl
        inc hl
        ld a,h
        and high RMASK
        ld h,a
        ld (rpos),hl
        ld hl,(avail)
        dec hl
        dec hl
        ld (avail),hl
        pop hl
        jr merge_hi
ph_no:
        pop hl
        ret

; per_ptr: HL = per + A * 2
per_ptr:
        add a,a
        ld e,a
        ld d,0
        ld hl,per
        add hl,de
        ret

; psg_quiet: all four channels silent
psg_quiet:
        ld a,9Fh
        out (P_PSG),a
        ld a,0BFh
        out (P_PSG),a
        ld a,0DFh
        out (P_PSG),a
        ld a,0FFh
        out (P_PSG),a
        ret

; psg_restore: the volumes again (after a pause)
psg_restore:
        ld hl,vol
        ld c,90h
        ld b,4
pr_ch:
        ld a,(hl)
        or c
        out (P_PSG),a
        inc hl
        ld a,c
        add a,20h
        ld c,a
        djnz pr_ch
        ret

; clock_f: ffac = 65536 * MZCLK8 / clk8 (the VGM's clock / 256); no correction when it is about the same
clock_f:
        xor a
        ld (fcorr),a
        ld (ptype),a
        ld hl,(clk8)            ; the same clock (an SMS of PAL): none
        ld de,MZCLK8
        or a
        sbc hl,de
        jr z,cf_none
        ld a,2
        ld (ptype),a
        jr c,cf_none            ; (slower than the MZ: the dividers would grow past 10 bits now and then)
        ld a,1
        ld (ptype),a
        ld hl,MZCLK8            ; DEHL = MZCLK8 * 65536 / clk8: 32/16 division
        ld de,0
        ex de,hl                ; DE:HL = MZCLK8:0000
        ld bc,(clk8)
        call div32_16           ; HL = the quotient (fits 16 bits: clk8 > MZCLK8)
        ld (ffac),hl
        ld a,1
        ld (fcorr),a
        ld ix,CT_HI*256         ; the table: CT_HI * 256 + 2 * p = the divider p made for the MZ-800, p * f / 65536
        ld (ix+0),0             ; (1-1023; 0 stays 0): the sum p * f grows by f a step
        ld (ix+1),0
        inc ix
        inc ix
        ld de,(ffac)            ; the sum: high word HL, low word DE
        ld hl,0
cf_tab:
        push hl
        ld a,h                  ; at most 1023
        cp 4
        jr c,cf_max
        ld hl,1023
cf_max:
        ld a,h                  ; at least 1
        or l
        jr nz,cf_st
        inc l
cf_st:
        ld (ix+0),l
        ld (ix+1),h
        pop hl
        inc ix
        inc ix
        ex de,hl
        ld bc,(ffac)
        add hl,bc
        ex de,hl
        jr nc,cf_nc
        inc hl
cf_nc:
        push ix
        pop bc
        ld a,b
        cp CT_HI+8
        jr c,cf_tab
cf_none:
        ret

; notes_make: the table NT_HI * 256 + p = the column of the note of the divider p (1-1023, as played), 0FFh out of
; the range: bound[k] >= p > bound[k + 1] is the column k
notes_make:
        ld hl,NT_HI*256
        ld de,NT_HI*256+1
        ld bc,1023
        ld (hl),0FFh
        ldir
        ld ix,bounds+2          ; IX -> bound[k + 1]
        ld c,0                  ; k
nm_col:
        ld e,(ix+0)             ; p from bound[k + 1] + 1
        ld d,(ix+1)
        inc de
        ld l,(ix-2)             ; to bound[k] (at most 1023)
        ld h,(ix-1)
        ld a,h
        cp 4
        jr c,nm_hi
        ld hl,1023
nm_hi:
        push hl                 ; the count: bound[k] - p + 1
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld a,l
        pop hl
        ex de,hl                ; HL = p
        ld de,NT_HI*256
        add hl,de
        ld e,a                  ; BE = the count
nm_p:
        ld (hl),c
        inc hl
        dec e
        jr nz,nm_p
        ld a,b
        or a
        jr z,nm_next
        dec b
        jr nm_p
nm_next:
        inc ix
        inc ix
        inc c
        ld a,c
        cp NCOLS
        jr c,nm_col
        ret

; ---- arithmetic ----
; mul16: DEHL = HL * DE (unsigned)
mul16:
        ld b,h
        ld c,l
        ld hl,0
        ld a,16
m16_loop:
        add hl,hl
        rl e
        rl d
        jr nc,m16_no
        add hl,bc
        jr nc,m16_no
        inc de
m16_no:
        dec a
        jr nz,m16_loop
        ret

; div32_16: HL = DE:HL / BC (the quotient fits 16 bits). Uses A
div32_16:
        ld a,16
d32_loop:
        add hl,hl               ; DE:HL << 1, the quotient bit into L
        rl e
        rl d
        jr c,d32_sub            ; (the remainder overflowed: subtract anyway)
        push hl
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        pop hl
        jr c,d32_back
        inc l
        jr d32_next
d32_back:
        ex de,hl
        add hl,bc
        ex de,hl
        jr d32_next
d32_sub:
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        inc l
d32_next:
        dec a
        jr nz,d32_loop
        ret

; secs_of: HL = the samples at (HL: 4 bytes) / 44100
secs_of:
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex de,hl                ; DE:HL
        ld bc,44100
        jp div32_16

; ---- the GD3 tag: the track, the game, the system, the author (English, UTF-16 as Latin 1: others '?') ----
gd3_read:
        xor a
        ld (g_track),a
        ld (g_game),a
        ld (g_sys),a
        ld (g_auth),a
        ld hl,(hdr+14h)         ; 14h + its offset (0: none)
        ld de,(hdr+16h)
        ld a,h
        or l
        or d
        or e
        ret z
        ld bc,14h
        add hl,bc
        jr nc,gr_set
        inc de
gr_set:
        ld (tmp32),hl
        ld (tmp32+2),de
        ld hl,tmp32
        call open_at
        ret c
        ld hl,GBUF
        ld bc,GMAX
        call API_FREAD
        call API_FCLOSE
        ld hl,GBUF              ; "Gd3 "
        ld a,(hl)
        cp 'G'
        ret nz
        ld hl,GBUF+12           ; the strings
        ld de,g_track
        call gd3_str            ; the track (English)
        call gd3_skip           ; (Japanese)
        ld de,g_game
        call gd3_str
        call gd3_skip
        ld de,g_sys
        call gd3_str
        call gd3_skip
        ld de,g_auth
        jp gd3_str

; gd3_str: the UTF-16 string at HL to DE (at most 39 characters), HL past its 0000h
gd3_str:
        ld b,39
gs_char:
        call gd3_end
        ret nc
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        or a                    ; 0000h: its end
        jr nz,gs_put
        inc c
        dec c
        jr z,gs_done
gs_put:
        inc c                   ; past Latin 1: '?'
        dec c
        jr z,gs_lat
        ld a,'?'
gs_lat:
        cp 20h
        jr nc,gs_ok
        ld a,' '
gs_ok:
        cp 80h                  ; (the font is CP852: letters past ASCII as '?')
        jr c,gs_store
        ld a,'?'
gs_store:
        inc b
        dec b
        jr z,gs_char            ; (too long: dropped)
        ld (de),a
        inc de
        dec b
        jr gs_char
gs_done:
        xor a
        ld (de),a
        ret
gd3_skip:
        ld de,gtrash
        jr gd3_str
; gd3_end: CF = 1 while HL is inside the buffer
gd3_end:
        push hl
        push de
        ld de,GBUF+GMAX-1
        or a
        sbc hl,de
        pop de
        pop hl
        ret

; ---- the picture ----
; font_make: the core's font with the bar glyphs 01h-08h (k/8 of a cell from the left) at SF_HI
font_make:
        ld hl,UMX_FONT
        ld de,SF_HI*256
        ld bc,800h
        ldir
        ld c,1                  ; the glyph
        ld b,1                  ; its pixels: (1 << k) - 1
fm_glyph:
        ld a,b
        ld d,SF_HI
        ld e,c
        ld l,8
fm_line:
        ld (de),a
        inc d
        dec l
        jr nz,fm_line
        sla b
        set 0,b
        inc c
        ld a,c
        cp 9
        jr c,fm_glyph
        ld c,GL_DARK+1          ; 11h-18h: the same widths in the raster of the dark shade (0B2h): the noise's meter
        ld b,1                  ; and the progress, a step darker than white (the author 2026-11-25: the noise ran
fm_dark:                        ; into the white channel above it, the progress into the key line below it)
        ld d,SF_HI
        ld l,8
fm_dline:
        ld e,0B2h
        ld a,(de)
        and b
        ld e,c
        ld (de),a
        inc d
        dec l
        jr nz,fm_dline
        sla b
        set 0,b
        inc c
        ld a,c
        cp GL_DARK+9
        jr c,fm_dark
        ld hl,sf_tab
        ld a,SF_HI
        ld b,8
fm_tab:
        ld (hl),a
        inc hl
        inc a
        djnz fm_tab
        ret

; pl_repaint: the whole screen (also below windows: API_BASE)
pl_repaint:
        ld hl,sf_tab
        call API_FONT
        call API_CLS
        ld de,WF_TOP*256+WF_BOT ; (after API_CLS: it ends the area)
        call API_SCROLL_AREA
        ld hl,disp              ; nothing shown: the meters, their names, the falling notes
        ld b,8
rp_disp:
        ld (hl),0
        inc hl
        djnz rp_disp
        ld hl,vname
        ld b,4
rp_name:
        ld (hl),0FEh
        inc hl
        djnz rp_name
        ld hl,wf_hist
        ld b,4*(WF_BOT-WF_TOP+1)
rp_wf:
        ld (hl),0FFh
        inc hl
        djnz rp_wf
        xor a
        ld (wf_pos),a
        call draw_title
        call draw_keys          ; the keyboard, the octaves
        call draw_labels
        call draw_info
        call draw_state
        xor a
        ld (step),a
        ld hl,kbcol             ; (the keys played: drawn again)
        ld b,3
rp_kb:
        ld (hl),0FFh
        inc hl
        djnz rp_kb
        call draw_clock
        ld de,lbuf              ; the keys line (T only for a retuned one)
        ld hl,s_keys
        call API_STRCPY
        ld a,(ptype)
        dec a
        jr nz,rp_keys
        ld hl,s_keys_t
        call API_STRCPY
rp_keys:
        ld de,24*256
        call API_GOTO
        ld a,A_REV
        call API_ATTR
        ld hl,lbuf
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; draw_clock: right of the meters, right-aligned (the author 2026-11-25: not in brackets after the name): the clock
; of the VGM's chip (row 18: "NTSC 3.58 MHz", "PAL 3.55 MHz", else the MHz) and "[x] Pitch correction" (row 19): an
; NTSC file retuned for the PSG of the MZ-800 (T switches it off: 16 cents, about 1 % lower), a PAL one has the
; clock of the MZ-800: "No correction needed"
draw_clock:
        ld hl,(clk8)            ; NTSC: 3579545 Hz (13982 x 256), PAL: 3546893 Hz (13855 x 256), 8 either side
        ld de,13974
        or a
        sbc hl,de
        jr c,dc_pal
        ld de,17
        sbc hl,de
        ld hl,s_ntsc
        jr c,dc_name
dc_pal:
        ld hl,(clk8)
        ld de,13847
        or a
        sbc hl,de
        jr c,dc_none
        ld de,17
        sbc hl,de
        ld hl,s_pal
        jr c,dc_name
dc_none:
        ld hl,s_mhz+4           ; (the empty string)
dc_name:
        ld de,lbuf
        call API_STRCPY
        push de                 ; the MHz: (clk8 * 256 + 5000) / 10000 hundredths
        ld hl,(clk8)
        ld de,256
        call mul16
        ld bc,5000
        add hl,bc
        jr nc,dc_round
        inc de
dc_round:
        ld bc,10000
        call div32_16
        ld c,100
        call API_DIV8           ; HL = the MHz, A = the hundredths
        pop de
        ld b,a
        ld a,l
        add a,'0'
        ld (de),a
        inc de
        ld a,'.'
        ld (de),a
        inc de
        ld a,b
        ld c,'0'-1
dc_ten:
        inc c
        sub 10
        jr nc,dc_ten
        add a,10+'0'
        ex de,hl
        ld (hl),c
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        ld hl,s_mhz
        call API_STRCPY
        ld a,VU_ROW
        call put_right
        ld de,lbuf              ; the pitch (the author: "Original pitch" did not say whether it is recalculated)
        ld hl,s_nocorr
        ld a,(ptype)
        or a
        jr z,dc_cor             ; (the clock of the MZ-800: nothing to correct)
        ld hl,s_chk_on
        cp 2
        jr z,dc_off
        ld a,(fcorr)
        or a
        jr nz,dc_chk
dc_off:
        ld hl,s_chk_off
dc_chk:
        call API_STRCPY
        ld hl,s_corr
dc_cor:
        call API_STRCPY
        ld a,VU_ROW+1
; put_right: lbuf in yellow at the right end of the row A
put_right:
        ld d,a
        ld hl,lbuf
        ld e,80
pr_len:
        ld a,(hl)
        or a
        jr z,pr_go
        inc hl
        dec e
        jr pr_len
pr_go:
        call API_GOTO
        ld a,A_HI
        call API_ATTR
        ld hl,lbuf
        call API_PUTS
        ld a,A_NORM
        jp API_ATTR

; retune: the dividers of the three tone channels to the PSG again (after T)
retune:
        ld a,(latched)
        push af
        xor a
rt_ch:
        ld (rtch),a
        add a,a                 ; (its tone register: the channel x 2)
        ld (latched),a
        call po_tone
        ld a,(rtch)
        inc a
        cp 3
        jr c,rt_ch
        pop af
        ld (latched),a
        ret

draw_title:                     ; row 0: the track, the game (to column 70; the clock right)
        ld de,0
        call API_GOTO
        ld a,A_REV
        call API_ATTR
        ld de,lbuf
        ld hl,s_vgm
        call API_STRCPY
        ld hl,g_track
        ld a,(hl)
        or a
        jr nz,dt_track
        ld hl,(path)
        push de
        call last_name
        pop de
dt_track:
        call API_STRCPY
        ld a,(g_game)
        or a
        jr z,dt_put
        ld hl,s_dash
        call API_STRCPY
        ld hl,g_game
        call API_STRCPY
dt_put:
        ld hl,lbuf
        ld b,71
        call API_PUTSN
        ld a,A_NORM
        call API_ATTR
        jp API_CLOCK

draw_keys:                      ; row 16: the keys (white full, black half), row 17: C2 C3 ... at the Cs
        ld b,0
dk_key:
        push bc
        ld d,KB_ROW
        ld e,b
        call API_GOTO
        ld a,b
        call key_glyph
        call API_PUTC
        pop bc
        inc b
        ld a,b
        cp NCOLS
        jr c,dk_key
        ld b,0
dk_oct:                         ; the Cs: columns 3, 15, 27, ... (MIDI 48 = C3)
        ld a,b
        add a,3
        cp NCOLS
        ret nc
        push bc
        ld e,a
        ld d,LB_ROW
        call API_GOTO
        ld a,A_HI
        call API_ATTR
        ld a,'C'
        call API_PUTC
        pop bc
        push bc
        ld a,b                  ; the octave: 3 + column / 12
        ld c,0
dk_o:
        sub 12
        jr c,dk_od
        inc c
        jr dk_o
dk_od:
        ld a,c
        add a,'3'
        call API_PUTC
        ld a,A_NORM
        call API_ATTR
        pop bc
        ld a,b
        add a,12
        ld b,a
        jr dk_oct

; key_glyph: A = the glyph of the key of the column A (white: a full block, black: the lower half)
key_glyph:
        add a,9                 ; MIDI 45 = A: semitone (col + 9) mod 12
dg_mod:
        sub 12
        jr nc,dg_mod
        add a,12
        ld e,a
        ld d,0
        ld hl,black
        add hl,de
        ld a,(hl)
        or a
        ld a,0DBh               ; (white: a full block)
        ret z
        ld a,0DCh               ; (black: its lower half white, black keys are at the back)
        ret

draw_labels:                    ; the meters' labels
        ld b,0
dl_row:
        push bc
        ld a,b
        add a,VU_ROW
        ld d,a
        ld e,0
        call API_GOTO
        ld a,b
        call ch_attr
        call API_ATTR
        pop bc
        push bc
        ld a,b
        cp 3
        ld hl,s_noise
        jr z,dl_put
        add a,'1'
        ld (s_ch+1),a
        ld hl,s_ch
dl_put:
        call API_PUTS
        ld a,A_NORM
        call API_ATTR
        pop bc
        inc b
        ld a,b
        cp 4
        jr c,dl_row
        ret

draw_info:                      ; row 22: the system, the author
        ld de,INFO_ROW*256
        call API_GOTO
        ld a,A_HI
        call API_ATTR
        ld de,lbuf
        ld hl,g_sys
        call API_STRCPY
        ld a,(g_auth)
        or a
        jr z,di_corr
        ld hl,s_by
        call API_STRCPY
        ld hl,g_auth
        call API_STRCPY
di_corr:
        ld hl,lbuf
        ld b,80
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; draw_state: row 23: the time / the length, the progress, the state
draw_state:
        call secs_now
        ld de,TIME_ROW*256
        call API_GOTO
        ld de,lbuf
        ld hl,(secs)
        call mmss
        ld hl,s_of
        call API_STRCPY
        ld hl,(tsecs)
        call mmss
        ld hl,s_paused
        ld a,(paused)
        or a
        jr nz,ds_st
        ld hl,s_end
        ld a,(ended)
        or a
        jr nz,ds_st
        ld hl,s_loop
        ld a,(looped)
        or a
        jr nz,ds_st
        ld hl,s_play
ds_st:
        call API_STRCPY
        ld hl,lbuf
        ld b,30
        call API_PUTSN
        ld de,TIME_ROW*256+PB_COL ; the progress: PB_W cells by eighths in the raster, the rest light dots
        call API_GOTO
        ld hl,(tsecs)
        ld a,h
        or l
        jr z,pb_have            ; (HL = 0)
        ld hl,(secs)            ; eighths = secs * PB_W * 8 / tsecs, at most PB_W * 8
        ld de,PB_W*8
        call mul16              ; DEHL
        ld bc,(tsecs)
        call div32_16
        ld de,PB_W*8+1
        or a
        sbc hl,de
        add hl,de
        jr c,pb_have
        ld hl,PB_W*8
pb_have:
        push hl                 ; the percent: eighths / 4
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (pct),a
        pop hl
        ld de,lbuf
        ld b,PB_W
pb_cell:
        ld a,h
        or a
        jr nz,pb_full
        ld a,l
        cp 8
        jr nc,pb_full
        or a
        jr z,pb_rest
        add a,GL_DARK           ; 1/8 .. 7/8
        ld (de),a
        ld hl,0
        jr pb_next
pb_rest:
        ld a,0B0h
        ld (de),a
        jr pb_next
pb_full:
        ld a,GL_DARK+8
        ld (de),a
        push de
        ld de,8
        or a
        sbc hl,de
        pop de
pb_next:
        inc de
        djnz pb_cell
        ld de,lbuf+PB_W/2-3     ; the percent in its middle, as API_PBAR (the author: "vrať ty procenta"): " nnn % "
        ld a,' '
        ld (de),a
        inc de
        ld a,(pct)
        ld c,' '
        ld b,100
        call pb_dig
        ld b,10
        call pb_dig
        add a,'0'
        ld (de),a
        inc de
        ld hl,s_pct
        ld bc,3
        ldir
        ld hl,lbuf
        ld b,PB_W
        call API_PUTSN
        jp clk_show

; pb_dig: the digit of A / B to (DE)+ (a leading zero as C: a space until the first digit), A = the rest. Uses HL
pb_dig:
        ld l,'0'-1
pd_sub:
        inc l
        sub b
        jr nc,pd_sub
        add a,b
        ld h,a
        ld a,l
        cp '0'
        jr nz,pd_put
        ld a,c
pd_put:
        ld (de),a
        inc de
        cp ' '
        jr z,pd_keep
        ld c,'0'
pd_keep:
        ld a,h
        ret

; clk_show: the card's time at row 0, columns 72-79 (the core reads its clock only in its own key loop)
clk_show:
        ld a,UC_RTCGETT
        out (UC_CMD),a
        call API_UC_STATUS
        and 82h
        cp 02h
        ret nz
        ld hl,rtc
        ld bc,3*256+UC_DATA
        inir
        ld hl,rtc
        ld de,cbuf
        ld b,3
cs_part:
        ld a,(hl)
        inc hl
        ld c,'0'-1
cs_ten:
        inc c
        sub 10
        jr nc,cs_ten
        add a,10+'0'
        ex de,hl
        ld (hl),c
        inc hl
        ld (hl),a
        inc hl
        ld (hl),':'
        inc hl
        ex de,hl
        djnz cs_part
        ld de,72
        call API_GOTO
        ld a,A_REV
        call API_ATTR
        ld hl,cbuf
        ld b,8
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; mmss: "m:ss" of the seconds HL to DE
mmss:
        ld c,60
        call API_DIV8           ; HL = the minutes, A = the seconds
        push af
        call API_DEC16
        ld a,':'
        ld (de),a
        inc de
        pop af
        ld b,'0'-1
mm_ten:
        inc b
        sub 10
        jr nc,mm_ten
        add a,10+'0'
        ld c,a
        ld a,b
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        xor a
        ld (de),a
        ret

; draw_step: the falling notes (when due), else one part of the picture every DRAW_T steps: a meter, the keys, the
; time
draw_step:
        call wf_due
        ret c                   ; (a row of the falling notes drawn)
        call kt_now
        ex de,hl
        ld hl,(tdraw)
        or a
        sbc hl,de
        ld bc,DRAW_T
        or a
        sbc hl,bc
        ret c
        ld (tdraw),de
        ld a,(step)
        inc a
        cp 6
        jr c,dsp_n
        xor a
dsp_n:
        ld (step),a
        cp 4
        jr c,vu_draw            ; 0-3: a meter
        jp z,kb_draw            ; 4: the keys
        call secs_now           ; 5: the time, when a second went by
        ld hl,(secs)
        ld de,(shown)
        or a
        sbc hl,de
        ret z
        ld hl,(secs)
        ld (shown),hl
        jp draw_state

; level: A = the level 0-15 of the channel A (its volume; a tone channel with the divider 0: 0). Z = silent.
; Keeps BC
level:
        push bc
        ld e,a
        ld d,0
        ld hl,vol
        add hl,de
        ld a,(hl)
        cpl
        and 0Fh
        jr z,lv_ret
        ld b,a
        ld a,e
        cp 3
        jr z,lv_ok
        add a,a
        ld e,a
        ld hl,cper
        add hl,de
        ld a,(hl)
        inc hl
        or (hl)
        jr z,lv_ret
lv_ok:
        ld a,b
        or a
lv_ret:
        pop bc
        ret

; vu_draw: the meter of the channel A: its name (the note; the noise's kind) when it changed; its bar falls by
; VU_FALL eighths a turn and jumps up to the level (21 eighths a step of 15): only its cells that changed
vu_draw:
        ld (vch),a
        cp 3
        ld a,(noise)
        jr z,vd_name
        ld a,(vch)
        call note_col
vd_name:
        ld c,a
        ld a,(vch)
        ld e,a
        ld d,0
        ld hl,vname
        add hl,de
        ld a,(hl)
        cp c
        jr z,vd_level
        ld (hl),c
        ld a,c
        call vd_putname
vd_level:
        ld a,(vch)
        call level              ; target = level * 21
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        add hl,de
        ld (vtgt),hl
        ld a,(vch)
        add a,a
        ld e,a
        ld d,0
        ld hl,disp
        add hl,de
        ld (vptr),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (vold),de
        ex de,hl                ; HL = shown
        ld bc,VU_FALL
        or a
        sbc hl,bc
        jr nc,vd_fall
        ld hl,0
vd_fall:
        ld de,(vtgt)            ; new = max(fallen, target)
        or a
        sbc hl,de
        add hl,de
        jr nc,vd_new
        ex de,hl
vd_new:
        ld de,(vold)
        or a
        sbc hl,de
        ret z                   ; (as shown)
        add hl,de
        ld (vnew),hl
        ex de,hl                ; DE = new, HL = old
        push hl
        ld hl,(vptr)
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl
        or a                    ; the cells from min(new, old) to max(new, old)
        sbc hl,de
        add hl,de
        jr c,vd_rise
        ld (vhi),hl             ; (falling)
        ex de,hl
        jr vd_cells
vd_rise:
        ld (vhi),de
vd_cells:                       ; HL = the lower one
        call shr3
        ld c,a                  ; C = the first cell
        ld hl,(vhi)
        dec hl
        call shr3
        sub c
        inc a
        ld b,a                  ; B = the cells
        ld l,c                  ; HL = new - first * 8 (>= 0): its eighths from the first cell on
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(vnew)
        or a
        sbc hl,de
        ld de,lbuf
        push bc
vc_cell:
        ld a,h
        or a
        jr nz,vc_full
        ld a,l
        cp 8
        jr nc,vc_full
        or a
        jr z,vc_sp
        ld (de),a               ; 1/8 .. 7/8
        ld hl,0
        jr vc_next
vc_sp:
        ld a,' '
        ld (de),a
        jr vc_next
vc_full:
        ld a,GL_FULL
        ld (de),a
        push de
        ld de,8
        or a
        sbc hl,de
        pop de
vc_next:
        inc de
        djnz vc_cell
        pop bc
        ld a,(vch)              ; the noise: the raster glyphs
        cp 3
        jr nz,vc_put
        ld hl,lbuf
        push bc
vc_dark:
        ld a,(hl)
        cp ' '
        jr z,vc_dn
        add a,GL_DARK
        ld (hl),a
vc_dn:
        inc hl
        djnz vc_dark
        pop bc
vc_put:
        ld a,(vch)
        add a,VU_ROW
        ld d,a
        ld a,c
        add a,BAR_COL
        ld e,a
        push bc
        call API_GOTO
        ld a,(vch)
        call ch_attr
        call API_ATTR
        pop bc
        ld hl,lbuf
        call API_PUTSN
        ld a,A_NORM
        jp API_ATTR

; shr3: A = HL >> 3
shr3:
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ret

; vd_putname: the name of the meter vch: the note of the column A, or the noise's kind A ("wh/512", "pe/T3 ")
vd_putname:
        ld de,lbuf
        ld c,a
        ld a,(vch)
        cp 3
        ld a,c
        jr z,vp_noise
        call note_name
        jr vp_put
vp_noise:
        bit 2,a
        ld hl,s_white
        jr nz,vp_nt
        ld hl,s_periodic
vp_nt:
        call API_STRCPY
        ld a,c
        and 03h
        add a,a
        add a,a
        ld l,a
        ld h,0
        push de
        ld de,s_rates
        add hl,de
        pop de
        call API_STRCPY
vp_put:
        ld a,(vch)
        add a,VU_ROW
        ld d,a
        ld e,3
        call API_GOTO
        ld hl,lbuf
        ld b,BAR_COL-3
        jp API_PUTSN

; ch_attr: A = the attribute of the channel A (yellow, red, white, white for the noise)
ch_attr:
        ld e,a
        ld d,0
        ld hl,ch_attrs
        add hl,de
        ld a,(hl)
        ret

; note_col: A = the column of the note of the tone channel A (its divider as played), 0FFh out of the range. Keeps BC
note_col:
        add a,a
        ld e,a
        ld d,0
        ld hl,cper
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        or e
        ld a,0FFh
        ret z
        ld hl,NT_HI*256
        add hl,de
        ld a,(hl)
        ret

; note_name: "A#4 " of the column A to DE ("--- " out of the range)
note_name:
        cp NCOLS
        jr c,nn_ok
        ld hl,s_nonote
        jp API_STRCPY
nn_ok:
        add a,9                 ; MIDI = 45 + col: name (col + 9) mod 12, octave (col + 9) / 12 + 2
        ld c,0
nn_div:
        sub 12
        jr c,nn_got
        inc c
        jr nn_div
nn_got:
        add a,12
        add a,a
        push de
        ld e,a
        ld d,0
        ld hl,names
        add hl,de
        pop de
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        ld a,(hl)
        cp ' '
        jr z,nn_oct
        ld (de),a
        inc de
nn_oct:
        ld a,c
        add a,'2'
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        xor a
        ld (de),a
        ret

; kb_draw: the keys played lit in the colour of their channel, the others back
kb_draw:
        xor a
kd_ch:
        ld (kch),a
        call level              ; its column now (none when silent)
        ld a,0FFh
        jr z,kd_col
        ld a,(kch)
        call note_col
kd_col:
        ld (knew),a
        ld a,(kch)
        ld e,a
        ld d,0
        ld hl,kbcol
        add hl,de
        ld a,(knew)
        cp (hl)
        jr z,kd_next
        ld b,(hl)               ; the old one
        ld (hl),a
        ld a,b
        cp NCOLS
        jr nc,kd_new
        ld (kold),a
        ld e,a
        ld d,KB_ROW
        call API_GOTO
        ld a,(kold)
        call key_glyph
        call API_PUTC
kd_new:
        ld a,(knew)
        cp NCOLS
        jr nc,kd_next
        ld e,a
        ld d,KB_ROW
        call API_GOTO
        ld a,(kch)
        call ch_attr
        or a                    ; (white: inverse, else the colour)
        jr nz,kd_attr
        ld a,A_BAR
kd_attr:
        call API_ATTR
        ld a,GL_FULL
        call API_PUTC
        ld a,A_NORM
        call API_ATTR
kd_next:
        ld a,(kch)
        inc a
        cp 3
        jr c,kd_ch
        ret

; wf_due: a row of the falling notes every WF_STEP steps, in the vertical blanking (the scroll waits for nothing
; then): the area a row down; its top row is the one gone out at the bottom (wf_hist: its notes of 15 rows ago):
; the cells of those cleared where no note comes now (a held note does not flicker), the notes sounding now drawn.
; CF = 1 drawn
wf_due:
        in a,(P_DMD)
        and 40h                 ; (VBLN, 0: the blanking; AND: CF = 0)
        ret nz
        call kt_now
        ex de,hl
        ld hl,(twf)
        or a
        sbc hl,de
        ld bc,WF_STEP
        or a
        sbc hl,bc
        ccf
        ret nc
        ld (twf),de
        ld a,(paused)
        or a
        ret nz                  ; (CF = 0: paused, nothing falls)
        ld a,0FFh
        call API_SCROLL
        ld a,(wf_pos)           ; this row's entry
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,wf_hist
        add hl,de
        ld (wf_ent),hl
        xor a                   ; the notes now: wnew (their columns, 0FFh none), wlvs (their levels)
wf_new:
        ld (wch),a
        ld c,0FFh
        call level              ; (keeps BC)
        jr z,wf_nset
        ld (wlev),a
        ld a,(wch)
        cp 3
        ld a,NOISE_COL
        jr z,wf_ncol
        ld a,(wch)
        call note_col           ; (keeps BC)
        cp NCOLS
        jr nc,wf_nset
wf_ncol:
        ld c,a
wf_nset:
        ld a,(wch)
        ld e,a
        ld d,0
        ld hl,wnew
        add hl,de
        ld (hl),c
        ld hl,wlvs
        add hl,de
        ld a,(wlev)
        ld (hl),a
        ld a,(wch)
        inc a
        cp 4
        jr c,wf_new
        xor a                   ; the old cells: cleared unless a note comes there now
wf_clr:
        ld (wch),a
        ld e,a
        ld d,0
        ld hl,(wf_ent)
        add hl,de
        ld a,(hl)
        cp 0FFh
        jr z,wf_cn
        ld hl,wnew
        ld bc,4
        cpir
        jr z,wf_cn
        ld e,a
        ld d,WF_TOP
        call API_GOTO
        ld a,(wch)
        cp 3
        ld b,1
        jr nz,wf_cs
        ld b,80-NOISE_COL
wf_cs:
        call API_SPACES
wf_cn:
        ld a,(wch)
        inc a
        cp 4
        jr c,wf_clr
        xor a                   ; the notes now
wf_draw:
        ld (wch),a
        ld e,a
        ld d,0
        ld hl,wnew
        add hl,de
        ld a,(hl)
        cp 0FFh
        jr z,wf_dn
        ld (wcol),a
        ld hl,wlvs
        add hl,de
        ld a,(hl)
        ld (wlev),a
        ld a,(wcol)
        ld e,a
        ld d,WF_TOP
        call API_GOTO
        ld a,(wch)
        call ch_attr
        call API_ATTR
        ld a,(wch)
        cp 3
        ld a,1
        jr nz,wf_dl
        ld a,80-NOISE_COL
wf_dl:
        ld (wcnt),a
        call shade
        call API_PUTC
        ld a,(wcnt)
        dec a
        jr nz,wf_dl
        ld a,A_NORM
        call API_ATTR
wf_dn:
        ld a,(wch)
        inc a
        cp 4
        jr c,wf_draw
        ld hl,wnew              ; into this row's entry
        ld de,(wf_ent)
        ld bc,4
        ldir
        ld a,(wf_pos)
        inc a
        cp WF_BOT-WF_TOP+1
        jr c,wf_pset
        xor a
wf_pset:
        ld (wf_pos),a
        scf
        ret

; shade: A = the shade glyph of the level wlev (light, medium, dark, full)
shade:
        ld a,(wlev)
        dec a
        rrca
        rrca
        and 03h
        ld e,a
        ld d,0
        ld hl,shades
        add hl,de
        ld a,(hl)
        ret

; ---- the file (as view.asm) ----
; open_at: the file open at the offset (HL: 4 bytes): SEEK with the UC API rev 2, else the bytes before it read and
; dropped. CF = 1 an error
open_at:
        ld (oa_off),hl
        ld hl,(path)
        ld a,FA_READ
        call API_FOPEN
        ret c
        ld a,(seekok)
        or a
        jr z,oa_skip
        ld a,UC_SEEK
        out (UC_CMD),a
        xor a
        out (UC_DATA),a
        ld hl,(oa_off)
        ld bc,4*256+UC_DATA
        otir
        call API_UC_STATUS
        rlca
        ret nc
        call API_FCLOSE
        scf
        ret
oa_skip:
        ld hl,(oa_off)
        ld de,tmp2
        call cpy32
oa_loop:
        ld hl,(tmp2+2)
        ld a,h
        or l
        jr nz,oa_256
        ld hl,(tmp2)
        ld a,h
        or a
        jr nz,oa_256
        ld a,l
        or a
        ret z                   ; (CF = 0)
        ld c,a
        ld b,0
        ld hl,GBUF
        call API_FREAD
        or a
        ret
oa_256:
        ld hl,GBUF
        ld bc,256
        call API_FREAD
        ld hl,(tmp2+1)          ; tmp2 -= 256
        dec hl
        ld (tmp2+1),hl
        ld a,h
        and l
        inc a
        jr nz,oa_loop
        ld a,(tmp2+3)
        dec a
        ld (tmp2+3),a
        jr oa_loop

; last_name: HL = the last name of the path HL. Uses DE
last_name:
        ld d,h
        ld e,l
ln_end:
        ld a,(hl)
        or a
        jr z,ln_back
        inc hl
        jr ln_end
ln_back:
        or a
        push hl
        sbc hl,de
        pop hl
        ret z
        dec hl
        ld a,(hl)
        cp '/'
        jr nz,ln_back
        inc hl
        ret

; ---- 32-bit helpers (little endian, 4 bytes) ----
clr32:                          ; (HL) = 0
        xor a
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ret
cpy32:                          ; (DE) = (HL)
        ld bc,4
        ldir
        ret
add32:                          ; (DE) += (HL)
        ld a,(de)
        add a,(hl)
        ld (de),a
        ld b,3
a32_loop:
        inc hl
        inc de
        ld a,(de)
        adc a,(hl)
        ld (de),a
        djnz a32_loop
        ret
sub32:                          ; (DE) -= (HL). CF = 1: it went below 0
        ld a,(de)
        sub (hl)
        ld (de),a
        ld b,3
s32_loop:
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        djnz s32_loop
        ret
cmp32_de_hl:                    ; CF = (DE) < (HL)
        push hl
        push de
        ex de,hl
        ld a,(hl)
        ex de,hl
        sub (hl)
        ld b,3
c32_loop:
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        djnz c32_loop
        pop de
        pop hl
        ret
add_hl32:                       ; (DE) += HL
        ex de,hl
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        ret

        include "viewer.inc"

; the boundaries between the notes MIDI 45-117 (k = 0..72: the divider at MIDI 45 + k - 1/2, PSG clock 3546895 Hz:
; round(3546895 / (32 * 440 * 2^((m - 69) / 12))))
bounds:
        defw 1037, 979, 924, 872, 823, 777, 733, 692, 653, 617, 582, 549
        defw 519, 489, 462, 436, 412, 388, 367, 346, 327, 308, 291, 275
        defw 259, 245, 231, 218, 206, 194, 183, 173, 163, 154, 146, 137
        defw 130, 122, 116, 109, 103, 97, 92, 87, 82, 77, 73, 69
        defw 65, 61, 58, 55, 51, 49, 46, 43, 41, 39, 36, 34
        defw 32, 31, 29, 27, 26, 24, 23, 22, 20, 19, 18, 17
        defw 16
names:
        defb 'C C#D D#E F F#G G#A A#B '
black:                          ; the black keys of C .. B
        defb 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0
shades:
        defb 0B0h, 0B1h, 0B2h, 0DBh
ch_attrs:                       ; the channels 1-3, the noise
        defb A_HI, A_RED, A_NORM, A_NORM
w7n:                            ; (x + 1) * TICKS_F: 7xh
        defw 05A9Fh, 00000h
        defw 0B53Eh, 00000h
        defw 00FDDh, 00001h
        defw 06A7Ch, 00001h
        defw 0C51Bh, 00001h
        defw 01FBAh, 00002h
        defw 07A59h, 00002h
        defw 0D4F8h, 00002h
        defw 02F97h, 00003h
        defw 08A36h, 00003h
        defw 0E4D5h, 00003h
        defw 03F74h, 00004h
        defw 09A13h, 00004h
        defw 0F4B2h, 00004h
        defw 04F51h, 00005h
        defw 0A9F0h, 00005h
w60:                            ; 735 * TICKS_F (62h: 1/60 s)
        defw 2E81h, 0104h
w50:                            ; 882 * TICKS_F (63h: 1/50 s)
        defw 37CEh, 0138h
stream_len:                     ; 90h-95h
        defb 4, 4, 5, 10, 1, 4
zero32:
        defb 0, 0, 0, 0
s_magic:
        defb 'Vgm '
s_vgm:
        defb ' VGM  ', 0
s_dash:
        defb ' - ', 0
s_by:
        defb ', ', 0
s_ntsc:
        defb 'NTSC ', 0
s_pal:
        defb 'PAL ', 0
s_mhz:
        defb ' MHz', 0
s_chk_on:
        defb '[x] ', 0
s_chk_off:
        defb '[ ] ', 0
s_corr:
        defb 'Pitch correction', 0
s_nocorr:
        defb 'No correction needed', 0
s_keys_t:
        defb '  T pitch', 0
s_of:
        defb ' / ', 0
s_pct:
        defb ' % '
s_play:
        defb '  playing', 0
s_loop:
        defb '  the loop', 0
s_paused:
        defb '  paused', 0
s_end:
        defb '  the end', 0
s_ch:
        defb 'T1 ', 0
s_noise:
        defb 'N  ', 0
s_white:
        defb 'wh/', 0
s_periodic:
        defb 'pe/', 0
s_rates:
        defb '512', 0, '1K ', 0, '2K ', 0, 'T3 ', 0
s_nonote:
        defb '--- ', 0
s_keys:
        defb ' ESC back  SPACE pause, again  TAB text/hex', 0
s_nofile:
        defb 'Select a VGM file.', 0
s_err:
        defb 'Cannot read the file.', 0
s_notvgm:
        defb 'Not a VGM file (a VGZ is packed: unpack it first).', 0
s_nopsg:
        defb 'This VGM has no part for the PSG (SN76489).', 0
path:       defw 0
seekok:     defb 0
fcorr:      defb 0
ffac:       defw 0
clk8:       defw 0
hasloop:    defb 0
looped:     defb 0
ended:      defb 0
paused:     defb 0
latched:    defb 0
pch:        defb 0
noise:      defb 0
step:       defb 0
vch:        defb 0
kch:        defb 0
knew:       defb 0
kold:       defb 0
wch:        defb 0
wlev:       defb 0
wcnt:       defb 0
wcol:       defb 0
wnew:       defs 4
wlvs:       defs 4
wf_pos:     defb 0
wf_ent:     defw 0
wf_hist:    defs 4*(WF_BOT-WF_TOP+1)
vname:      defs 4
vtgt:       defw 0
vptr:       defw 0
vold:       defw 0
vnew:       defw 0
vhi:        defw 0
tdraw:      defw 0
ptype:      defb 0
rtch:       defb 0
pct:        defb 0
rtc:        defs 3
cbuf:       defs 9
cur_p:      defw 0
per:        defs 6              ; the dividers of the VGM (channels 0-2)
cper:       defs 6              ; as played on the MZ-800
vol:        defs 4              ; the attenuations (15: silent)
disp:       defs 8              ; the meters: eighths shown
kbcol:      defs 3              ; the keys lit
tlast:      defw 0
twf:        defw 0
secs:       defw 0
shown:      defw 0
tsecs:      defw 0
mfrac:      defw 0
mtick:      defs 4
rtick:      defs 4
rpos:       defw 0
avail:      defw 0
oa_off:     defw 0
fsize:      defs 4
fpos:       defs 4
dstart:     defs 4
lstart:     defs 4
tmp32:      defs 4
bsize:      defs 4
budget:     defb 0
tmp2:       defs 4
tmp3:       defs 4
sf_tab:     defs 8
g_track:    defs 40
g_game:     defs 40
g_sys:      defs 40
g_auth:     defs 40
gtrash:     defs 40
lbuf:       defs 128
hdr:        defs 256
mod_end:
SF_HI       equ (mod_end+255)/256   ; the font with the bar glyphs: 8 pages after the module (not in its file)
CT_HI       equ SF_HI+8             ; the corrected dividers: 2 KB
NT_HI       equ CT_HI+8             ; the notes of the dividers: 1 KB (to NT_HI + 4 below 0F000h)
