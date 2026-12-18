@echo off
setlocal
cd /d "%~dp0"
if exist "%~dp0clevos.env.cmd" call "%~dp0clevos.env.cmd"
if "%CLEVOS_URL%"=="" set "CLEVOS_URL=https://clevos.app/"
if "%CLEVOS_FULLSCREEN%"=="" set "CLEVOS_FULLSCREEN=1"
if "%CLEVOS_MCP_BASE%"=="" set "CLEVOS_MCP_BASE=http://127.0.0.1:8088"
if exist "%~dp0clevos-tray.exe" (
  start "" "%~dp0clevos-tray.exe" --url "%CLEVOS_URL%" --mcp-base "%CLEVOS_MCP_BASE%"
  goto :eof
)
set "FS_FLAG="
if /I not "%CLEVOS_FULLSCREEN%"=="0" if /I not "%CLEVOS_FULLSCREEN%"=="false" if /I not "%CLEVOS_FULLSCREEN%"=="off" set "FS_FLAG=--start-fullscreen"
rem App mode (host bridge + Exit): dedicated profile + clevos-host/1 user agent.
if not "%CLEVOS_HOST_MODE%"=="1" goto :browser
if not exist "%~dp0Open-ClevosApp.ps1" goto :browser
set "PS_FS="
if defined FS_FLAG set "PS_FS=-Fullscreen"
powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0Open-ClevosApp.ps1" -Url "%CLEVOS_URL%" %PS_FS%
goto :done
:browser
where msedge >nul 2>&1 && start "" msedge --app="%CLEVOS_URL%" %FS_FLAG% && goto :done
where chrome >nul 2>&1 && start "" chrome --app="%CLEVOS_URL%" %FS_FLAG% && goto :done
start "" "%CLEVOS_URL%"
:done
if exist "%~dp0Check-ClevosUpdate.ps1" start "" /min powershell -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0Check-ClevosUpdate.ps1"
endlocal
