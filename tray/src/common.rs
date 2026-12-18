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
    /// Local/fleet gateway for SI MCP (`os_receiver_*`). Default `http://127.0.0.1:8088`.
    #[arg(long, env = "CLEVOS_MCP_BASE", default_value = "http://127.0.0.1:8088")]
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

/// User-agent token that is the page's only signal for app mode (host bridge,
/// Exit chrome). Plain browser tabs never carry it.
pub const HOST_TOKEN: &str = "clevos-host/1";

/// `CLEVOS_HOST_MODE=1`, set by the OS installers (autostart, LaunchAgent, clevos.env.cmd).
pub fn host_mode() -> bool {
    std::env::var("CLEVOS_HOST_MODE").map(|v| v.trim() == "1").unwrap_or(false)
}

/// First dotted version in `text` -> major ("Google Chrome 131.0.6778.85" -> "131").
fn first_major(text: &str) -> Option<String> {
    text.split_whitespace()
        .find(|w| w.contains('.') && w.starts_with(|c: char| c.is_ascii_digit()))
        .and_then(|w| w.split('.').next())
        .map(str::to_string)
}

fn is_edge(bin: &str) -> bool {
    bin.to_ascii_lowercase().contains("edge")
}

fn browser_major(bin: &str) -> Option<String> {
    #[cfg(target_os = "windows")]
    {
        // msedge/chrome --version prints nothing on Windows; the updater beacon has it.
        let key = if is_edge(bin) {
            r"HKCU\Software\Microsoft\Edge\BLBeacon"
        } else {
            r"HKCU\Software\Google\Chrome\BLBeacon"
        };
        let out = Command::new("reg").args(["query", key, "/v", "version"]).output().ok()?;
        first_major(&String::from_utf8_lossy(&out.stdout))
    }
    #[cfg(not(target_os = "windows"))]
    {
        let out = Command::new(bin).arg("--version").output().ok()?;
        first_major(&String::from_utf8_lossy(&out.stdout))
    }
}

/// Standard Chromium user agent for this platform plus [`HOST_TOKEN`].
pub fn host_user_agent(major: &str, edge: bool) -> String {
    #[cfg(target_os = "windows")]
    let platform = "Windows NT 10.0; Win64; x64";
    #[cfg(target_os = "macos")]
    let platform = "Macintosh; Intel Mac OS X 10_15_7";
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    let platform = "X11; Linux x86_64";
    let edg = if edge { format!(" Edg/{major}.0.0.0") } else { String::new() };
    format!(
        "Mozilla/5.0 ({platform}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/{major}.0.0.0 Safari/537.36{edg} {HOST_TOKEN}"
    )
}

/// Dedicated profile per browser: `--user-agent` only applies to a fresh browser process.
fn host_profile_dir(bin: &str) -> PathBuf {
    let name: String = std::path::Path::new(bin)
        .file_name()
        .map(|n| n.to_string_lossy().to_ascii_lowercase().replace(' ', "-"))
        .unwrap_or_else(|| "browser".into());
    #[cfg(target_os = "windows")]
    let root = std::env::var_os("LOCALAPPDATA").map(PathBuf::from).unwrap_or_default().join("clevos");
    #[cfg(target_os = "macos")]
    let root = std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_default()
        .join("Library/Application Support/clevos");
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    let root = {
        let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
        // Snap browsers cannot read hidden dirs like ~/.local/share.
        let snap = if name == "chromium-browser" { "chromium" } else { name.as_str() };
        if std::path::Path::new("/snap/bin").join(snap).exists() {
            return home.join("snap").join(snap).join("common/clevos-profile");
        }
        std::env::var_os("XDG_DATA_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".local/share"))
            .join("clevos")
    };
    root.join("browser").join(name)
}

/// Extra Chromium flags for app mode; empty unless [`host_mode`].
fn host_args(bin: &str) -> Vec<String> {
    if !host_mode() {
        return Vec::new();
    }
    let major = browser_major(bin).unwrap_or_else(|| "131".into());
    let dir = host_profile_dir(bin);
    let _ = std::fs::create_dir_all(&dir);
    vec![
        format!("--user-data-dir={}", dir.display()),
        format!("--user-agent={}", host_user_agent(&major, is_edge(bin))),
    ]
}

/// Launch Edge/Chrome `--app=` with optional Steam-style `--start-fullscreen`.
/// With `CLEVOS_HOST_MODE=1` the window runs in app mode (see [`HOST_TOKEN`]).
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
        cmd.args(host_args(bin));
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

#[cfg(test)]
mod host_mode_tests {
    use super::*;

    #[test]
    fn parses_major_from_version_output() {
        assert_eq!(first_major("Google Chrome 131.0.6778.85").as_deref(), Some("131"));
        assert_eq!(first_major("Chromium 143.0.1 snap").as_deref(), Some("143"));
        assert_eq!(
            first_major("    version    REG_SZ    142.0.3595.53\r\n").as_deref(),
            Some("142")
        );
        assert_eq!(first_major("no version here"), None);
    }

    #[test]
    fn user_agent_carries_host_token() {
        let ua = host_user_agent("131", false);
        assert!(ua.contains("Chrome/131.0.0.0"));
        assert!(ua.ends_with(" clevos-host/1"));
        assert!(!ua.contains("Edg/"));
        assert!(host_user_agent("131", true).contains(" Edg/131.0.0.0 clevos-host/1"));
    }
}
