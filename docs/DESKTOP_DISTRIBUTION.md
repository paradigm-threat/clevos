# Desktop distribution (clevos)

## Primary path: forge Releases + one-liners

Host identical assets on **GitHub** `paradigm-threat/clevos` and **GitLab** `clevertree/clevos` Releases:

| Asset | Purpose |
|-------|---------|
| `clevos-windows-w3.zip` | Win scripts + optional `clevos-tray.exe` |
| `install.ps1` | Windows one-liner entry |
| `install-clevos-desktop.sh` | Linux/macOS installer |
| `clevos-tray-linux-x86_64` | Linux companion binary |
| `clevos-tray.exe` / macOS binary | Native tray when CI builds with `native-tray` |

Update alerts (tray + shell) query **only** those forges’ Releases APIs.

## Winget / Scoop / Flatpak (later)

| Channel | Notes |
|---------|-------|
| winget | Package id e.g. `Clevertree.Clevos`; needs HTTPS installer + manifests; private source for lab |
| Scoop | Bucket with zip URL from GitHub Releases |
| Flatpak | Future if native host grows beyond tray |
| Homebrew cask | macOS after DMG/tray binary stable |

Not required for W3 smoke — one-liners + SMB first.

## SMB lab

`scripts/publish-to-nobiserv.sh` → `\\nobiserv.local\Public\Relay\clevos-windows\`
