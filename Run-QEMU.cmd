@echo off
cd /d "%~dp0"
if exist "%ProgramFiles%\qemu\qemu-system-i386.exe" set "PATH=%ProgramFiles%\qemu;%PATH%"
where qemu-system-i386.exe >nul 2>&1
if errorlevel 1 (
 echo Add QEMU to PATH or use Start-NeuroOS.cmd for the browser simulator.
 pause
 exit /b 1
)
if not exist data mkdir data
if not exist data\neuro-v2.img copy /b neuro.img data\neuro-v2.img >nul
if errorlevel 1 exit /b 1
qemu-system-i386.exe -drive file=data/neuro-v2.img,format=raw,if=floppy -boot a
