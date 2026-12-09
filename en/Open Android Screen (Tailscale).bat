@echo off
start "" conhost.exe powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Open Android Screen (Tailscale).ps1"
exit /b 0
