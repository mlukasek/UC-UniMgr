; Sharp MZ-800 hardware, native mode, and the Unicard repository interface.
; Sources: MZ-800 TRM, MZ-Hlubina src/hw.inc and docs/hw.md, mz800emu sources; Unicard: docs/api.md,
; ..\unicard-mk3b\src\emu_MZFREPO.c, E:\SAPI_GIT\SAPI_DPI-firmware\docs\unicard.md.

; ---- GDG ----
P_WF        equ 0CCh    ; GDG write format: bits 7-5 mode, bit 4 frame B, bits 3-0 planes IV..I
P_RF        equ 0CDh    ; GDG read format
P_DMD       equ 0CEh    ; out: display mode; in: status, bit 6 = VBLN (0 = vertical blanking)
P_SCROLL    equ 0CFh    ; HW scroll registers, register number in B: LD BC,0nCFh / OUT (C),A
P_PAL       equ 0F0h    ; out: palette (bits 5-4 PLT0-3, bits 3-0 IGRB)

DMD_320x4   equ 00h     ; 320x200, 4 colours
DMD_640x2   equ 04h     ; 640x200, 2 colours (plane I), basic 16 KB VRAM
DMD_640x4   equ 06h     ; 640x200, 4 colours (planes I + III), needs the VRAM extension MZ-1R25
DMD_700     equ 08h     ; MZ-700 mode

WF_SINGLE   equ 00h     ; write the data to the selected planes
WF_XOR      equ 20h     ; selected planes XOR the data
WF_OR       equ 40h     ; selected planes OR the data
WF_RESET    equ 60h     ; selected planes AND NOT the data
WF_REPLACE  equ 80h     ; selected planes get the data, the others 00h
WF_PSET     equ 0C0h    ; selected planes OR the data, the others RESET
VBLN_BIT    equ 6

SR_SOF1     equ 01h     ; scroll offset bits 0-7 (sm800 4-2-5: 5 = one pixel line)
SR_SOF2     equ 02h     ; scroll offset bits 8-9
SR_SW       equ 03h     ; scroll width = SEA - SSA (5 = one row of 8 pixel lines)
SR_SSA      equ 04h     ; scroll start address (5 = one row)
SR_SEA      equ 05h     ; scroll end address (5 = one row)
SR_BCOL     equ 06h     ; scroll register 6: border colour

VRAM        equ 8000h

; ---- memory banking (native mode) ----
P_BANK0     equ 0E0h    ; out: RAM at 0000h-1FFFh; in: CG-ROM at 1000h + VRAM at 8000h
P_BANK1     equ 0E1h    ; out: RAM at E000h-FFFFh; in: CG-ROM + VRAM unmapped
P_BANK2     equ 0E2h    ; out: ROM at 0000h-0FFFh
P_BANK3     equ 0E3h    ; out: ROM at E000h-FFFFh
P_BANK4     equ 0E4h    ; out: power-on map (ROMs, CG-ROM, VRAM)
P_MEMEXT    equ 0E7h    ; MemExt: OUT (C),r with the 4 KB page of the CPU in A12-A15 (B), the bank as data
CGROM       equ 1000h

; ---- 8255, 8253, PIO, PSG ----
P_KBD_PA    equ 0D0h    ; 8255 PA: bits 0-3 keyboard column; bits 4-6 joystick strobes (active low)
P_KBD_PB    equ 0D1h    ; 8255 PB: keyboard rows of the column, active low
P_JOY1      equ 0F0h    ; in: joystick JOY1 while PA4 is low (bits 0-5 up, down, left, right, fire 1, fire 2;
P_JOY2      equ 0F1h    ;     low = pressed; FFh without a strobe or a joystick), JOY2 with PA5
P_PPI_PC    equ 0D2h    ; 8255 PC
P_PPI_CTL   equ 0D3h
P_PIT0      equ 0D4h    ; 8253 counters 0-2, control D7h
P_PIT_CTL   equ 0D7h
P_PIO_CA    equ 0FCh    ; Z80 PIO channel A control
P_PSG       equ 0F2h    ; SN76489

; ---- Unicard repository (docs/api.md) ----
UC_CMD      equ 50h     ; out: command; in: status (4 bytes, then 00h)
UC_DATA     equ 51h     ; parameters, command output, file data

; status byte 0
UCS_PARAMRQ equ 0       ; bit: waiting for parameters
UCS_DOUTRQ  equ 1       ; bit: command output ready
UCS_DIR     equ 2       ; bit: directory open
UCS_FREAD   equ 3       ; bit: file open for reading
UCS_FWRITE  equ 4       ; bit: file open for writing
UCS_EOF     equ 5       ; bit: end of file
UCS_BUSY    equ 6       ; bit: in progress (extension rev 1+)
UCS_ERROR   equ 7       ; bit: error

; commands
UC_RESET    equ 00h
UC_ASCII    equ 01h
UC_SHASCII  equ 02h
UC_STSR     equ 03h
UC_STORNO   equ 04h
UC_REV      equ 05h
UC_REVD     equ 06h
UC_BOOT     equ 07h
UC_GDGSYNC  equ 0Bh
UC_MOUNT    equ 10h
UC_INTCALLER equ 11h
UC_GETFREE  equ 20h
UC_CHDIR    equ 21h
UC_GETCWD   equ 22h
UC_STAT     equ 30h
UC_UNLINK   equ 31h
UC_CHMOD    equ 32h
UC_UTIME    equ 33h
UC_RENAME   equ 34h
UC_MKDIR    equ 40h
UC_READDIR  equ 41h
UC_FILELIST equ 42h
UC_NEXT     equ 43h
UC_OPEN     equ 50h
UC_SEEK     equ 51h
UC_TRUNC    equ 52h
UC_SYNC     equ 53h
UC_CLOSE    equ 54h
UC_TELL     equ 55h
UC_SIZE     equ 56h
UC_RTCSETD  equ 60h
UC_RTCSETT  equ 61h
UC_RTCGETD  equ 62h
UC_RTCGETT  equ 63h
UC_TCPSTATUS equ 80h    ; TCP client (fw 0.26 and later; MZPico: none)
UC_TCPIP    equ 81h
UC_TCPPORT  equ 82h
UC_TCPOPEN  equ 83h
UC_TCPCLOSE equ 84h
UC_TCPSEND  equ 85h
UC_TCPRECV  equ 86h
UC_DNSREQ   equ 88h
UC_DNSRES   equ 89h
UC_LISTVOL  equ 90h     ; extensions (MZPico, UC API rev 2)
UC_GETCONFIG equ 92h
UC_WIFISTATUS equ 93h   ; MZPico: 1 byte, 3 = connected
UC_INFO     equ 95h
UC_MOUNTS   equ 98h
UC_SETCONFIG equ 99h
UC_COPY     equ 9Ah
UC_RKEY     equ 9Ch     ; remote key: the next read of UC_DATA is a key from the card's queue, 0 = none (4.9)

; OPEN modes (FatFs)
FA_READ     equ 01h
FA_WRITE    equ 02h
FA_CREATE_NEW equ 04h
FA_CREATE_ALWAYS equ 08h
FA_OPEN_ALWAYS equ 10h

; REVD byte 2 (subtype)
REVD_UNICARD equ 3      ; Unicard mk3b and UniPi
REVD_MZPICO equ 4Dh     ; 'M'
