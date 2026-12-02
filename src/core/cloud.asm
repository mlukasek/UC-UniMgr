; Cloud: the volume cloud: of the UC API rev 2 (MZPico, mk3b firmware 0.31; docs/api.md). FILELIST and OPEN of
; a path "cloud:/..." run in the card's background (status bit 6, byte 2 the progress of a download, error 7
; with the CLOUD_ERR_* code in byte 3). The browser shows "cloud:" in the root (CAP_CLOUD).

; ---- bg_wait: the card works in the background (status bit 6): wait, from the 10th frame with a window
;      "TEXT NAME" and the progress; ESC sends STORNO. In: HL = text, DE = name (00h). Out: A = status byte 0 at
;      the end (uc_sts), CF = 1 cancelled (bg_cancel = 1) ----
bg_wait:
        ld (bg_text),hl
        ld (bg_name),de
        ld hl,s_bg_title
        ld a,(bg_vol)           ; (bg_title: "FTP" for ftp:)
        or a
        jr z,bw_title
        ld hl,s_ftp_title
bw_title:
        ld (bg_win+4),hl
        xor a
        ld (bg_open),a
        ld (bg_frames),a
        ld (bg_pct),a
        ld (bg_cancel),a
bw_loop:
        call uc_status4
        bit UCS_BUSY,a
        jr z,bw_end
        call ui_key             ; one frame; ESC cancels
        jr z,bw_frame
        jr c,bw_frame
        cp 1Bh
        jr z,bw_esc
bw_frame:
        ld a,(bg_open)
        or a
        jr nz,bw_show
        ld hl,bg_frames         ; quick requests without a window
        inc (hl)
        ld a,(hl)
        cp 10
        jr c,bw_loop
        ld ix,bg_win
        call win_open
        ld a,1
        ld (bg_open),a
        jr bw_loop
bw_show:
        ld a,(uc_sts+2)
        ld hl,bg_pct
        cp (hl)
        jr z,bw_loop
        ld (hl),a
        call bw_pct
        jr bw_loop
bw_esc:
        ld a,UC_STORNO          ; the card stops (an unfinished download is deleted)
        out (UC_CMD),a
        ld a,1
        ld (bg_cancel),a
        call bw_close
        call uc_status4
        scf
        ret
bw_end:
        push af
        call bw_close
        pop af
        or a
        ret
bw_close:
        ld a,(bg_open)
        or a
        ret z
        xor a
        ld (bg_open),a
        jp win_close

BG_W        equ 64
bg_win:
        defb 8, 0+(COLS-BG_W)/2, 8, BG_W
        defw s_bg_title, bw_draw
bw_draw:                        ; IX = the window
        ld de,1*256+1
        call win_goto
        ld hl,(bg_text)
        call str_len
        call scr_puts
        ld a,BG_W-5
        sub b
        ld b,a
        ld hl,(bg_name)
        call scr_putsn
        ld de,5*256+1
        call win_goto
        ld hl,s_bg_esc
        call scr_puts
bw_pct:                         ; the progress bar on row 3 (nothing while 0: a listing)
        ld ix,bg_win
        ld de,3*256+0           ; the whole width (win_goto: inside the frame and its space), a free row around
        call win_goto
        ld b,BG_W-4
        ld a,(bg_pct)
        or a
        jp nz,scr_pbar
        jp scr_spaces

; ---- path_cloud: does the path HL start with "cloud:" or "ftp:" (a volume of the network)? Out: Z = yes. Keeps
;      HL ----
path_cloud:
        ld a,(hl)
        or 20h
        cp 'f'
        jr nz,pc_cloud
        push hl
        ld de,s_ftp_vol
        ld b,4
        jr pc_cmp
pc_cloud:
        push hl
        ld de,s_cloud_vol
        ld b,6
pc_cmp:
        ld a,(hl)
        or 20h                  ; lower case
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,pc_end
        inc hl
        inc de
        djnz pc_cmp
pc_end:
        pop hl
        ret

; ---- bg_volume: bg_vol = 1 for a path HL on ftp: (bg_wait's window says "FTP"), else 0. Keeps HL, DE ----
bg_volume:
        ld a,(hl)
        or 20h
        sub 'f'
        jr z,bv_ftp
        xor a
        jr bv_set
bv_ftp:
        inc a
bv_set:
        ld (bg_vol),a
        ret

; ---- path_name: HL = the name part of the path HL (past the last '/'). Keeps DE ----
path_name:
        ld b,h
        ld c,l
pn_loop:
        ld a,(hl)
        or a
        jr z,pn_end
        inc hl
        cp '/'
        jr nz,pn_loop
        ld b,h
        ld c,l
        jr pn_loop
pn_end:
        ld h,b
        ld l,c
        ret

; ---- cloud_err_msg: the reason of the last error of the volume of the path HL (cloud: or ftp:; uc_sts bytes 2 and
;      3) in a message ----
cloud_err_msg:
        ld a,(hl)
        or 20h
        cp 'f'
        ld hl,s_cloud_err
        jr nz,cem_pre
        ld hl,s_ftp_err
cem_pre:
        ld de,txtbuf
        call str_copy           ; DE on the 00h
        push de
        ld hl,s_ce_other
        ld a,(uc_sts+2)
        cp 7                    ; CLOUD: byte 3 = CLOUD_ERR_*
        jr nz,cem_put
        ld a,(uc_sts+3)
        ld c,a
        ld hl,ce_tab
cem_find:
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        or a
        jr z,cem_hit            ; the end of the table: the generic text
        cp c
        jr nz,cem_find
cem_hit:
        ex de,hl
cem_put:
        pop de
        call str_copy
        ld hl,txtbuf
        jp dlg_msg

ce_tab:
        defb 1
        defw s_ce_net
        defb 2
        defw s_ce_time
        defb 3
        defw s_ce_failed
        defb 4
        defw s_ce_big
        defb 5
        defw s_ce_busy
        defb 7
        defw s_ce_bad
        defb 8
        defw s_ce_login
        defb 0
        defw s_ce_other

s_cloud_vol:
        defb 'cloud:', 0
s_ftp_vol:
        defb 'ftp:', 0
s_ftp_err:
        defb 'FTP: ', 0
s_ftp_title:
        defb 'FTP', 0
s_ce_login:
        defb 'the server refused the login.', 0
s_bg_title:
        defb 'Cloud', 0
s_bg_esc:
        defb 'ESC cancel', 0
s_bg_list:
        defb 'Loading ', 0
s_bg_get:
        defb 'Downloading ', 0
s_cloud_err:
        defb 'Cloud: ', 0
s_ce_net:
        defb 'no network.', 0
s_ce_time:
        defb 'the server does not answer.', 0
s_ce_failed:
        defb 'not found (or the transfer broke).', 0
s_ce_big:
        defb 'the folder is too big.', 0
s_ce_busy:
        defb 'the card is busy.', 0
s_ce_bad:
        defb 'a bad answer (or an incomplete file).', 0
s_ce_other:
        defb 'the card refused it.', 0
