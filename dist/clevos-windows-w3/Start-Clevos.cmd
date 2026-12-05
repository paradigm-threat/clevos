@echo off
setlocal
if "%CLEVOS_URL%"=="" set "CLEVOS_URL=https://clevos.app/"
where msedge >nul 2>&1 && start "" msedge --app="%CLEVOS_URL%" && goto :eof
where chrome >nul 2>&1 && start "" chrome --app="%CLEVOS_URL%" && goto :eof
start "" "%CLEVOS_URL%"
endlocal
