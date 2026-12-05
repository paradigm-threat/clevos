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

```bash
cargo build -p clevos-tray --release
./target/release/clevos-tray                  # open shell + update check + stay resident
./target/release/clevos-tray --check-updates  # one-shot forge check
# OS system tray icon (needs libdbus/gtk on Linux):
cargo build -p clevos-tray --release --features native-tray
```

Update checks hit **only** GitHub + GitLab `clevos` Releases APIs.

## Version

See [`version.json`](version.json).
