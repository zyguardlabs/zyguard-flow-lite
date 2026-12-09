@echo off
start "" conhost.exe powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Jalankan Layar USB.ps1" -TurnScreenOff
exit /b 0
