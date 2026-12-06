@echo off
setlocal
cd /d "%~dp0"
if exist "%~dp0clevos.env.cmd" call "%~dp0clevos.env.cmd"
if "%CLEVOS_URL%"=="" set "CLEVOS_URL=https://clevos.app/"
if exist "%~dp0clevos-tray.exe" (
  start "" "%~dp0clevos-tray.exe" --url "%CLEVOS_URL%"
  goto :eof
)
where msedge >nul 2>&1 && start "" msedge --app="%CLEVOS_URL%" && goto :done
where chrome >nul 2>&1 && start "" chrome --app="%CLEVOS_URL%" && goto :done
start "" "%CLEVOS_URL%"
:done
if exist "%~dp0Check-ClevosUpdate.ps1" start "" /min powershell -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0Check-ClevosUpdate.ps1"
endlocal
