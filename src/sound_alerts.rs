//! Original lightweight synthesized sound alerts (zero external assets).
//! Pure sine chimes generated mathematically in memory with smooth envelopes.

use crate::settings::Settings;
use std::{
    collections::HashMap,
    sync::{Mutex, OnceLock},
    time::{Duration, Instant},
};

const SOUND_COOLDOWN: Duration = Duration::from_secs(4);

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SoundEvent {
    MicStart,
    CamStart,
    CaptureStop,
    ProtectionApplied,
    ProtectionFailed,
}

impl SoundEvent {
    pub fn enabled_in(self, settings: &Settings) -> bool {
        if !settings.sound_enabled {
            return false;
        }
        match self {
            Self::MicStart => settings.sound_mic_start,
            Self::CamStart => settings.sound_cam_start,
            Self::CaptureStop => settings.sound_stop,
            Self::ProtectionApplied | Self::ProtectionFailed => settings.sound_protection,
        }
    }
}

/// Plays a subtle cooldown-guarded chime if enabled in preferences and not
/// muted for the identified application. Critical protection events bypass
/// per-app overrides.
pub fn play_for_app_if_enabled(event: SoundEvent, settings: &Settings, app_id: Option<&str>) {
    if !event.enabled_in(settings) {
        return;
    }
    let is_activity = matches!(
        event,
        SoundEvent::MicStart | SoundEvent::CamStart | SoundEvent::CaptureStop
    );
    if is_activity {
        let is_start = matches!(event, SoundEvent::MicStart | SoundEvent::CamStart);
        if !crate::m2_store::load_cached().should_play_sound(app_id, is_start, true) {
            return;
        }
    }
    if !cooldown_due(event) {
        return;
    }
    play_now(event);
}

/// Plays a subtle cooldown-guarded chime if enabled in preferences.
pub fn play_if_enabled(event: SoundEvent, settings: &Settings) {
    play_for_app_if_enabled(event, settings, None);
}

fn cooldown_due(event: SoundEvent) -> bool {
    static LAST: OnceLock<Mutex<HashMap<SoundEvent, Instant>>> = OnceLock::new();
    let map = LAST.get_or_init(|| Mutex::new(HashMap::new()));
    let Ok(mut guard) = map.lock() else {
        return false;
    };
    let now = Instant::now();
    if let Some(prev) = guard.get(&event)
        && now.saturating_duration_since(*prev) < SOUND_COOLDOWN
    {
        return false;
    }
    guard.insert(event, now);
    true
}

#[cfg(windows)]
fn play_now(event: SoundEvent) {
    use std::ffi::c_void;
    const SND_ASYNC: u32 = 0x0001;
    const SND_NODEFAULT: u32 = 0x0002;
    const SND_MEMORY: u32 = 0x0004;

    #[link(name = "winmm")]
    unsafe extern "system" {
        fn PlaySoundW(psz_sound: *const c_void, hmod: *mut c_void, fdw_sound: u32) -> i32;
    }

    // Keep WAV buffers static so SND_ASYNC playback always reads valid memory.
    let wav = match event {
        SoundEvent::MicStart => {
            static WAV: OnceLock<Vec<u8>> = OnceLock::new();
            WAV.get_or_init(|| synth_wav(&[(523.25, 90), (659.25, 130)], 0.14))
        }
        SoundEvent::CamStart => {
            static WAV: OnceLock<Vec<u8>> = OnceLock::new();
            WAV.get_or_init(|| synth_wav(&[(659.25, 85), (880.0, 140)], 0.15))
        }
        SoundEvent::CaptureStop => {
            static WAV: OnceLock<Vec<u8>> = OnceLock::new();
            WAV.get_or_init(|| synth_wav(&[(587.33, 95), (440.0, 120)], 0.10))
        }
        SoundEvent::ProtectionApplied => {
            static WAV: OnceLock<Vec<u8>> = OnceLock::new();
            WAV.get_or_init(|| synth_wav(&[(440.0, 75), (587.33, 125)], 0.12))
        }
        SoundEvent::ProtectionFailed => {
            static WAV: OnceLock<Vec<u8>> = OnceLock::new();
            WAV.get_or_init(|| synth_wav(&[(293.66, 95), (246.94, 150)], 0.16))
        }
    };
    unsafe {
        let _ = PlaySoundW(
            wav.as_ptr() as *const c_void,
            std::ptr::null_mut(),
            SND_MEMORY | SND_ASYNC | SND_NODEFAULT,
        );
    }
}

#[cfg(not(windows))]
fn play_now(_event: SoundEvent) {
    let _ = crate::platform::play_chime();
}

/// Generates a minimal 16-bit mono PCM WAV buffer with smooth Hann fade envelopes.
#[cfg(any(windows, test))]
fn synth_wav(notes: &[(f32, u32)], volume: f32) -> Vec<u8> {
    let sample_rate = 22_050u32;
    let mut pcm: Vec<i16> = Vec::new();
    let gap = (sample_rate / 40) as usize; // 25 ms subtle separation
    for (idx, &(freq, ms)) in notes.iter().enumerate() {
        if idx > 0 {
            pcm.resize(pcm.len() + gap, 0);
        }
        let frames = ((sample_rate as u64 * ms as u64) / 1000) as usize;
        let fade = (frames / 5).clamp(1, 400);
        for i in 0..frames {
            let t = i as f32 / sample_rate as f32;
            let env = if i < fade {
                i as f32 / fade as f32
            } else if i + fade >= frames {
                (frames - i) as f32 / fade as f32
            } else {
                1.0
            };
            let s = (2.0 * std::f32::consts::PI * freq * t).sin() * env * volume;
            pcm.push((s.clamp(-1.0, 1.0) * i16::MAX as f32) as i16);
        }
    }
    let data_len = (pcm.len() * 2) as u32;
    let mut out = Vec::with_capacity(44 + data_len as usize);
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data_len).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes()); // PCM
    out.extend_from_slice(&1u16.to_le_bytes()); // mono
    out.extend_from_slice(&sample_rate.to_le_bytes());
    out.extend_from_slice(&(sample_rate * 2).to_le_bytes()); // byte rate
    out.extend_from_slice(&2u16.to_le_bytes()); // block align
    out.extend_from_slice(&16u16.to_le_bytes()); // bits per sample
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data_len.to_le_bytes());
    for sample in pcm {
        out.extend_from_slice(&sample.to_le_bytes());
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sound_event_respects_master_and_individual_toggles() {
        let mut s = Settings::default();
        assert!(!SoundEvent::MicStart.enabled_in(&s));
        s.sound_enabled = true;
        assert!(SoundEvent::MicStart.enabled_in(&s));
        assert!(SoundEvent::CamStart.enabled_in(&s));
        assert!(!SoundEvent::CaptureStop.enabled_in(&s));
        s.sound_cam_start = false;
        assert!(!SoundEvent::CamStart.enabled_in(&s));
        s.sound_stop = true;
        assert!(SoundEvent::CaptureStop.enabled_in(&s));
    }

    #[test]
    fn synth_wav_produces_valid_pcm_header() {
        let wav = synth_wav(&[(440.0, 50)], 0.1);
        assert_eq!(&wav[0..4], b"RIFF");
        assert_eq!(&wav[8..12], b"WAVE");
        assert!(wav.len() > 44);
    }
}
