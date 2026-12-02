@echo off
rem Build of Unicard Manager 3.0 for the Sharp MZ-800 (docs\vyvoj.md):
rem   build.cmd     the core build\umgr800.bin + .sym + .mzf (load and exec 2000h), the modules build\mod\*.umx
rem                 and the SD card tree build\sd; build\uctest.mzf (test of the card firmware)
rem Needs Python 3 and pasmo 0.5.3 (PASMO).
setlocal
cd /d "%~dp0"
rem Default: Tools next to the repo (E:\SHARP_GIT at home, C:\SHARP_GIT on the notebook)
if "%PASMO%"=="" set PASMO=%~dp0..\Tools\pasmo-0.5.3\pasmo.exe
if not exist build\gen mkdir build\gen
if not exist build\mod mkdir build\mod
rem the modules are built again below: a removed one must not stay (mksd copies every build\mod\*.umx)
del /q build\mod\*.umx build\mod\*.sym 2>nul

python tools\genvars.py src\core\vars.def build\gen\vars.inc || exit /b 1
python tools\genkbd.py build\gen\kbdtab.inc build\gen\keys.inc || exit /b 1
python tools\genfont.py build\gen\fonttab.inc || exit /b 1
python tools\gencoll.py build\gen\colltab.inc || exit /b 1
python tools\genlogo.py build\gen\logos.inc || exit /b 1
python tools\gentermtab.py build\gen\termtab.inc || exit /b 1
"%PASMO%" -I src\core -I src\inc -I build\gen --bin src\core\main.asm build\umgr800.bin build\umgr800.sym || exit /b 1
python tools\initcheck.py || exit /b 1
python tools\mkmzf.py build\umgr800.bin build\umgr800.mzf --name "UNIMGR 3.0 BETA3" --load 2000 --limit 7000 --sym build\umgr800.sym --resident resident_end=6000 || exit /b 1
python tools\genapi.py build\umgr800.sym build\gen\api.inc || exit /b 1
rem the self-test of the card firmware 0.37 (src\test\uctest.asm), not in the SD tree
"%PASMO%" --bin src\test\uctest.asm build\uctest.bin build\uctest.sym || exit /b 1
python tools\mkmzf.py build\uctest.bin build\uctest.mzf --name "UCTEST" --load 1200 || exit /b 1
rem the MZ-700 mode VRAM writes through WF on a real MZ-800 and in emulators (src\test\wftest.asm), not in the SD tree
"%PASMO%" --bin src\test\wftest.asm build\wftest.bin build\wftest.sym || exit /b 1
python tools\mkmzf.py build\wftest.bin build\wftest.mzf --name "WFTEST" --load 2000 || exit /b 1
rem the wait states of the Unicard ports on a real MZ-800 (src\test\iowait.asm, docs\hw-otazky.md 43)
"%PASMO%" --bin src\test\iowait.asm build\iowait.bin build\iowait.sym || exit /b 1
python tools\mkmzf.py build\iowait.bin build\iowait.mzf --name "IOWAIT" --load 2000 || exit /b 1
rem the joysticks and the mice of the MZ-800 live (src\test\joytest.asm, docs\hw-otazky.md 56)
"%PASMO%" --bin src\test\joytest.asm build\joytest.bin build\joytest.sym || exit /b 1
python tools\mkmzf.py build\joytest.bin build\joytest.mzf --name "JOYTEST" --load 2000 || exit /b 1
rem the Sharp ASCII codes as the MZ shows them, to compare with the viewer (src\test\sharpasc.asm, /UCTEST/SHARPASC.TXT)
"%PASMO%" --bin src\test\sharpasc.asm build\sharpasc.bin build\sharpasc.sym || exit /b 1
python tools\mkmzf.py build\sharpasc.bin build\sharpasc.mzf --name "SHARPASC" --load 2000 || exit /b 1
rem the time of OpenCPU code on the card against the emulator (src\test\cputime.asm, docs\hw-otazky.md 46);
rem its ARM kernels src\test\cputime_arm.bin come from tools\cputime_arm.py (Keil), they are in the repository
"%PASMO%" -I src\test --bin src\test\cputime.asm build\cputime.bin build\cputime.sym || exit /b 1
python tools\mkmzf.py build\cputime.bin build\cputime.mzf --name "CPUTIME" --load 2000 || exit /b 1

rem in a block, "exit /b 1" loses the exit code under "cmd /c build.cmd": goto fail
for /d %%M in (src\mod\*) do (
    "%PASMO%" -I src\inc -I src\core -I build\gen --bin %%M\%%~nxM.asm build\mod\%%~nxM.umx build\mod\%%~nxM.sym || goto fail
    python tools\mkumx.py build\mod\%%~nxM.umx || goto fail
)
python tools\mkumx.py --keys build\mod || exit /b 1
python tools\mksd.py build\sd || exit /b 1
exit /b 0
:fail
exit /b 1
