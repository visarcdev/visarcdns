@ECHO OFF
REM Yonetici izni yoksa klasik CMD penceresini yonetici olarak yeniden acar.
fltmc >NUL 2>&1
IF NOT ERRORLEVEL 1 GOTO run
SET "VISARC_SELF=%~f0"
powershell.exe -NoProfile -Command "$q=[char]34; Start-Process conhost.exe -Verb RunAs -ArgumentList ('cmd.exe /c call '+$q+$env:VISARC_SELF+$q)" 2>NUL
IF ERRORLEVEL 1 (
  ECHO Yonetici izni verilmedi, arac acilamadi.
  PAUSE
)
EXIT /B

:run
TITLE visarcdns
COLOR 07
MODE CON: COLS=78 LINES=30
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\visarcdns.ps1"
