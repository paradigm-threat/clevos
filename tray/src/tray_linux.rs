//! Linux StatusNotifierItem tray via ksni — menu from tip client hook cache.

use crate::common::{
    check_for_updates, mcp_tool_call, notify_msg, notify_update, open_clevos_mode, UpdateInfo,
    EMBEDDED_VERSION,
};
use crate::menu_cache::{MenuCache, MenuDoc, MenuItemDoc};
use anyhow::Result;
use ksni::menu::*;
use ksni::{Status, ToolTip, TrayService};
use semver::Version;
use std::sync::{Arc, Mutex};

struct ClevosTray {
    url: String,
    mcp_base: String,
    local: Version,
    update: Arc<Mutex<Option<UpdateInfo>>>,
    menu: MenuCache,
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

    fn status(&self) -> Status {
        let doc = self.menu.snapshot();
        if doc.attention || doc.inbox_unread > 0 {
            Status::NeedsAttention
        } else {
            Status::Active
        }
    }

    fn tool_tip(&self) -> ToolTip {
        let doc = self.menu.snapshot();
        ToolTip {
            icon_name: String::new(),
            icon_pixmap: vec![],
            title: "ClevOS".into(),
            description: if doc.tooltip.is_empty() {
                format!("clevos {EMBEDDED_VERSION}")
            } else {
                doc.tooltip
            },
        }
    }

    fn menu(&self) -> Vec<MenuItem<Self>> {
        // Instant: only the prefetched hook cache (no network).
        let doc = self.menu.snapshot();
        build_menu_items(&doc, &self.url)
    }

    fn activate(&mut self, _x: i32, _y: i32) {
        let doc = self.menu.snapshot();
        if doc.inbox_unread > 0 {
            let inbox = join_url(&self.url, "/inbox/");
            let _ = open_clevos_mode(&inbox, true);
        } else {
            let fleet = join_url(&self.url, "/fleet/");
            let _ = open_clevos_mode(&fleet, true);
        }
    }
}

fn join_url(base: &str, path: &str) -> String {
    let root = base.trim_end_matches('/');
    if path.starts_with("http://") || path.starts_with("https://") {
        return path.to_string();
    }
    format!("{root}{path}")
}

fn build_menu_items(doc: &MenuDoc, shell_url: &str) -> Vec<MenuItem<ClevosTray>> {
    let mut items: Vec<MenuItem<ClevosTray>> = Vec::new();
    if doc.items.is_empty() {
        items.push(
            StandardItem {
                label: "Open ClevOS".into(),
                activate: Box::new(|tray: &mut ClevosTray| {
                    let _ = open_clevos_mode(&tray.url, true);
                }),
                ..Default::default()
            }
            .into(),
        );
    } else {
        for it in &doc.items {
            items.push(item_from_doc(it, shell_url));
        }
    }
    // Always keep a refresh + static fallbacks at the bottom if hook omitted Quit.
    let has_quit = doc.items.iter().any(|i| i.action.eq_ignore_ascii_case("quit"));
    if !has_quit {
        items.push(MenuItem::Separator);
        items.push(
            StandardItem {
                label: "Quit".into(),
                activate: Box::new(|_| std::process::exit(0)),
                ..Default::default()
            }
            .into(),
        );
    }
    items
}

fn item_from_doc(it: &MenuItemDoc, shell_url: &str) -> MenuItem<ClevosTray> {
    if it.is_separator() {
        return MenuItem::Separator;
    }
    if it.is_label_only() || !it.enabled {
        return StandardItem {
            label: it.label.clone(),
            enabled: false,
            ..Default::default()
        }
        .into();
    }
    let action = it.action.to_ascii_lowercase();
    match action.as_str() {
        "quit" => StandardItem {
            label: it.label.clone(),
            icon_name: "application-exit".into(),
            activate: Box::new(|_| std::process::exit(0)),
            ..Default::default()
        }
        .into(),
        "mcp" => {
            let tool = it.tool.clone();
            StandardItem {
                label: it.label.clone(),
                activate: Box::new(move |tray: &mut ClevosTray| {
                    match mcp_tool_call(&tray.mcp_base, &tool, serde_json::json!({})) {
                        Ok(_) => notify_msg("clevos", &format!("MCP {tool} ok")),
                        Err(e) => notify_msg("clevos", &format!("MCP {tool}: {e}")),
                    }
                }),
                ..Default::default()
            }
            .into()
        }
        "open" | _ => {
            let url = if it.url.is_empty() {
                shell_url.to_string()
            } else if it.url.starts_with("http://") || it.url.starts_with("https://") {
                it.url.clone()
            } else {
                join_url(shell_url, &it.url)
            };
            StandardItem {
                label: it.label.clone(),
                activate: Box::new(move |_| {
                    let _ = open_clevos_mode(&url, true);
                }),
                ..Default::default()
            }
            .into()
        }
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

    let menu_interval: u64 = std::env::var("CLEVOS_TRAY_MENU_SECS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(20);
    let menu = MenuCache::new(
        crate::menu_cache::resolve_hook_path(),
        crate::menu_cache::resolve_cache_path(),
        menu_interval,
    );
    menu.clone().spawn_refresh_loop();

    let tray = ClevosTray {
        url,
        mcp_base,
        local,
        update,
        menu,
    };
    TrayService::new(tray)
        .run()
        .map_err(|e| anyhow::anyhow!("ksni tray: {e}"))?;
    Ok(())
}
