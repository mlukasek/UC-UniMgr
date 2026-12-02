# Running programs

**CR** on an MZF, M12 or MZT file asks `Run NAME?`:

- **Y** or **CR**: runs it with the characters of the machine
- **J**: with the Japanese characters (when `/unicard/umgr/fonts/japan.cgf` is on the card)
- **N** or **ESC**: back

The program starts in the MZ-700 mode, as if loaded from a tape: the manager loads it to its address and starts it. It may have up to 59 KB, even under the VRAM and the ROM.

## Tapes (MZT)

An MZT file is a tape: programs one after another. With more of them **CR** shows their list:

- the type, the name, the size, the load and the start address, the offset in the file;
- **UP**, **DOWN**: the bar; **CR** runs the chosen record;
- **V**: the record's information in a window (name, type, size, addresses, the header in hex), **CR** in it runs the record, **ESC** back to the list;
- a tape loader reading from a tape cannot work from the card: choose the program after it;
- a speed record of UniCMT (CMTSPEED) is not a program.

**F3** on an MZF shows the program's information (the header, **CR** runs it), on an MZT the list of its records.

[Contents](INDEX.MD)
