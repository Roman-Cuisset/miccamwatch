# MicCamWatch v0.24.0 — Release Notes

## Highlights

- **Desktop design system & integrated UI**: Complete visual redesign across Overview, Controls, History, Settings, Diagnostics, and About with an integrated 40 px Windows title bar, Fluent 40×20 switches, crisp typography (`Segoe UI Variable`), and light/dark/system themes.
- **Immediate active-app clarity**: The Overview Microphone and Camera hero cards display **every** confirmed active application simultaneously in both simple and advanced modes, with friendly names (e.g. `ktalk.exe` → `Kontur Talk`), read-only local icons, observed durations, and explicit `Unidentified application` when attribution is unavailable.
- **Expanded per-application privacy rules (Windows packaged apps)**: Combines `ConsentStore`, installed MSIX/UWP `AppxManifest.xml` capability discovery (including apps that have never opened mic/cam yet), and informational listing of observed classic Win32 (`NonPackaged`) apps with a `Compatible only` filter. Owned-only restore backs up the exact prior registry value.
- **Native Windows notifications fix**: Sets `IconUri` / `IconBackgroundColor` on `HKCU\Software\Classes\AppUserModelId\MicCamWatch.MicCamWatch`, upgrades to `ToastGeneric` XML with `appLogoOverride`, and delivers concise human-friendly messages in all 7 languages by default (`detailed_notifications = false`).
- **Windows autostart fix**: Normalizes legacy verbatim `\\?\X:\...` paths in `src/autostart.rs` and `src/updater/msi_actions.rs`, resolving false `unmanaged MicCamWatch Run value` errors.
- **Local network metadata correlation (opt-in)**: Disabled by default; counts active TCP/UDP sockets per active mic/cam PID (`iphlpapi.dll` on Windows, `/proc/net` on Linux) with zero packet inspection and an explicit disclaimer that simultaneous network activity does not prove audio/video transmission.
- **Original synthesized sound alerts**: Cooldown-guarded pure sine chimes generated in memory with independent toggles for mic start, camera start, stop, and protection outcomes.
- **Diagnostics & coordinated lock clarity**: `mcw busy [--json]`, `mcw privacy-lock status [--json]`, and `mcw notifications test [--detailed]`.

## Platform capabilities & honest limitations

| Platform | Per-app blocking | Network metadata correlation | Notes |
| --- | --- | --- | --- |
| Windows x64 | **Packaged (MSIX/Store/AppContainer)** via HKCU `ConsentStore` | Yes (`iphlpapi.dll`, opt-in) | Classic Win32 (`NonPackaged`) apps cannot be blocked per app by Windows ConsentStore (verified on Windows 11 26H2); shown as informational only. |
| Linux x64 / ARM64 | Unavailable (rule store ready) | Yes (`/proc/net`, opt-in, same-user) | Native Flatpak/PipeWire blocking awaits live Linux qualification. |
| macOS Intel / Apple Silicon | Unavailable (TCC/SIP protected) | Unavailable without elevated privileges | Guidance only; never modifies `TCC.db`. |

- **Push-to-talk**: Deferred (unsafe without a persistent keyboard hook on Windows, no standard Wayland API, requires Input Monitoring on macOS).
- **Software microphone mute ≠ access denial**: Explicitly distinguished across CLI, TUI, GUI, and `mcw privacy-lock status`.
- **Legacy native window**: Retained strictly as an internal launch-failure recovery fallback (`docs/LEGACY_UI_INVENTORY.md`); all normal entry points open Flutter.
- **Windows Authenticode & macOS notarization**: Not configured; verify checksums (`SHA256SUMS`) and provenance attestations.

## Downgrading from v0.24.0 to v0.23.0

Because `v0.24.0` uses a higher MSI `ProductVersion` than `v0.23.0`, Windows Installer blocks direct downgrade (`MajorUpgrade DowngradeErrorMessage`). To revert:
1. Uninstall `MicCamWatch` v0.24.0 from Windows Settings → Apps (preserves `%APPDATA%\MicCamWatch` and `%LOCALAPPDATA%\MicCamWatch`).
2. Run the verified `v0.23.0` MSI (`miccamwatch-hybrid-windows-x86_64.msi`).
