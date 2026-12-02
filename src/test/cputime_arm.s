; cputime_arm.s - ARM (Cortex-M4) kernels for CPUTIME (src/test/cputime.asm): how long OpenCPU code runs on the
; Unicard against the emulator's estimate (docs/hw-otazky.md 46). Keil armasm (UAL, Thumb-2); tools/cputime_arm.py
; links it with the interpreter test program of the emulator fork (armtest_run, mixed compiled code) at 0x20020000
; and makes cputime_arm.bin and cputime_arm.inc. Each kernel reads its loop count from PARAM (the card calls the
; code without arguments) and returns with BX LR. Keep r4-r11, s16-s31 and SP (AAPCS): the firmware calls the code
; from its main loop, which holds GPIO addresses in them; a spoilt r4 hung the card with the MZ in WAIT.
; Copyright (C) 2026 Martin Lukasek. GPL-3.0-or-later, see LICENSE.

PARAM   EQU     0x2002FF00      ; the loop count (the Z80 writes it before each call)
BUF     EQU     0x2002FE00      ; data of the memory kernel
OUT     EQU     0x2002F000      ; armtest_run's results

        PRESERVE8
        THUMB
        AREA    |.text|, CODE, READONLY, ALIGN=2

        IMPORT  armtest_run
        EXPORT  k_empty
        EXPORT  k_alu
        EXPORT  k_mem
        EXPORT  k_fpu
        EXPORT  k_div
        EXPORT  k_mix

; the call alone
k_empty
        BX      lr

; ALU and a taken branch: 6 instructions an iteration
k_alu
        LDR     r0, =PARAM
        LDR     r0, [r0]
        MOVS    r1, #1
        MOVS    r2, #3
alu_loop
        ADDS    r1, r1, r2
        EORS    r2, r2, r1
        LSLS    r3, r1, #3
        ADD     r1, r1, r3
        SUBS    r0, r0, #1
        BNE     alu_loop
        BX      lr

; loads and stores in SRAM3: 8 instructions an iteration (3 loads, 2 stores)
k_mem
        LDR     r0, =PARAM
        LDR     r0, [r0]
        LDR     r12, =BUF       ; (r12: r4-r11 belong to the caller, the firmware's main loop)
mem_loop
        LDR     r1, [r12]
        LDR     r2, [r12, #4]
        ADD     r1, r1, r2
        STR     r1, [r12, #8]
        LDRB    r3, [r12, #1]
        STRH    r3, [r12, #12]
        SUBS    r0, r0, #1
        BNE     mem_loop
        BX      lr

; the FPU: VMLA, VADD, VMUL, VSUB: 6 instructions an iteration
k_fpu
        LDR     r0, =PARAM
        LDR     r0, [r0]
        VMOV.F32 s0, #1.0
        VMOV.F32 s1, #0.5
        VMOV.F32 s2, #1.0
fpu_loop
        VMLA.F32 s2, s0, s1
        VADD.F32 s3, s2, s0
        VMUL.F32 s4, s3, s1
        VSUB.F32 s2, s4, s1
        SUBS    r0, r0, #1
        BNE     fpu_loop
        BX      lr

; SDIV and UDIV (their time depends on the operands): 5 instructions an iteration
k_div
        LDR     r0, =PARAM
        LDR     r0, [r0]
        LDR     r1, =0x12345678
        MOVS    r2, #7
div_loop
        UDIV    r3, r1, r2
        SDIV    r3, r1, r2
        ADDS    r2, r2, #13
        SUBS    r0, r0, #1
        BNE     div_loop
        BX      lr

; compiled code: armtest_run (the interpreter's test program, about 11 000 instructions) PARAM times
k_mix
        PUSH    {r4, lr}
        LDR     r4, =PARAM
        LDR     r4, [r4]
mix_loop
        LDR     r0, =OUT
        BL      armtest_run
        SUBS    r4, r4, #1
        BNE     mix_loop
        POP     {r4, pc}

        LTORG
        END
