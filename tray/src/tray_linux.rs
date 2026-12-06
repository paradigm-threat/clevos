//! Linux StatusNotifierItem tray via ksni (no GTK).

use crate::common::{
    check_for_updates, mcp_tool_call, notify_msg, notify_update, open_clevos_mode, UpdateInfo,
    EMBEDDED_VERSION,
};
use anyhow::Result;
use ksni::menu::*;
use ksni::TrayService;
use semver::Version;
use std::sync::{Arc, Mutex};

struct ClevosTray {
    url: String,
    mcp_base: String,
    local: Version,
    update: Arc<Mutex<Option<UpdateInfo>>>,
}

impl ksni::Tray for ClevosTray {
    fn id(&self) -> String {
        "clevos-tray".into()
    }

    fn title(&self) -> String {
        format!("clevos {EMBEDDED_VERSION}")
    }

    fn icon_name(&self) -> String {
        "applications-internet".into()
    }

    fn menu(&self) -> Vec<MenuItem<Self>> {
        vec![
            StandardItem {
                label: "Open fullscreen".into(),
                activate: Box::new(|tray: &mut Self| {
                    let _ = open_clevos_mode(&tray.url, true);
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Open windowed".into(),
                activate: Box::new(|tray: &mut Self| {
                    let _ = open_clevos_mode(&tray.url, false);
                }),
                ..Default::default()
            }
            .into(),
            MenuItem::Separator,
            StandardItem {
                label: "Enter receiver mode".into(),
                activate: Box::new(|tray: &mut Self| {
                    match mcp_tool_call(
                        &tray.mcp_base,
                        "os_receiver_enter",
                        serde_json::json!({ "confirm": true }),
                    ) {
                        Ok(_) => notify_msg("clevos", "Receiver mode: enter requested."),
                        Err(e) => notify_msg(
                            "clevos",
                            &format!("Receiver MCP unreachable ({e}). Toggle in Settings instead."),
                        ),
                    }
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Leave receiver mode".into(),
                activate: Box::new(|tray: &mut Self| {
                    match mcp_tool_call(&tray.mcp_base, "os_receiver_leave", serde_json::json!({})) {
                        Ok(_) => notify_msg("clevos", "Receiver mode: leave requested."),
                        Err(e) => notify_msg(
                            "clevos",
                            &format!("Receiver MCP unreachable ({e}). Toggle in Settings instead."),
                        ),
                    }
                }),
                ..Default::default()
            }
            .into(),
            MenuItem::Separator,
            StandardItem {
                label: "Check for updates".into(),
                activate: Box::new(|tray: &mut Self| {
                    if let Some(info) = check_for_updates(&tray.local) {
                        notify_update(&info);
                        if let Ok(mut g) = tray.update.lock() {
                            *g = Some(info);
                        }
                    } else {
                        notify_msg(
                            "clevos",
                            "You're on the latest release (or no forge release yet).",
                        );
                    }
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Install / update instructions".into(),
                activate: Box::new(|tray: &mut Self| {
                    let page = tray
                        .update
                        .lock()
                        .ok()
                        .and_then(|g| g.as_ref().map(|i| i.page.clone()))
                        .unwrap_or_else(|| {
                            "https://github.com/paradigm-threat/clevos/releases/latest".into()
                        });
                    let _ = open::that(page);
                }),
                ..Default::default()
            }
            .into(),
            MenuItem::Separator,
            StandardItem {
                label: "Quit".into(),
                activate: Box::new(|_| std::process::exit(0)),
                ..Default::default()
            }
            .into(),
        ]
    }

    fn activate(&mut self, _x: i32, _y: i32) {
        let _ = open_clevos_mode(&self.url, true);
    }
}

pub fn run(url: String, local: Version, interval_secs: u64, mcp_base: String) -> Result<()> {
    let update = Arc::new(Mutex::new(None));
    let update_bg = update.clone();
    let local_bg = local.clone();
    std::thread::spawn(move || {
        if let Some(info) = check_for_updates(&local_bg) {
            notify_update(&info);
            if let Ok(mut g) = update_bg.lock() {
                *g = Some(info);
            }
        }
        if interval_secs == 0 {
            return;
        }
        loop {
            std::thread::sleep(std::time::Duration::from_secs(interval_secs));
            if let Some(info) = check_for_updates(&local_bg) {
                notify_update(&info);
                if let Ok(mut g) = update_bg.lock() {
                    *g = Some(info);
                }
            }
        }
    });

    let tray = ClevosTray {
        url,
        mcp_base,
        local,
        update,
    };
    TrayService::new(tray)
        .run()
        .map_err(|e| anyhow::anyhow!("ksni tray: {e}"))?;
    Ok(())
}
