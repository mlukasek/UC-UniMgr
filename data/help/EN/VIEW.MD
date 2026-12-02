# Viewing and editing files

**F3** or **SHIFT+V** shows the selected file in its best viewer: the manager knows the file by its extension.

| File | Viewer |
|------|--------|
| TXT, CFG, INI, ASM | text |
| MD | Markdown (as this manual) |
| MZF, M12 | the program's information: name, type, size, addresses, the header in hex |
| MZT | the records of the tape |
| DSK | the files on the floppy |
| MZQ | the files on the Quick disk |
| MZR, IMG | the RAM disk |
| VGM | the music player |
| other | text or hex by its contents |

**TAB** in a viewer: the file as text, as hex, then back in its viewer. In Markdown TAB chooses the links: the text and the hex of an `.md` file are in the context menu (**SHIFT+CR**, View as text, View as hex).

## Text and hex

- **Arrows**: a line; **SHIFT+UP**, **SHIFT+DOWN**: a page
- **SHIFT+LEFT**, **SHIFT+RIGHT**: the start, the end
- **SHIFT+A**: Sharp ASCII in the font of the machine (the lines end with CR; a file with CR and no LF, a text of the MZ, has its lines by CR also before it), again: in the Japanese font, again: back
- **SHIFT+F**: find a text (any case) from the top of the screen; **SHIFT+N**: the next one. The line found is shown with the text inverted. A bar shows how far into the file the search got (a text that is not there reads the file to its end: about half a minute a megabyte); **ESC** stops it.

A file of any size: the viewer reads only what it shows.

## Music (VGM)

**CR**, **F3** or **SHIFT+V** on a `.vgm` file plays it on the PSG of the MZ-800 (SN76489). The VGM files of the Sega Master System, the Game Gear or the BBC Micro play as they are, of others (e.g. the Mega Drive) only their PSG part. A `.vgz` file is packed: unpack it on a PC first (e.g. rename it to `.vgm.gz` and unpack it with 7-Zip or gzip).

The notes fall from the top in the colour of their channel (yellow, red, white; the noise right), the keyboard below lights the keys played, the meters show the note and the volume of each channel; then the title and the author from the file, the time and its progress. A file with a loop plays it once more.

- **SPACE**: pause, again: play on; at the end: from the start
- **TAB**: the file as text and hex
- **T**: the original pitch on or off. Right of the meters: the clock of the chip the file was made for and **[x] Pitch correction**: a file for the NTSC clock (3.58 MHz) is retuned for the PSG of the MZ-800 (3.55 MHz); without it, it plays 16 cents (about 1 %) lower, a sixth of a semitone. A PAL file (3.55 MHz) has the clock of the MZ-800: **No correction needed**.
- **ESC**: back (the PSG silent)

## Editing

**F4** or **SHIFT+E**: the text editor (up to 23 KB). **CTRL+S** or **ALPHA+S** saves, **ESC** asks when there are changes. **CTRL+F** or **ALPHA+F** finds a text from the cursor, **CTRL+N** or **ALPHA+N** the next one.

[Contents](INDEX.MD)
