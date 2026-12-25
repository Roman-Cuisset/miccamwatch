//! Friendly local application display names and safe read-only icon extraction.
//! Never fabricates an identity for unattributed or unknown streams.

use std::path::Path;

/// Returns `true` when an observation string indicates an unattributed stream.
pub fn is_unattributed(raw: &str) -> bool {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed == "—" || trimmed == "-" {
        return true;
    }
    let lower = trimmed.to_ascii_lowercase();
    lower.contains("unattributed")
        || lower.contains("non attribu")
        || lower.contains("non identifi")
        || lower == "unknown"
        || lower == "unknown application"
}

/// Maps well-known executable / package identifiers to crisp human-friendly names.
/// Never invents an identity for unattributed streams; strips `.exe`/`.bin`/`.app` otherwise.
pub fn friendly_app_name(raw: &str) -> String {
    let trimmed = raw.trim();
    if is_unattributed(trimmed) {
        return "Unattributed camera stream".to_owned();
    }
    let base = Path::new(trimmed)
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or(trimmed);
    let stripped = strip_known_ext(base);
    let key = stripped.to_ascii_lowercase();
    // Handle Windows Package Family Names (Name_publisherhash).
    let pfn_base = key.split('_').next().unwrap_or(&key);
    let known = match pfn_base {
        "ktalk" | "konturtalk" => Some("Kontur Talk"),
        "zoom" | "zoomworkplace" => Some("Zoom Workplace"),
        "discord" | "discordcanary" | "discordptb" => Some("Discord"),
        "teams" | "ms-teams" | "msteams" => Some("Microsoft Teams"),
        "slack" => Some("Slack"),
        "telegram" | "telegramdesktop" | "telegrammessengerllp.telegramdesktop" => {
            Some("Telegram Desktop")
        }
        "skype" => Some("Skype"),
        "whatsapp" | "5319275a.whatsappdesktop" => Some("WhatsApp"),
        "chrome" | "googlechrome" => Some("Google Chrome"),
        "msedge" | "edge" => Some("Microsoft Edge"),
        "firefox" => Some("Mozilla Firefox"),
        "brave" => Some("Brave"),
        "opera" => Some("Opera"),
        "obs" | "obs32" | "obs64" => Some("OBS Studio"),
        "nvidia broadcast" | "nvidiabroadcast" => Some("NVIDIA Broadcast"),
        "krisp" => Some("Krisp"),
        "audacity" => Some("Audacity"),
        "voicemeeter" | "voicemeeterpro" | "voicemeeter8" => Some("Voicemeeter"),
        "windowscamera" | "microsoft.windowscamera" => Some("Windows Camera"),
        "windowssoundrecorder" | "microsoft.windowssoundrecorder" => Some("Windows Sound Recorder"),
        "xboxgamingoverlay" | "microsoft.xboxgamingoverlay" => Some("Xbox Game Bar"),
        "quickassist" | "microsoftcorporationii.quickassist" => Some("Quick Assist"),
        "bingwallpaper" | "microsoft.bingwallpaper" => Some("Bing Wallpaper"),
        "adobeacrobatdccoreapp" => Some("Adobe Acrobat"),
        "openai.codex" | "codex" => Some("Codex"),
        "raycast.raycast" | "raycast" => Some("Raycast"),
        "windows.immersivecontrolpanel" | "immersivecontrolpanel" => Some("Windows Settings"),
        _ => None,
    };
    if let Some(name) = known {
        return name.to_owned();
    }
    // Strip trailing publisher hash if this looks like a PFN (`Foo.Bar_hash`).
    if let Some((prefix, suffix)) = stripped.rsplit_once('_')
        && suffix.len() >= 11
        && suffix.len() <= 15
        && suffix.bytes().all(|b| b.is_ascii_alphanumeric())
    {
        let short = prefix.rsplit('.').next().unwrap_or(prefix);
        return split_camel_case(short);
    }
    stripped.to_owned()
}

fn strip_known_ext(name: &str) -> &str {
    for ext in [".exe", ".EXE", ".bin", ".app"] {
        if let Some(stripped) = name.strip_suffix(ext) {
            return stripped;
        }
    }
    name
}

fn split_camel_case(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 4);
    let mut prev_lower = false;
    for ch in input.chars() {
        if ch.is_uppercase() && prev_lower {
            out.push(' ');
        }
        prev_lower = ch.is_lowercase();
        out.push(ch);
    }
    out
}

/// Extracts a safe small PNG icon (as base64) for an existing local executable.
/// Strictly read-only, bounded cache (64 entries max), zero new dependencies.
#[cfg(windows)]
pub fn extract_icon_png_base64(exe_path: &str) -> Option<String> {
    use std::{
        collections::HashMap,
        sync::{Mutex, OnceLock},
    };
    static CACHE: OnceLock<Mutex<HashMap<String, Option<String>>>> = OnceLock::new();
    let cache = CACHE.get_or_init(|| Mutex::new(HashMap::new()));
    let trimmed = exe_path.trim();
    if trimmed.is_empty() || trimmed.len() > 1024 {
        return None;
    }
    let normalized = crate::autostart::normalize_windows_path(Path::new(trimmed));
    let key = normalized.to_string_lossy().to_ascii_lowercase();
    if let Ok(guard) = cache.lock()
        && let Some(cached) = guard.get(&key)
    {
        return cached.clone();
    }
    let extracted = if normalized.is_file() {
        extract_windows_file_icon_png(&normalized).map(|bytes| base64_encode(&bytes))
    } else {
        None
    };
    if let Ok(mut guard) = cache.lock() {
        if guard.len() >= 64 {
            guard.clear();
        }
        guard.insert(key, extracted.clone());
    }
    extracted
}

#[cfg(not(windows))]
pub fn extract_icon_png_base64(_exe_path: &str) -> Option<String> {
    None
}

#[cfg(windows)]
fn extract_windows_file_icon_png(path: &Path) -> Option<Vec<u8>> {
    use std::os::windows::ffi::OsStrExt;
    use windows::{
        Win32::{
            Graphics::Gdi::{
                BI_RGB, BITMAP, BITMAPINFO, BITMAPINFOHEADER, CreateCompatibleDC, DIB_RGB_COLORS,
                DeleteDC, DeleteObject, GetDIBits, GetObjectW,
            },
            UI::{
                Shell::{SHFILEINFOW, SHGFI_ICON, SHGFI_SMALLICON, SHGetFileInfoW},
                WindowsAndMessaging::{DestroyIcon, GetIconInfo, ICONINFO},
            },
        },
        core::PCWSTR,
    };

    let wide: Vec<u16> = path.as_os_str().encode_wide().chain(Some(0)).collect();
    let mut sfi = SHFILEINFOW::default();
    let ok = unsafe {
        SHGetFileInfoW(
            PCWSTR(wide.as_ptr()),
            Default::default(),
            Some(&mut sfi),
            std::mem::size_of::<SHFILEINFOW>() as u32,
            SHGFI_ICON | SHGFI_SMALLICON,
        )
    };
    if ok == 0 || sfi.hIcon.is_invalid() {
        return None;
    }
    let hicon = sfi.hIcon;
    let result = (|| -> Option<Vec<u8>> {
        let mut info = ICONINFO::default();
        unsafe { GetIconInfo(hicon, &mut info).ok()? };
        let res = (|| -> Option<Vec<u8>> {
            let hbmp = info.hbmColor;
            if hbmp.is_invalid() {
                return None;
            }
            let mut bm = BITMAP::default();
            let got = unsafe {
                GetObjectW(
                    hbmp.into(),
                    std::mem::size_of::<BITMAP>() as i32,
                    Some(&mut bm as *mut _ as *mut _),
                )
            };
            if got == 0
                || bm.bmWidth <= 0
                || bm.bmHeight <= 0
                || bm.bmWidth > 64
                || bm.bmHeight > 64
            {
                return None;
            }
            let w = bm.bmWidth as usize;
            let h = bm.bmHeight as usize;
            let hdc = unsafe { CreateCompatibleDC(None) };
            if hdc.is_invalid() {
                return None;
            }
            let mut bi = BITMAPINFO {
                bmiHeader: BITMAPINFOHEADER {
                    biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                    biWidth: w as i32,
                    biHeight: -(h as i32), // top-down
                    biPlanes: 1,
                    biBitCount: 32,
                    biCompression: BI_RGB.0,
                    ..Default::default()
                },
                ..Default::default()
            };
            let mut bgra = vec![0u8; w * h * 4];
            let lines = unsafe {
                GetDIBits(
                    hdc,
                    hbmp,
                    0,
                    h as u32,
                    Some(bgra.as_mut_ptr() as *mut _),
                    &mut bi,
                    DIB_RGB_COLORS,
                )
            };
            unsafe {
                let _ = DeleteDC(hdc);
            }
            if lines == 0 {
                return None;
            }
            // Convert BGRA → RGBA and check if alpha is completely zero (legacy icon).
            let mut any_alpha = false;
            let mut rgba = Vec::with_capacity(w * h * 4);
            for chunk in bgra.as_chunks::<4>().0 {
                if chunk[3] != 0 {
                    any_alpha = true;
                }
                rgba.extend_from_slice(&[chunk[2], chunk[1], chunk[0], chunk[3]]);
            }
            if !any_alpha {
                // Opaque fallback when Windows returns RGBX icon without alpha channel.
                for chunk in rgba.as_chunks_mut::<4>().0 {
                    chunk[3] = 255;
                }
            }
            Some(encode_rgba_png(w as u32, h as u32, &rgba))
        })();
        unsafe {
            if !info.hbmColor.is_invalid() {
                let _ = DeleteObject(info.hbmColor.into());
            }
            if !info.hbmMask.is_invalid() {
                let _ = DeleteObject(info.hbmMask.into());
            }
        }
        res
    })();
    unsafe {
        let _ = DestroyIcon(hicon);
    }
    result
}

/// Zero-dependency stored-DEFLATE PNG encoder (valid RFC 1950/2083 PNG).
/// Tiny icons (16×16..32×32) are only 1–4 KB uncompressed — zero compression deps needed.
#[cfg(windows)]
fn encode_rgba_png(width: u32, height: u32, rgba: &[u8]) -> Vec<u8> {
    let stride = (width as usize) * 4;
    let mut raw = Vec::with_capacity((stride + 1) * (height as usize));
    for y in 0..height as usize {
        raw.push(0); // filter type None
        raw.extend_from_slice(&rgba[y * stride..(y + 1) * stride]);
    }
    let mut zlib = Vec::with_capacity(raw.len() + 16);
    zlib.extend_from_slice(&[0x78, 0x01]); // zlib header (no compression preset)
    let chunks: Vec<&[u8]> = raw.chunks(65535).collect();
    for (idx, chunk) in chunks.iter().enumerate() {
        let bfinal = if idx + 1 == chunks.len() { 1u8 } else { 0u8 };
        zlib.push(bfinal);
        let len = chunk.len() as u16;
        zlib.extend_from_slice(&len.to_le_bytes());
        zlib.extend_from_slice(&(!len).to_le_bytes());
        zlib.extend_from_slice(chunk);
    }
    zlib.extend_from_slice(&adler32(&raw).to_be_bytes());

    let mut png = Vec::with_capacity(zlib.len() + 64);
    png.extend_from_slice(b"\x89PNG\r\n\x1a\n");
    let mut ihdr = Vec::with_capacity(13);
    ihdr.extend_from_slice(&width.to_be_bytes());
    ihdr.extend_from_slice(&height.to_be_bytes());
    ihdr.extend_from_slice(&[8, 6, 0, 0, 0]); // 8-bit RGBA
    write_png_chunk(&mut png, b"IHDR", &ihdr);
    write_png_chunk(&mut png, b"IDAT", &zlib);
    write_png_chunk(&mut png, b"IEND", &[]);
    png
}

#[cfg(windows)]
fn write_png_chunk(out: &mut Vec<u8>, kind: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(&(data.len() as u32).to_be_bytes());
    out.extend_from_slice(kind);
    out.extend_from_slice(data);
    let mut crc = 0xffff_ffffu32;
    for &b in kind.iter().chain(data.iter()) {
        crc ^= b as u32;
        for _ in 0..8 {
            crc = if crc & 1 != 0 {
                (crc >> 1) ^ 0xedb8_8320
            } else {
                crc >> 1
            };
        }
    }
    out.extend_from_slice(&(!crc).to_be_bytes());
}

#[cfg(windows)]
fn adler32(data: &[u8]) -> u32 {
    let mut a = 1u32;
    let mut b = 0u32;
    for &byte in data {
        a = (a + byte as u32) % 65521;
        b = (b + a) % 65521;
    }
    (b << 16) | a
}

#[cfg(windows)]
fn base64_encode(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as usize;
        let b1 = chunk.get(1).copied().unwrap_or(0) as usize;
        let b2 = chunk.get(2).copied().unwrap_or(0) as usize;
        let triple = (b0 << 16) | (b1 << 8) | b2;
        out.push(TABLE[(triple >> 18) & 0x3f] as char);
        out.push(TABLE[(triple >> 12) & 0x3f] as char);
        out.push(if chunk.len() > 1 {
            TABLE[(triple >> 6) & 0x3f] as char
        } else {
            '='
        });
        out.push(if chunk.len() > 2 {
            TABLE[triple & 0x3f] as char
        } else {
            '='
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn friendly_names_map_known_apps_and_preserve_uncertainty() {
        assert_eq!(friendly_app_name("ktalk.exe"), "Kontur Talk");
        assert_eq!(friendly_app_name("Zoom.exe"), "Zoom Workplace");
        assert_eq!(friendly_app_name("discord.exe"), "Discord");
        assert_eq!(
            friendly_app_name("Microsoft.WindowsCamera_8wekyb3d8bbwe"),
            "Windows Camera"
        );
        assert_eq!(
            friendly_app_name("AdobeAcrobatDCCoreApp_33qsgwvbcw8mw"),
            "Adobe Acrobat"
        );
        assert_eq!(
            friendly_app_name("Unattributed camera stream"),
            "Unattributed camera stream"
        );
        assert_eq!(friendly_app_name(""), "Unattributed camera stream");
        assert_eq!(friendly_app_name("CustomRecorder.exe"), "CustomRecorder");
    }

    #[cfg(windows)]
    #[test]
    fn png_encoder_emits_valid_signature_and_base64() {
        let png = encode_rgba_png(2, 2, &[255; 16]);
        assert!(png.starts_with(b"\x89PNG\r\n\x1a\n"));
        let b64 = base64_encode(&png);
        assert!(!b64.is_empty());
    }
}
