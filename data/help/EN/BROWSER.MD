# Browsing the SD card

The browser shows the current directory in two columns: the directories first, then the files.

## Moving

- **Arrows**: the cursor; **LEFT**, **RIGHT** the other column
- **SHIFT+UP**, **SHIFT+DOWN**: a page
- **SHIFT+LEFT**, **SHIFT+RIGHT**: the first, the last entry
- **Letters**, **digits**: the next name starting so; typed fast, the whole start of the name
- **ESC**, **BREAK**: the parent directory

## What CR does

| Entry | CR |
|-------|----|
| directory | enters it |
| MZF, M12 | runs the program |
| MZT | runs it; a tape of more records: their list |
| DSK, MZQ, MZR | mounts the image |
| TXT, MD | shows it |

## A joystick

A joystick in JOY1 or JOY2 goes everywhere the keys do: its directions are the arrows (held, they repeat), fire 1 is **CR** (open, run, yes), fire 2 is **ESC** (back, no; it also stops a copy or a search).

In a question (`[Y]es   [N]o`, the drive `[A]  [B]  [C]  [D]` and others) the button **CR** takes is shown inverse, Yes or the first one at first. **LEFT** and **RIGHT** (the joystick too) mark another one, **CR** (fire 1) takes it, its letter takes a button at once, **ESC** (fire 2) cancels.

## The menu line

`F1 Help`, `F2 Apps`, `F3 View`, `F4 Edit`, `F5 Tools`. Hold **SHIFT** alone: `F6` to `F10` show, the file manager, the favourites, the card, the mounted images and the terminal (**SHIFT+F1** to **SHIFT+F5**).

## Finding files

**CTRL+F** (**F5 Tools**, Find files): the files and directories in the directory shown and all below it whose name has the text typed (any case); with **\*** and **?** the whole name (`*.MZF`, `GAME?.MZT`). **CR** on one of them goes there, **ESC** back. The letters typed in the browser find a name in the directory shown.

## Favourites

**F7** (**SHIFT+F2**): the favourites and the programs run last. **INST** adds the entry under the cursor, a file or a directory; **CR** opens one (a program runs as with CR here); **DEL** removes one from the list (it asks first, the file stays); **SHIFT+UP**, **SHIFT+DOWN** move it; **TAB** (or **RIGHT**, **LEFT** back) shows the last ten programs run, **INST** there adds one to the favourites. The lists are `/unicard/umgr/fav.cfg` and `recent.cfg`.

**SHIFT+CR** or **INST**: the context menu of the entry: Open, View, View as text, View as hex, Edit and more.

## The screen

- The top line: the card and its firmware, the cloud, the network, the clock.
- The second line: the mounted images (R RAM disk, Q Quick disk, A and B floppies).
- At the bottom: the selected entry (its date, attributes, the type of a program) and the path.
- **SHIFT+S**: the next sort order (A-Z, Z-A, AZaz, zaZA), the manager keeps it.

[Contents](INDEX.MD)
