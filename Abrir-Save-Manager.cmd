@echo off
title GTA VI - Save Manager (VODKA Style)
start "" powershell.exe -STA -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0SaveManager.ps1"
exit /b 0
