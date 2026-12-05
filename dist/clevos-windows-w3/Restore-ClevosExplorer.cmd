@echo off
REM Break-glass: restore Explorer as the Windows shell (HKCU only).
reg delete "HKCU\Software\Microsoft\Windows NT\CurrentVersion\Winlogon" /v Shell /f >nul 2>&1
reg add "HKCU\Software\Microsoft\Windows NT\CurrentVersion\Winlogon" /v Shell /t REG_SZ /d explorer.exe /f
start explorer.exe
echo Explorer shell restored. Sign out/in if the taskbar is missing.
pause
