; Keyboard: the MZ-800 key matrix read directly through the 8255, once per frame (kbd_scan from the main loop and
; ui_getkey); kbd_latch catches a new key during a long drawing. Tables and K_* codes: build/gen/kbdtab.inc
; (tools/genkbd.py).
;
; Key codes: CF = 0: character (ASCII 20h-7Eh, CR 0Dh, BS 08h for DEL, TAB 09h, ESC 1Bh for ESC/BREAK,
; CTRL+letter 01h-1Ah, CTRL+[ \ ] ^ _ 1Bh-1Fh); CF = 1: special key K_* (cursor keys, INST, F1-F10, GRAPH ..., SHIFT+CR = K_SCR,
; ALPHA+letter = K_ALT + 0..25: the commands, docs/ovladani.md). ALPHA is a modifier like SHIFT and CTRL: alone it
; gives nothing. SHIFT+letter gives the same command codes (the author 2026-11-13: ALPHA is narrow), except while
; text is typed (kbd_text: an input line, the editor), where it gives the capital letter.
; A key counts when it goes down (an edge against the last read, kbd_prev): a new key while another is still held
; (fast taps of two keys) comes at once. ESC / BREAK never repeats (held after it closed a window, it would go on in
; the browser: the parent directory). The key pressed last repeats while it is held, after KBD_DELAY every
; KBD_RATE; a cursor key after KBD_ACCEL repeats every KBD_FAST (the viewer, long lists). The time is real (8253
; counter 1, 15.6 kHz, 64 us a step), not counted in scans: a drawing taking several frames slows neither the delay
; nor the rate.
; Remote keys (CAP_RKEY, docs/api.md 4.9): codes sent to the card over the network (shell KEY, tools/ucremote.py), in
; the form of kbd_key below. kbd_poll asks the card for one when no key of the keyboard waits.
; The joysticks (the author 2026-11-25: "ovládání joystickem"): JOY1 and JOY2 are the columns 10 and 11 of the
; matrix, read with it (strobe PA4, PA5 low as the ROM's @JOYIN, then ports F0h, F1h): the directions are the cursor
; keys (with their repeat), fire 1 CR, fire 2 ESC (tools/genkbd.py).

KBD_FRAME   equ 312             ; steps of counter 1 (15611 Hz) a frame (50 Hz)
KBD_DELAY   equ 20*KBD_FRAME-150 ; 400 ms: due at the scan of the 20th frame (a bit less than whole frames)
KBD_RATE    equ 2*KBD_FRAME-60  ; 40 ms (25 a second): every 2nd frame
KBD_FAST    equ KBD_FRAME-30    ; 20 ms (50 a second): every frame, a cursor key held long
KBD_ACCEL   equ 12              ; repeats before (about 0.9 s held)
KBD_SPECIAL equ 7               ; bit of a table byte / kbd_key: special key

; kt_now: HL = counter 1 (counts down). Keeps BC, DE
kt_now:
        ld a,40h                ; latch counter 1
        out (P_PIT_CTL),a
        in a,(P_PIT0+1)
        ld l,a
        in a,(P_PIT0+1)
        ld h,a
        ret

; ---- kbd_scan: read the matrix: a key gone down, or the repeat of the held one; to kbd_key / kbd_ready ----
kbd_scan:
        call ks_matrix
        jr nz,ks_new
        ld a,(kbd_last)         ; no new key: the last one repeats while it is held
        or a
        ret z
        call ks_down
        jr nz,ks_repeat
ks_none:
        xor a                   ; released (another key still held does not repeat)
        ld (kbd_last),a
        ret
ks_new:
        ld (kbd_last),a
        call kt_now
        ld (kbd_t),hl
        ld hl,KBD_DELAY
        ld (kbd_rep),hl
        ld a,1
        ld (kbd_wait1),a
        xor a
        ld (kbd_nrep),a
        jr ks_emit
ks_repeat:
        ld a,(kbd_key)          ; ESC / BREAK: no repeat
        cp 1Bh
        ret z
        push de
        call kt_now             ; the steps since the last scan off the time to the repeat
        ld de,(kbd_t)
        ld (kbd_t),hl
        ex de,hl
        or a
        sbc hl,de
        ld a,(kbd_wait1)        ; before the first repeat at most 2 frames a scan: a long work since the press
        or a                    ; does not count (CR held while a directory loads must not repeat right after)
        jr z,ks_count
        ld de,2*KBD_FRAME
        sbc hl,de               ; (CF = 0 from the OR)
        jr nc,ks_clamp
        add hl,de
        jr ks_count
ks_clamp:
        ex de,hl
ks_count:
        ex de,hl
        ld hl,(kbd_rep)
        or a
        sbc hl,de
        jr z,ks_due
        jr c,ks_due
        ld (kbd_rep),hl
        pop de
        ret
ks_due:
        ld hl,KBD_RATE
        ld a,(kbd_key)          ; a cursor key (K_UP .. K_LEND) held long: every frame
        sub 80h+K_UP
        cp K_LEND-K_UP+1
        jr nc,ksd_set
        ld a,(kbd_nrep)
        cp KBD_ACCEL
        jr nc,ksd_fast
        inc a
        ld (kbd_nrep),a
        jr ksd_set
ksd_fast:
        ld hl,KBD_FAST
ksd_set:
        ld (kbd_rep),hl
        xor a
        ld (kbd_wait1),a
        pop de
ks_emit:
        ld d,0                  ; E = index into the table
        ld hl,kbd_tab_norm
        ld a,(kbd_mods)
        rrca                    ; SHIFT
        jr nc,ks_tab
        ld hl,kbd_tab_shift
ks_tab:
        add hl,de
        ld a,(hl)
        or a
        ret z                   ; no key at this position
        bit KBD_SPECIAL,a
        jr nz,ks_put
        ld e,a
        ld a,(kbd_alpha)        ; ALPHA + letter -> special K_ALT + 0..25
        or a
        jr nz,ks_cmd
        ld a,(kbd_text)         ; SHIFT + letter too, unless text is typed
        or a
        jr nz,ks_noalpha
        ld a,(kbd_mods)
        rrca                    ; SHIFT
        jr nc,ks_noalpha
ks_cmd:
        ld a,e
        and 5Fh
        sub 'A'
        jr c,ks_noalpha
        cp 26
        jr nc,ks_noalpha
        add a,80h+K_ALT
        jr ks_put
ks_noalpha:
        ld a,(kbd_mods)
        bit 6,a                 ; CTRL + letter -> 01h-1Ah
        ld a,e
        jr z,ks_put
        and 5Fh
        sub 40h
        jr z,ks_noctrl          ; CTRL+@ stays '@' (a key code is never 0)
        jr c,ks_noctrl
        cp 20h                  ; also CTRL+[ \ ] ^ _ = 1Bh-1Fh (the terminal: CTRL+] the menu)
        jr c,ks_put
ks_noctrl:
        ld a,e
ks_put:
        ld (kbd_key),a
        ld a,1
        ld (kbd_ready),a
        ret

; ---- kbd_latch: during a long drawing: a key gone down since the last read goes to kbd_key (a held key is left
;      to kbd_scan and its repeat). Nothing while a key waits. Uses AF, BC, DE, HL ----
kbd_latch:
        ld a,(kbd_ready)
        or a
        ret nz
        call ks_matrix
        ret z
        jp ks_new

; ks_down: is the key A (id 1-96) pressed in kbd_mat? Out: NZ = yes; E = its index into the tables
ks_down:
        dec a
        ld e,a
        rrca
        rrca
        rrca
        and 1Fh
        ld c,a
        ld b,0
        ld hl,kbd_mat
        add hl,bc
        ld a,e
        and 7
        ld b,a
        inc b
        ld a,(hl)
kd_bit:
        rrca
        djnz kd_bit
        sbc a,a                 ; FFh when the bit was set
        or a
        ret

; ks_matrix: read the matrix to kbd_mat (modifiers to kbd_mods, out of the search), then kbd_prev = kbd_mat.
; Out: Z = no key gone down since the last read, else A = id (column * 8 + bit + 1) of the first one, E = its index
ks_matrix:
        ld hl,kbd_mat
        ld c,0F0h               ; PA: bits 0-3 column, bits 4-7 high (joystick strobes off)
        ld b,10
ks_col:
        ld a,c
        out (P_KBD_PA),a
        in a,(P_KBD_PB)
        cpl                     ; active high
        ld (hl),a
        inc hl
        inc c
        djnz ks_col
        ld a,0CFh               ; the joysticks: both strobes low, no column (as the ROM's @JOYIN)
        out (P_KBD_PA),a
        in a,(P_JOY1)
        cpl
        and 3Fh
        ld (hl),a
        inc hl
        in a,(P_JOY2)
        cpl
        and 3Fh
        ld (hl),a
        ld a,0F0h               ; the strobes off
        out (P_KBD_PA),a
        ld a,(kbd_mat+8)        ; modifiers out of the search: SHIFT (bit 0) and CTRL (bit 6) of column 8
        ld (kbd_mods),a
        and 0BEh
        ld (kbd_mat+8),a
        ld a,(kbd_mat)          ; and ALPHA (column 0, bit 4)
        ld b,a
        and 10h
        ld (kbd_alpha),a
        ld a,b
        and 0EFh
        ld (kbd_mat),a
        ld hl,kbd_mat           ; the first key down now and up at the last read
        ld de,kbd_prev
        ld bc,12*256+0          ; B columns (with the joysticks), C = index of the column's bit 0
ks_find:
        ld a,(de)
        cpl
        and (hl)
        jr nz,ks_bit
        ld a,c
        add a,8
        ld c,a
        inc hl
        inc de
        djnz ks_find
        call ks_save
        xor a                   ; Z: none
        ret
ks_bit:
        rrca
        jr c,ks_found
        inc c
        jr ks_bit
ks_found:
        call ks_save
        ld e,c
        ld a,c
        inc a                   ; NZ: key id 1-80
        ret
ks_save:                        ; kbd_prev = kbd_mat. Keeps C
        push bc
        ld hl,kbd_mat
        ld de,kbd_prev
        ld bc,12
        ldir
        pop bc
        ret

; ---- kbd_poll: take the key read by kbd_scan, else a remote key from the card. Out: NZ and A + CF = key (see
;      above), or Z = no key ----
kbd_poll:
        ld a,(kbd_ready)
        or a
        jr z,kp_remote
        xor a
        ld (kbd_ready),a
        ld a,(kbd_key)
kp_code:
        bit KBD_SPECIAL,a
        jr nz,kp_special
        or a                    ; NZ (a key code is never 0), CF = 0
        ret
kp_special:
        and 7Fh                 ; NZ (K_* >= 1)
        scf
        ret
kp_remote:
        ld a,(uc_caps)
        and CAP_RKEY
        ret z
        ld a,UC_RKEY            ; the next data read is the key, 0 = none (the card's state stays: an open file ...)
        out (UC_CMD),a
        in a,(UC_DATA)
        or a
        ret z
        jr kp_code
