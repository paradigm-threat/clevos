# clevos (desktop distribution)

Desktop installers and **system tray companion** for the [clevos](https://clevos.app/) web OS (Profile W3: Edge/Chrome `--app=`).

| Forge | URL |
|-------|-----|
| **GitHub** | https://github.com/paradigm-threat/clevos |
| **GitLab** | https://gitlab.com/clevertree/clevos |

Tip/shell UI lives in `clevos-home` / relay-os; **this repo** ships Releases (tray binary + install scripts).

## Quick install

**Windows (PowerShell):**

```powershell
irm https://github.com/paradigm-threat/clevos/releases/latest/download/install.ps1 | iex
```

**Linux:**

```bash
curl -fsSL https://github.com/paradigm-threat/clevos/releases/latest/download/install-clevos-desktop.sh | bash
```

**macOS:**

```bash
curl -fsSL https://github.com/paradigm-threat/clevos/releases/latest/download/install-clevos-desktop.sh | bash
# (same script name; macOS path auto-detected — use scripts/macos/ from a clone if needed)
```

Lab mirror: `\\nobiserv.local\Public\Relay\clevos-windows\`

## clevos-tray

Default build needs **no** GTK/dbus — opens the web shell, checks forge Releases, posts OS notifications, and stays resident.

```bash
cargo build -p clevos-tray --release
./target/release/clevos-tray                  # open shell + update check + stay resident
./target/release/clevos-tray --check-updates  # one-shot forge check
./target/release/clevos-tray --no-open --update-interval-hours 6
# OS system tray icon (StatusNotifier / tray-icon; needs libdbus + GTK on Linux):
cargo build -p clevos-tray --release --features native-tray
```

Env: `CLEVOS_URL`, `CLEVOS_VERSION_JSON`, `CLEVOS_UPDATE_INTERVAL_HOURS` (default `6`; `0` = launch-time check only).

Update checks hit **only** `api.github.com` + `gitlab.com` (no redirects). Local version comes from `--version-json`, then `version.json` beside the binary, then the embedded crate version.

Local smoke: `bash scripts/smoke-desktop.sh`

## Version

See [`version.json`](version.json).
