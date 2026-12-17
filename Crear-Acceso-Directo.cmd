@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ws = New-Object -ComObject WScript.Shell; $lnk = $ws.CreateShortcut([Environment]::GetFolderPath('Desktop') + '\GTA VI - Gestor de partidas.lnk'); $lnk.TargetPath = '%~dp0Abrir-Save-Manager.cmd'; $lnk.WorkingDirectory = '%~dp0'; $lnk.IconLocation = '%~dp0assets\vice-icon.ico,0'; $lnk.WindowStyle = 7; $lnk.Save()"
echo Acceso directo creado en el Escritorio con el icono de Vice City.
timeout /t 2 >nul
