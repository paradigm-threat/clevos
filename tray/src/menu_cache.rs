//! Hook-driven tray menu cache.
//!
//! Background thread runs the tip client hook (`tray-menu.mjs`) which refreshes
//! inbox + cycles MCP tools, then writes JSON. `menu()` / activate only read
//! this cache — zero network on click.

use serde::Deserialize;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

#[derive(Debug, Clone, Default, Deserialize)]
pub struct MenuDoc {
    #[serde(default)]
    pub tooltip: String,
    #[serde(default)]
    pub attention: bool,
    #[serde(default)]
    pub inbox_unread: usize,
    #[serde(default)]
    pub items: Vec<MenuItemDoc>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct MenuItemDoc {
    #[serde(default)]
    pub r#type: String,
    #[serde(default)]
    pub label: String,
    #[serde(default = "default_enabled")]
    pub enabled: bool,
    #[serde(default)]
    pub action: String,
    #[serde(default)]
    pub url: String,
    #[serde(default)]
    pub tool: String,
}

fn default_enabled() -> bool {
    true
}

impl MenuItemDoc {
    pub fn is_separator(&self) -> bool {
        self.r#type.eq_ignore_ascii_case("separator")
    }

    pub fn is_label_only(&self) -> bool {
        self.r#type.eq_ignore_ascii_case("label") || self.action.is_empty() && self.url.is_empty()
    }
}

#[derive(Clone)]
pub struct MenuCache {
    inner: Arc<Mutex<MenuDoc>>,
    path: PathBuf,
    hook: PathBuf,
    interval: Duration,
}

impl MenuCache {
    pub fn new(hook: PathBuf, cache_path: PathBuf, interval_secs: u64) -> Self {
        let interval = Duration::from_secs(interval_secs.max(5));
        let this = Self {
            inner: Arc::new(Mutex::new(MenuDoc {
                tooltip: "ClevOS".into(),
                attention: false,
                inbox_unread: 0,
                items: default_items(),
            })),
            path: cache_path,
            hook,
            interval,
        };
        this.load_file();
        this
    }

    pub fn snapshot(&self) -> MenuDoc {
        self.inner.lock().map(|g| g.clone()).unwrap_or_default()
    }

    pub fn load_file(&self) {
        if let Ok(raw) = std::fs::read_to_string(&self.path) {
            if let Ok(doc) = serde_json::from_str::<MenuDoc>(&raw) {
                if let Ok(mut g) = self.inner.lock() {
                    *g = doc;
                }
            }
        }
    }

    pub fn refresh_once(&self) {
        let _ = run_hook(&self.hook, &self.path);
        self.load_file();
    }

    pub fn spawn_refresh_loop(self) {
        std::thread::Builder::new()
            .name("clevos-tray-menu".into())
            .spawn(move || {
                // Immediate first refresh so first click is warm.
                self.refresh_once();
                let mut last = Instant::now();
                loop {
                    std::thread::sleep(Duration::from_secs(1));
                    // Also pick up external writes to the cache file.
                    if self.path.is_file() {
                        if let Ok(meta) = std::fs::metadata(&self.path) {
                            if let Ok(modified) = meta.modified() {
                                let _ = modified;
                                self.load_file();
                            }
                        }
                    }
                    if last.elapsed() >= self.interval {
                        self.refresh_once();
                        last = Instant::now();
                    }
                }
            })
            .ok();
    }
}

fn default_items() -> Vec<MenuItemDoc> {
    vec![
        MenuItemDoc {
            r#type: String::new(),
            label: "Open ClevOS Fleet".into(),
            enabled: true,
            action: "open".into(),
            url: "https://clevos.app/fleet/".into(),
            tool: String::new(),
        },
        MenuItemDoc {
            r#type: String::new(),
            label: "Open Inbox".into(),
            enabled: true,
            action: "open".into(),
            url: "https://clevos.app/inbox/".into(),
            tool: String::new(),
        },
        MenuItemDoc {
            r#type: "separator".into(),
            label: String::new(),
            enabled: true,
            action: String::new(),
            url: String::new(),
            tool: String::new(),
        },
        MenuItemDoc {
            r#type: "label".into(),
            label: "Refreshing inbox + MCP…".into(),
            enabled: false,
            action: String::new(),
            url: String::new(),
            tool: String::new(),
        },
        MenuItemDoc {
            r#type: "separator".into(),
            label: String::new(),
            enabled: true,
            action: String::new(),
            url: String::new(),
            tool: String::new(),
        },
        MenuItemDoc {
            r#type: String::new(),
            label: "Quit".into(),
            enabled: true,
            action: "quit".into(),
            url: String::new(),
            tool: String::new(),
        },
    ]
}

fn run_hook(hook: &Path, out: &Path) -> Result<(), String> {
    if !hook.is_file() {
        return Err(format!("tray menu hook missing: {}", hook.display()));
    }
    if let Some(parent) = out.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let status = Command::new("node")
        .arg(hook)
        .env("CLEVOS_TRAY_MENU_OUT", out)
        .status()
        .map_err(|e| format!("spawn node: {e}"))?;
    if !status.success() {
        return Err(format!("tray-menu hook exit {status}"));
    }
    Ok(())
}

/// Resolve tip hook path: env → installed copy → ~/.clevos/home → relay checkout under ~/dev.
pub fn resolve_hook_path() -> PathBuf {
    if let Ok(p) = std::env::var("CLEVOS_TRAY_MENU_HOOK") {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return pb;
        }
    }
    let installed = data_home().join("clevos/hooks/tray-menu.mjs");
    let candidates = [
        installed.clone(),
        dirs_home().join(".clevos/home/hooks/client/tray-menu.mjs"),
        dirs_home().join("dev/relay/clevos/tips/clevos-home/hooks/client/tray-menu.mjs"),
    ];
    for c in candidates {
        if c.is_file() {
            return c;
        }
    }
    installed
}

fn data_home() -> PathBuf {
    std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| dirs_home().join(".local/share"))
}

pub fn resolve_cache_path() -> PathBuf {
    if let Ok(p) = std::env::var("CLEVOS_TRAY_MENU_CACHE") {
        return PathBuf::from(p);
    }
    dirs_home().join(".cache/clevos/tray-menu.json")
}

fn dirs_home() -> PathBuf {
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"))
}
