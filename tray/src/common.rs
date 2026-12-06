use anyhow::{Context, Result};
use clap::Parser;
use notify_rust::Notification;
use semver::Version;
use serde::Deserialize;
use std::path::PathBuf;
use std::process::Command;

pub const EMBEDDED_VERSION: &str = env!("CARGO_PKG_VERSION");
pub const DEFAULT_URL: &str = "https://clevos.app/";
pub const GH_RELEASES: &str = "https://api.github.com/repos/paradigm-threat/clevos/releases/latest";
pub const GL_RELEASES: &str = "https://gitlab.com/api/v4/projects/clevertree%2Fclevos/releases";

#[derive(Parser, Debug)]
#[command(name = "clevos-tray", about = "clevos desktop tray companion")]
pub struct Args {
    #[arg(long, env = "CLEVOS_URL", default_value = DEFAULT_URL)]
    pub url: String,
    #[arg(long)]
    pub no_open: bool,
    #[arg(long)]
    pub check_updates: bool,
    #[arg(long, env = "CLEVOS_VERSION_JSON")]
    pub version_json: Option<PathBuf>,
    /// Hours between background forge checks (0 = launch only). Default 6.
    #[arg(long, env = "CLEVOS_UPDATE_INTERVAL_HOURS", default_value = "6")]
    pub update_interval_hours: u64,
    /// Force windowed launch (overrides `CLEVOS_FULLSCREEN` default-on).
    #[arg(long)]
    pub windowed: bool,
    /// Local/fleet gateway for SI MCP (`os_receiver_*`). Default `http://127.0.0.1:8080`.
    #[arg(long, env = "CLEVOS_MCP_BASE", default_value = "http://127.0.0.1:8080")]
    pub mcp_base: String,
}

#[derive(Debug, Clone)]
pub struct UpdateInfo {
    pub version: String,
    pub source: String,
    pub page: String,
}

#[derive(Deserialize)]
struct GhRelease {
    tag_name: String,
    html_url: String,
}

#[derive(Deserialize)]
struct GlRelease {
    tag_name: String,
    _links: Option<GlLinks>,
}

#[derive(Deserialize)]
struct GlLinks {
    #[serde(rename = "self")]
    self_: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct VersionFile {
    pub version: Option<String>,
    pub clevos_url: Option<String>,
}

pub fn strip_v(tag: &str) -> &str {
    tag.strip_prefix('v').unwrap_or(tag)
}

pub fn parse_ver(s: &str) -> Option<Version> {
    Version::parse(strip_v(s.trim())).ok()
}

fn http_get_json<T: for<'de> Deserialize<'de>>(url: &str) -> Result<T> {
    let host = reqwest::Url::parse(url)
        .ok()
        .and_then(|u| u.host_str().map(|h| h.to_string()))
        .unwrap_or_default();
    // Forge allowlist only — never follow redirects to other hosts for update metadata
    if host != "api.github.com" && host != "gitlab.com" {
        anyhow::bail!("refusing non-forge host: {host}");
    }
    let client = reqwest::blocking::Client::builder()
        .user_agent(format!("clevos-tray/{EMBEDDED_VERSION}"))
        .timeout(std::time::Duration::from_secs(12))
        .redirect(reqwest::redirect::Policy::none())
        .build()?;
    let resp = client.get(url).send().context("release fetch")?;
    if !resp.status().is_success() {
        anyhow::bail!("HTTP {} from {url}", resp.status());
    }
    Ok(resp.json()?)
}

/// Prefer explicit path, then `version.json` beside the executable, then CWD.
pub fn resolve_version_json(explicit: Option<PathBuf>) -> Option<PathBuf> {
    if let Some(p) = explicit {
        if p.is_file() {
            return Some(p);
        }
    }
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let cand = dir.join("version.json");
            if cand.is_file() {
                return Some(cand);
            }
        }
    }
    let cwd = PathBuf::from("version.json");
    if cwd.is_file() {
        return Some(cwd);
    }
    None
}

pub fn check_for_updates(local: &Version) -> Option<UpdateInfo> {
    let mut best: Option<UpdateInfo> = None;

    if let Ok(gh) = http_get_json::<GhRelease>(GH_RELEASES) {
        if let Some(remote) = parse_ver(&gh.tag_name) {
            if &remote > local {
                best = Some(UpdateInfo {
                    version: strip_v(&gh.tag_name).to_string(),
                    source: "GitHub".into(),
                    page: gh.html_url,
                });
            }
        }
    }

    if let Ok(list) = http_get_json::<Vec<GlRelease>>(GL_RELEASES) {
        if let Some(gl) = list.first() {
            if let Some(remote) = parse_ver(&gl.tag_name) {
                let page = gl
                    ._links
                    .as_ref()
                    .and_then(|l| l.self_.clone())
                    .unwrap_or_else(|| "https://gitlab.com/clevertree/clevos/-/releases".into());
                let take = match &best {
                    None => true,
                    Some(b) => parse_ver(&b.version).map(|v| remote > v).unwrap_or(true),
                };
                if take && &remote > local {
                    best = Some(UpdateInfo {
                        version: strip_v(&gl.tag_name).to_string(),
                        source: "GitLab".into(),
                        page,
                    });
                }
            }
        }
    }

    best
}

pub fn notify_update(info: &UpdateInfo) {
    let body = format!(
        "clevos {} available via {}.\nOpen {} to download.",
        info.version, info.source, info.page
    );
    let _ = Notification::new()
        .summary("clevos update available")
        .body(&body)
        .appname("clevos")
        .timeout(notify_rust::Timeout::Milliseconds(12_000))
        .show();
}

#[allow(dead_code)] // used by native-tray menus
pub fn notify_msg(summary: &str, body: &str) {
    let _ = Notification::new()
        .summary(summary)
        .body(body)
        .appname("clevos")
        .show();
}

/// W3.1 default: fullscreen unless `CLEVOS_FULLSCREEN` is 0/false/off.
pub fn fullscreen_preferred() -> bool {
    match std::env::var("CLEVOS_FULLSCREEN") {
        Ok(v) => {
            let t = v.trim();
            !(t == "0" || t.eq_ignore_ascii_case("false") || t.eq_ignore_ascii_case("off"))
        }
        Err(_) => true,
    }
}

#[allow(dead_code)] // used by native-tray menus / callers
pub fn open_clevos(url: &str) -> Result<()> {
    open_clevos_mode(url, fullscreen_preferred())
}

/// Launch Edge/Chrome `--app=` with optional Steam-style `--start-fullscreen`.
pub fn open_clevos_mode(url: &str, fullscreen: bool) -> Result<()> {
    let app_arg = format!("--app={url}");

    #[cfg(target_os = "windows")]
    let bins: &[&str] = &["msedge", "chrome", "microsoft-edge"];
    #[cfg(target_os = "macos")]
    let bins: &[&str] = &[
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
    ];
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    let bins: &[&str] = &[
        "google-chrome",
        "google-chrome-stable",
        "chromium",
        "chromium-browser",
        "microsoft-edge",
    ];

    for bin in bins {
        let mut cmd = Command::new(bin);
        cmd.arg(&app_arg);
        if fullscreen {
            cmd.arg("--start-fullscreen");
        }
        if cmd.spawn().is_ok() {
            return Ok(());
        }
    }

    #[cfg(target_os = "macos")]
    {
        if Command::new("open").arg(url).spawn().is_ok() {
            return Ok(());
        }
    }

    open::that(url).context("open URL in default browser")?;
    Ok(())
}

/// Call SI MCP tool on the local/fleet gateway (best-effort).
#[allow(dead_code)] // used by native-tray receiver menu
pub fn mcp_tool_call(mcp_base: &str, name: &str, arguments: serde_json::Value) -> Result<String> {
    let base = mcp_base.trim_end_matches('/');
    let url = format!("{base}/api/mcp/clevos-os");
    let body = serde_json::json!({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "tools/call",
        "params": { "name": name, "arguments": arguments }
    });
    let client = reqwest::blocking::Client::builder()
        .user_agent(format!("clevos-tray/{EMBEDDED_VERSION}"))
        .timeout(std::time::Duration::from_secs(8))
        .build()?;
    let resp = client
        .post(&url)
        .header("content-type", "application/json")
        .json(&body)
        .send()
        .context("mcp POST")?;
    let status = resp.status();
    let text = resp.text().unwrap_or_default();
    if !status.is_success() {
        anyhow::bail!("MCP HTTP {status}: {text}");
    }
    Ok(text)
}
