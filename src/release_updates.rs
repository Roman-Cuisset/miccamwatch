//! Read-only release discovery for the hybrid desktop and its resident owner.
use anyhow::{Context, Result, ensure};
use chrono::{DateTime, Utc};
use semver::Version;
use serde::Deserialize;
use std::{
    io::Read,
    process::{Command, Stdio},
    time::{Duration, Instant},
};

const REPOSITORY: &str = "https://github.com/Roman-Cuisset/miccamwatch";
const RELEASE_API: &str =
    "https://api.github.com/repos/Roman-Cuisset/miccamwatch/releases?per_page=100";
const MAX_RESPONSE: u64 = 4 * 1024 * 1024;

#[derive(Deserialize)]
struct Entry {
    tag_name: String,
    html_url: String,
    draft: bool,
    prerelease: bool,
    body: Option<String>,
    assets: Vec<Asset>,
}

#[derive(Deserialize)]
struct Asset {
    name: String,
    browser_download_url: String,
    digest: Option<String>,
}

pub(crate) struct CompatibleRelease {
    pub tag: String,
    pub available: bool,
    pub notes: String,
}

pub(crate) fn check() -> Result<(Option<CompatibleRelease>, DateTime<Utc>)> {
    #[cfg(windows)]
    let mut command = {
        use std::os::windows::process::CommandExt;
        let mut command =
            Command::new(crate::updater::system_library::system_directory()?.join("curl.exe"));
        command.creation_flags(0x08000000); // CREATE_NO_WINDOW
        command
    };
    #[cfg(unix)]
    let mut command = Command::new("/usr/bin/curl");
    let mut child = command
        .args([
            "--disable",
            "--proto",
            "=https",
            "--tlsv1.2",
            "--fail",
            "--silent",
            "--connect-timeout",
            "4",
            "--max-time",
            "8",
            "--max-filesize",
            "4194304",
            "--header",
            "Accept: application/vnd.github+json",
            "--user-agent",
            "MicCamWatch",
            RELEASE_API,
        ])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .stdout(Stdio::piped())
        .spawn()
        .context("failed to start the native HTTPS client")?;
    let mut response = Vec::new();
    let read = child
        .stdout
        .take()
        .unwrap()
        .take(MAX_RESPONSE + 1)
        .read_to_end(&mut response);
    if read.is_err() || response.len() as u64 > MAX_RESPONSE {
        let _ = child.kill();
    }
    let status = child.wait()?;
    read?;
    ensure!(
        status.success() && response.len() as u64 <= MAX_RESPONSE,
        "could not retrieve bounded public release metadata"
    );
    let releases = serde_json::from_slice::<Vec<Entry>>(&response)?;
    let current = Version::parse(env!("CARGO_PKG_VERSION"))?;
    Ok((compatible(releases, package_names(), &current), Utc::now()))
}

fn package_names() -> &'static [&'static str] {
    match (std::env::consts::OS, std::env::consts::ARCH) {
        ("windows", "x86_64") => &[
            "miccamwatch-hybrid-windows-x86_64.msi",
            "miccamwatch-hybrid-windows-x86_64.zip",
        ],
        ("linux", "x86_64") => &["miccamwatch-hybrid-linux-x86_64.tar.gz"],
        ("linux", "aarch64") => &["miccamwatch-hybrid-linux-aarch64.tar.gz"],
        ("macos", "x86_64") => &["miccamwatch-hybrid-macos-x86_64.dmg"],
        ("macos", "aarch64") => &["miccamwatch-hybrid-macos-aarch64.dmg"],
        _ => &[],
    }
}

fn compatible(
    entries: Vec<Entry>,
    packages: &[&str],
    current: &Version,
) -> Option<CompatibleRelease> {
    fn exact_asset(entry: &Entry, name: &str) -> bool {
        let mut assets = entry.assets.iter().filter(|asset| asset.name == name);
        assets.next().is_some_and(|asset| {
            asset.browser_download_url
                == format!("{REPOSITORY}/releases/download/{}/{name}", entry.tag_name)
                && asset
                    .digest
                    .as_deref()
                    .and_then(|digest| digest.strip_prefix("sha256:"))
                    .is_some_and(|hex| {
                        hex.len() == 64 && hex.bytes().all(|byte| byte.is_ascii_hexdigit())
                    })
        }) && assets.next().is_none()
    }
    entries
        .into_iter()
        .filter_map(|entry| {
            let version = Version::parse(entry.tag_name.strip_prefix('v')?).ok()?;
            if entry.draft
                || entry.prerelease
                || !version.pre.is_empty()
                || !version.build.is_empty()
                || entry.html_url != format!("{REPOSITORY}/releases/tag/{}", entry.tag_name)
                || !exact_asset(&entry, "SHA256SUMS")
                || !packages.iter().any(|name| exact_asset(&entry, name))
            {
                return None;
            }
            Some((version, entry))
        })
        .max_by(|(a, _), (b, _)| a.cmp(b))
        .map(|(version, entry)| CompatibleRelease {
            tag: entry.tag_name,
            available: &version > current,
            notes: entry
                .body
                .unwrap_or_default()
                .chars()
                .filter(|character| !character.is_control() || *character == '\n')
                .take(1500)
                .collect(),
        })
}

pub(crate) struct Schedule {
    next: Instant,
    task: Option<std::thread::JoinHandle<()>>,
}

impl Schedule {
    pub fn new() -> Self {
        Self {
            next: Instant::now() + Duration::from_secs(30),
            task: None,
        }
    }

    pub fn tick(
        &mut self,
        settings: &crate::settings::DesktopSettings,
        lang: crate::i18n::Language,
    ) {
        let now = Instant::now();
        if !settings.automatic_updates || now < self.next {
            return;
        }
        let interval = Duration::from_secs(24 * 60 * 60);
        self.next = now + interval;
        if let Some(elapsed) = settings
            .last_automatic_check
            .and_then(|checked| Utc::now().signed_duration_since(checked).to_std().ok())
            .filter(|elapsed| *elapsed < interval)
        {
            self.next = now + interval - elapsed;
            return;
        }
        if let Some(task) = self.task.take() {
            let _ = task.join();
        }
        self.task = std::thread::Builder::new()
            .name("miccamwatch-release-check".into())
            .spawn(move || {
                if let Err(error) = notify_available(lang) {
                    eprintln!("mcw: release check: {error:#}");
                }
            })
            .ok();
    }
}

impl Drop for Schedule {
    fn drop(&mut self) {
        if let Some(task) = self.task.take() {
            let _ = task.join();
        }
    }
}

fn notify_available(lang: crate::i18n::Language) -> Result<()> {
    let (release, checked) = check()?;
    let updated = crate::settings::Settings::update_desktop_checked(|settings| {
        if settings.automatic_updates {
            settings.last_automatic_check = Some(checked);
        }
        Ok(())
    })?;
    let Some(release) = release.filter(|release| release.available) else {
        return Ok(());
    };
    if !updated.automatic_updates {
        return Ok(());
    }
    let settings = crate::settings::Settings::load_all()?;
    if !settings.desktop.automatic_updates
        || !settings.notifications_enabled
        || settings.notifications_paused()
        || settings.desktop.last_update_notification.as_deref() == Some(release.tag.as_str())
    {
        return Ok(());
    }
    let detail = match lang.code() {
        "fr" => "Mise à jour compatible disponible",
        "de" => "Kompatibles Update verfügbar",
        "es" => "Actualización compatible disponible",
        "ja" => "互換性のある更新を利用できます",
        "zh" => "有兼容的更新可用",
        "ru" => "Доступно совместимое обновление",
        _ => "Compatible update available",
    };
    crate::notify::notify_message("MicCamWatch", &format!("{detail} · {}", release.tag))?;
    crate::settings::Settings::update_desktop_checked(|settings| {
        settings.last_update_notification = Some(release.tag);
        Ok(())
    })?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(tag: &str, asset: &str) -> Entry {
        Entry {
            tag_name: tag.into(),
            html_url: format!("{REPOSITORY}/releases/tag/{tag}"),
            draft: false,
            prerelease: false,
            body: None,
            assets: [asset, "SHA256SUMS"]
                .map(|name| Asset {
                    name: name.into(),
                    browser_download_url: format!("{REPOSITORY}/releases/download/{tag}/{name}"),
                    digest: Some(format!("sha256:{}", "a".repeat(64))),
                })
                .into(),
        }
    }

    #[test]
    fn skips_other_platforms_prereleases_and_unverified_packages() {
        let linux: &str = "miccamwatch-hybrid-linux-x86_64.tar.gz";
        let mut no_digest = entry("v0.25.0", linux);
        no_digest.assets[0].digest = None;
        let eligible = compatible(
            vec![
                entry("v0.24.0", "miccamwatch-hybrid-windows-x86_64.msi"),
                entry("v0.26.0-rc.1", linux),
                no_digest,
                entry("v0.22.2", linux),
            ],
            &[linux],
            &Version::new(0, 22, 0),
        )
        .unwrap();
        assert_eq!(eligible.tag, "v0.22.2");
        assert!(eligible.available);
    }
}
