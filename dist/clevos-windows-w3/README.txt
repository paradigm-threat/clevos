clevos Windows W3 package
=========================
1. Right-click Install-Clevos.ps1 → Run with PowerShell
   (or: powershell -ExecutionPolicy Bypass -File Install-Clevos.ps1)
2. Edge/Chrome opens https://clevos.app/ in --app mode
3. Startup shortcut installs automatically
4. Restore-ClevosExplorer.cmd — break-glass if you later change Winlogon Shell

Forge updates: Check-ClevosUpdate.ps1 / clevos-tray.exe query GitHub+GitLab only.
One-liner (after Release assets exist):
  irm https://github.com/paradigm-threat/clevos/releases/latest/download/install.ps1 | iex
