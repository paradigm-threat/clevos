//! Windows / macOS tray via tray-icon + tao.

use crate::common::{
    check_for_updates, mcp_tool_call, notify_msg, notify_update, open_clevos_mode, UpdateInfo,
    EMBEDDED_VERSION,
};
use anyhow::Result;
use semver::Version;
use std::sync::{Arc, Mutex};
use tao::{
    event::Event,
    event_loop::{ControlFlow, EventLoopBuilder},
};
use tray_icon::{
    menu::{Menu, MenuEvent, MenuItem, PredefinedMenuItem},
    TrayIconBuilder, TrayIconEvent,
};

fn load_icon() -> tray_icon::Icon {
    let bytes = include_bytes!("../../assets/tray-icon.png");
    let img = image::load_from_memory(bytes)
        .expect("tray icon png")
        .into_rgba8();
    let (w, h) = img.dimensions();
    tray_icon::Icon::from_rgba(img.into_raw(), w, h).expect("tray icon rgba")
}

pub fn run(url: String, local_ver: Version, interval_secs: u64, mcp_base: String) -> Result<()> {
    let update_slot: Arc<Mutex<Option<UpdateInfo>>> = Arc::new(Mutex::new(None));
    let update_slot_bg = update_slot.clone();
    let local_bg = local_ver.clone();
    std::thread::spawn(move || {
        if let Some(info) = check_for_updates(&local_bg) {
            notify_update(&info);
            if let Ok(mut g) = update_slot_bg.lock() {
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
                if let Ok(mut g) = update_slot_bg.lock() {
                    *g = Some(info);
                }
            }
        }
    });

    let event_loop = EventLoopBuilder::new().build();
    let menu = Menu::new();
    let open_fs = MenuItem::new("Open fullscreen", true, None);
    let open_win = MenuItem::new("Open windowed", true, None);
    let recv_enter = MenuItem::new("Enter receiver mode", true, None);
    let recv_leave = MenuItem::new("Leave receiver mode", true, None);
    let update_i = MenuItem::new("Check for updates", true, None);
    let install_i = MenuItem::new("Install / update instructions", true, None);
    let quit_i = MenuItem::new("Quit", true, None);
    menu.append(&open_fs)?;
    menu.append(&open_win)?;
    menu.append(&PredefinedMenuItem::separator())?;
    menu.append(&recv_enter)?;
    menu.append(&recv_leave)?;
    menu.append(&PredefinedMenuItem::separator())?;
    menu.append(&update_i)?;
    menu.append(&install_i)?;
    menu.append(&PredefinedMenuItem::separator())?;
    menu.append(&quit_i)?;

    let open_fs_id = open_fs.id().clone();
    let open_win_id = open_win.id().clone();
    let recv_enter_id = recv_enter.id().clone();
    let recv_leave_id = recv_leave.id().clone();
    let update_id = update_i.id().clone();
    let install_id = install_i.id().clone();
    let quit_id = quit_i.id().clone();

    let mut tray = Some(
        TrayIconBuilder::new()
            .with_menu(Box::new(menu))
            .with_tooltip(format!("clevos {EMBEDDED_VERSION}"))
            .with_icon(load_icon())
            .build()?,
    );

    let menu_channel = MenuEvent::receiver();
    let tray_channel = TrayIconEvent::receiver();
    let url_loop = url.clone();
    let mcp_loop = mcp_base.clone();

    event_loop.run(move |event, _, control_flow| {
        *control_flow = ControlFlow::Wait;
        if let Event::NewEvents(_) = event {
            // pump
        }
        while let Ok(_) = tray_channel.try_recv() {
            let _ = open_clevos_mode(&url_loop, true);
        }
        while let Ok(event) = menu_channel.try_recv() {
            if event.id == open_fs_id {
                let _ = open_clevos_mode(&url_loop, true);
            } else if event.id == open_win_id {
                let _ = open_clevos_mode(&url_loop, false);
            } else if event.id == recv_enter_id {
                let base = mcp_loop.clone();
                std::thread::spawn(move || {
                    match mcp_tool_call(
                        &base,
                        "os_receiver_enter",
                        serde_json::json!({ "confirm": true }),
                    ) {
                        Ok(_) => notify_msg("clevos", "Receiver mode: enter requested."),
                        Err(e) => notify_msg(
                            "clevos",
                            &format!("Receiver MCP unreachable ({e}). Toggle in Settings instead."),
                        ),
                    }
                });
            } else if event.id == recv_leave_id {
                let base = mcp_loop.clone();
                std::thread::spawn(move || {
                    match mcp_tool_call(&base, "os_receiver_leave", serde_json::json!({})) {
                        Ok(_) => notify_msg("clevos", "Receiver mode: leave requested."),
                        Err(e) => notify_msg(
                            "clevos",
                            &format!("Receiver MCP unreachable ({e}). Toggle in Settings instead."),
                        ),
                    }
                });
            } else if event.id == update_id {
                let local = local_ver.clone();
                let slot = update_slot.clone();
                std::thread::spawn(move || {
                    if let Some(info) = check_for_updates(&local) {
                        notify_update(&info);
                        if let Ok(mut g) = slot.lock() {
                            *g = Some(info);
                        }
                    } else {
                        notify_msg(
                            "clevos",
                            "You're on the latest release (or no forge release yet).",
                        );
                    }
                });
            } else if event.id == install_id {
                let page = update_slot
                    .lock()
                    .ok()
                    .and_then(|g| g.as_ref().map(|i| i.page.clone()))
                    .unwrap_or_else(|| {
                        "https://github.com/paradigm-threat/clevos/releases/latest".into()
                    });
                let _ = open::that(page);
            } else if event.id == quit_id {
                tray.take();
                *control_flow = ControlFlow::Exit;
            }
        }
    });
}
