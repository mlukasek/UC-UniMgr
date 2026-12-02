# Disk images

The card emulates the drives of the MZ-800: their images are files on the SD card.

| Extension | Drive |
|-----------|-------|
| DSK | floppy A to D |
| MZQ | Quick disk |
| MZR | RAM disk |
| MZE | EMM |
| HDF, MZS | SASI disk |

- **CR** on an image mounts it; for a floppy the manager asks for the drive.
- The RAM disk may be read-only (**R**): the card then ignores the writes.
- **SHIFT+U** or **F9** (**SHIFT+F4**): the mounted images; the letter of a drive ejects it.
- **F3**: the contents of a DSK, MZQ or MZR image without mounting it.

## A new image

**SHIFT+K** (**F5 Tools**, New disk image) makes an empty image in the directory shown: choose its kind, type its name (without an extension it gets the kind's one), **CR**. **ESC** stops the writing and deletes the part written. Then the manager offers to mount the new image, as **CR** on it does: **CR** mounts it (a floppy to the drive marked, A at first; the arrows choose another), **ESC** leaves it unmounted.

- Quick disk (MZQ): formatted, no files.
- Floppy, Disk BASIC 320 KB or 640 KB: formatted for the MZ-800 Disk BASIC (no IPL: it does not boot).
- Floppy, CP/M 360 KB, 720 KB or 1.44 MB: an empty directory, as a floppy of Lamač's CP/M.
- RAM disk 64 KB, 256 KB or 1 MB (MZR): zeros; BASIC or CP/M prepare it when they use it.

**CR** on the new image mounts it.

The second line of the screen shows what is mounted: R RAM disk, Q Quick disk, A and B floppies.

[Contents](INDEX.MD)
