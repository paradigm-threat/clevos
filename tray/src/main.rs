//! clevos desktop companion: open web shell, forge update check, OS notifications.
//! Optional `--features native-tray` for StatusNotifier / tray-icon when system libs exist.

#[cfg(all(feature = "native-tray", target_os = "linux"))]
mod tray_linux;
#[cfg(all(feature = "native-tray", any(target_os = "windows", target_os = "macos")))]
mod tray_gui;

mod common;

use anyhow::Result;
use clap::Parser;
use common::{check_for_updates, notify_update, open_clevos, parse_ver, Args, EMBEDDED_VERSION};

fn main() -> Result<()> {
    let args = Args::parse();
    let mut url = args.url.clone();
    let mut local_ver = parse_ver(EMBEDDED_VERSION).unwrap_or_else(|| semver::Version::new(0, 1, 0));

    if let Some(path) = &args.version_json {
        if let Ok(raw) = std::fs::read_to_string(path) {
            if let Ok(vf) = serde_json::from_str::<common::VersionFile>(&raw) {
                if let Some(v) = vf.version.as_deref().and_then(parse_ver) {
                    local_ver = v;
                }
                if let Some(u) = vf.clevos_url {
                    url = u;
                }
            }
        }
    }

    if args.check_updates {
        match check_for_updates(&local_ver) {
            Some(info) => {
                println!(
                    "update_available version={} source={} page={}",
                    info.version, info.source, info.page
                );
                notify_update(&info);
            }
            None => println!("up_to_date version={local_ver}"),
        }
        return Ok(());
    }

    if !args.no_open {
        let _ = open_clevos(&url);
    }

    // Always run a launch-time update check (OS notification if newer)
    let local_bg = local_ver.clone();
    std::thread::spawn(move || {
        if let Some(info) = check_for_updates(&local_bg) {
            notify_update(&info);
        }
    });

    #[cfg(all(feature = "native-tray", target_os = "linux"))]
    {
        return tray_linux::run(url, local_ver);
    }
    #[cfg(all(feature = "native-tray", any(target_os = "windows", target_os = "macos")))]
    {
        return tray_gui::run(url, local_ver);
    }

    // Default: daemonize-lite — keep process alive for notifications / future tray IPC
    eprintln!(
        "clevos-tray {EMBEDDED_VERSION}: running (notifications + update check). \
         Build with --features native-tray for OS system tray icon. Ctrl-C to quit."
    );
    loop {
        std::thread::sleep(std::time::Duration::from_secs(3600));
        if let Some(info) = check_for_updates(&local_ver) {
            notify_update(&info);
        }
    }
}
