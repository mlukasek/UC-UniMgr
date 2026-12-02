# Settings

**F5 Tools** has the settings:

- **Card settings** (**SHIFT+C**, **F8**): the VGA output, the border colours, the side change of the Quick disk, the RS-232 speed, the PS/2 mouse, booting from floppy A, the USB shell. They are used after the card is switched off and on.
- **Date and time** (**SHIFT+T**): the clock of the card.
- **Network and FTP** (**SHIFT+N**): the address, the mask, the gateway, DNS, the FTP user.
- **FTP servers** (**SHIFT+P**, firmware 0.38): the servers of the volume `ftp:` (below).
- **Sort** (**SHIFT+S**): A-Z, Z-A, AZaz, zaZA.

In a form: **UP**, **DOWN** a field, **CR** edits it (a check box also **SPACE**), **SHIFT+S** saves, **ESC** leaves without saving.

**F1 Help**, **Information** (**SHIFT+I**): the card, its firmware, the memory and the network.

## FTP servers

The volume `ftp:` in the root shows the files of FTP servers (firmware 0.38). **FTP servers** (**SHIFT+P**) lists them: **CR** edits the server under the bar, **INST** adds one, **F8** deletes one (it asks first), **ESC** goes back. The form has the name (`ftp:/name`), the host (a name or an IP address), the port (21), the user (empty: anonymous) and the password. Every change is saved at once.

The servers are kept in `/unicard/ftp.cfg`, a section each:

```
[home]
HOST=192.168.1.10
PORT=21
USER=martin
PASS=secret
```

`ftp:/home/` is then the server `home`. Copy files there and back in the file manager.

[Contents](INDEX.MD)
