; Unicard Manager 3.0 - the core.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.
;
; File manager and control program of the Unicard mk3b and MZ-UniPi cards for the Sharp MZ-800 (640x200).
; A small resident core (this file and its INCLUDEs) and modules loaded from the SD card into the module slot
; C000h (docs/moduly.md). Build: build.cmd (pasmo 0.5.3). Development notes: docs/vyvoj.md.
;
; No interrupts: the main loop runs once per frame (frame_wait): keyboard, clock, then the key's action.

        include "hw.inc"
        include "vars.inc"

TBF_NOEXT   equ 0               ; tb_flags bit: behave as without the VRAM extension (the emulator always has it)
TBF_NOFX    equ 1               ; tb_flags bit: no animated effects (the final picture at once)

        org 2000h

start:
        jp init

; ---- test block: the tests (tests/emu) write it after loading, before the start ----
test_block:
        defb 'UMTB'
tb_flags:
        defb 0                  ; TBF_* bits

        defs 2020h-$
; ---- 2020h: jump table of the core API for the modules (docs/moduly.md) ----
        include "api.asm"

main_loop:
        call frame_wait
        call kbd_scan
        call clock_tick
        call fx_step
        ld hl,(ui_idle)
        ld a,h
        or l
        call nz,call_hl
        call kbd_poll
        jr z,main_loop
        ld hl,(ui_keyh)         ; (keeps A and the flags)
        call call_hl
        jr main_loop

        include "browser.asm"
        include "run.asm"
        include "mount.asm"
        include "modules.asm"
        include "menu.asm"
        include "dir.asm"
        include "fx.asm"
        include "ui.asm"
        include "win.asm"
        include "input.asm"
        include "screen.asm"
        include "kbd.asm"
        include "clock.asm"
        include "card.asm"
        include "cloud.asm"
        include "find.asm"
        include "util.asm"
        include "kbdtab.inc"
        include "logos.inc"

; ---- the end of the resident core (below 6000h: tools/mkmzf.py --resident). What follows runs only at the start ----
resident_end:
        include "init.asm"
init_end:

core_end:
