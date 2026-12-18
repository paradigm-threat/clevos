# Desktop distribution (clevos)

## Primary path: forge Releases + one-liners

Host identical assets on **GitHub** `paradigm-threat/clevos` and **GitLab** `clevertree/clevos` Releases:

| Asset | Purpose |
|-------|---------|
| `clevos-windows-w3.zip` | Win scripts + optional `clevos-tray.exe` |
| `install.ps1` | Windows one-liner entry |
| `install-clevos-desktop.sh` | Linux/macOS entry point (runs `install-clevos-desktop-linux.sh` or `-macos.sh`) |
| `clevos-tray-linux-x86_64` (+ alias `clevos-tray`) | Linux companion binary |
| `clevos-tray.exe` / macOS binary | Native tray when CI builds with `native-tray` |
| `version.json` | Local version + default URL for installers |
| `components.version.json` | Pinned clevertree-components release (URLs + sha256); see [`NATIVE_COMPONENTS.md`](NATIVE_COMPONENTS.md) |
| `install-clevertree-components.sh` / `Install-ClevertreeComponents.ps1` | Native Music + Chat and the `clevertree://` scheme; called by the installers above |

Update alerts (tray + shell) query **only** those forges’ Releases APIs (`api.github.com` + `gitlab.com`, no redirects).

### Tray modes

| Mode | Build | Behavior |
|------|-------|----------|
| Default | `cargo build -p clevos-tray --release` | Open shell, forge check, OS notifications, periodic re-check (`CLEVOS_UPDATE_INTERVAL_HOURS`, default 6) |
| Native tray | `--features native-tray` | Same + StatusNotifier / tray-icon menu (needs dbus/GTK on Linux; CI uses this) |

Quiet failures: offline / HTTP errors never surface to the user; only a newer forge tag posts a notification.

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
