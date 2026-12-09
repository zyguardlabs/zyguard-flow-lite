@echo off
start "" conhost.exe powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Start USB Screen.ps1" -TurnScreenOff
exit /b 0
