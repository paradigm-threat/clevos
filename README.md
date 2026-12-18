# clevos (desktop distribution)

Desktop installers and **system tray companion** for the [clevos](https://clevos.app/) web OS.

| Profile | Platform | Notes |
|---------|----------|-------|
| **C** | Ubuntu / Linux | Fullscreen Chromium `--app=` in app mode + **host bridge** `:8765` (GNOME stays underneath) |
| **W3** | Windows | Edge/Chrome `--app=` fullscreen; Explorer underneath |

| Forge | URL |
|-------|-----|
| **GitHub** | https://github.com/paradigm-threat/clevos |
| **GitLab** | https://gitlab.com/clevertree/clevos |

Tip/shell UI lives in `clevos-home` / clevos; **this repo** ships Releases (tray binary + install scripts + Profile C bridge).

## Quick install

**Windows (PowerShell) — Profile W3:**

```powershell
irm https://github.com/paradigm-threat/clevos/releases/latest/download/install.ps1 | iex
```

**Linux — Profile C:**

```bash
curl -fsSL https://github.com/paradigm-threat/clevos/releases/latest/download/install-clevos-desktop.sh | bash
# Smoke: curl -fsS http://127.0.0.1:8765/health
# Open:  clevos   or   gtk-launch clevos
```

Env: `RELAY_WEB_URL` / `CLEVOS_URL`, `CLEVOS_FULLSCREEN=0` (windowed), `CLEVOS_AUTOSTART=1` (opt-in), `CLEVOS_BRIDGE_PORT`, `CLEVOS_HOST_MODE=0` (plain web tab, no app mode).

App mode (host bridge, Exit to Ubuntu) only exists in windows these launchers open: they use a dedicated browser profile whose user agent carries `clevos-host/1`. A normal browser tab on clevos.app never shows host features.

Same U1 contract as relay `clevos/scripts/install-web-launcher.sh`; `scripts/linux/clevos-ubuntu-open.sh` and `clevos-host-bridge.py` are vendored from `relay/clevos/scripts/`.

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
