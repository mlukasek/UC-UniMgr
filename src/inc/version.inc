; The version of Unicard Manager: the only place to change it. The core's title ("Unicard Manager 3.0 beta 1 (fw 0.34)",
; init.asm, s_title) and Info (src/mod/info, s_ver) include it, the emulator tests read it (tests/emu/common.py,
; VERSION). The MZF name in build.cmd ("UNIMGR 3.0 BETA1", 16 characters at most) goes with it by hand. Up to 11 characters: the longest title (the card's name, " Manager ", the version, " (fw x.yy" with a firmware
; test suffix of up to 4 characters, "b123", and ")") fits TITLE_W (43) and title_buf (48).
        defb '3.0 beta 3'
