## Simpler everyday experience, clearer status cues, and seamless Windows upgrades

MicCamWatch v0.23.0 refines the desktop interface across Windows, Linux, and macOS while keeping the Rust monitoring engine, local storage, and native tray ownership unchanged.

### What changed

- **Simple and advanced modes:** The overview now defaults to a cleaner simple mode focused on live microphone and camera status, with direct protection actions inside the microphone and camera cards whenever supported by your system. Switching between Simple and Advanced mode lives in Settings, keeping all diagnostic, policy, and device-inventory tools available whenever you need them.
- **Clearer distinction between availability, activity, and protection:** Overview cards use distinct color, icon, and text cues to separate confirmed capture activity, active protection, device availability, and unknown states. Under Windows in simple mode, re-enabling a muted microphone exposes an explicit confirmation dialog explaining that all active microphone inputs will be unmuted rather than restoring individual prior mute states.
- **Searchable local history and appearance preferences:** Local history displays local timestamps, supports searching by application or detail, and reveals process details on demand. Appearance settings add system theme tracking alongside explicit light and dark themes, a first-run guide, saved navigation, and configurable update checks.
- **Automatic Windows tray restart after MSI upgrades:** Upgrading an active per-user Windows MSI installation now cleanly stops the resident tray, completes the upgrade, and automatically restarts the updated tray in the active desktop session without elevating privileges, while preserving your settings, theme, and history.
- **Localization and diagnostics polish:** All seven interface languages (English, French, German, Spanish, Russian, Japanese, and Simplified Chinese) are maintained end-to-end, including localized Windows `sensor_activity` diagnostic details.
- **Dependency security update:** Updated `self_update` to `1.3.4` (`cargo audit` reports zero known vulnerabilities).

## Downloads and updates

All five targets share this stable release: Windows x64 (per-user MSI and portable ZIP), Linux x64 and ARM64 (`tar.gz`), and macOS Apple Silicon and Intel (DMG and `tar.gz`).

- **Windows MSI:** Run `miccamwatch-hybrid-windows-x86_64.msi` directly to install or upgrade an existing per-user installation. A running resident tray is automatically restarted after a successful upgrade.
- **Portable Windows, Linux, and macOS:** Follow the documented whole-package update procedure. Linux requires glibc 2.35+, GTK 3, EGL, OpenGL ES (`libgles2` on Ubuntu), and PipeWire for observation.

## Verification and provenance

Compare downloaded files against `SHA256SUMS` (and inspect `miccamwatch-sbom.spdx.json` for software composition). All eight packages and the SPDX SBOM were built, qualified, and attested from commit `f3bb96c68a730b42a6ed648dc3db9d5c40bd8212` in [CI run 51399720596](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/51399720596).

Verify GitHub build provenance attestations with:

```bash
gh attestation verify ./miccamwatch-hybrid-windows-x86_64.msi \
  --repo Roman-Cuisset/miccamwatch \
  --signer-workflow Roman-Cuisset/miccamwatch/.github/workflows/ci.yml \
  --source-digest f3bb96c68a730b42a6ed648dc3db9d5c40bd8212 \
  --signer-digest f3bb96c68a730b42a6ed648dc3db9d5c40bd8212 \
  --deny-self-hosted-runners
```

## Signing and qualification limits

Windows executables and the MSI installer are unsigned (Windows SmartScreen may display a warning). macOS apps carry an ad-hoc seal without an Apple Developer ID signature or notarization (Gatekeeper admission after a browser download was outside this qualification). Keep operating-system security protections enabled.

Qualification covered all five targets on GitHub hosted runners (including active Windows `v0.22.2 → v0.23.0` MSI upgrade with automatic tray restart, Linux x64/ARM64 native SNI menus and managed lifecycle, and macOS Intel/Apple Silicon LaunchServices launch, AppKit menu, and seven-language Aqua smoke) plus manual validation of the final Windows x64 MSI on Windows 11. Qualification does not cover physical capture hardware on macOS or ARM64, macOS sleep and persistent notification permissions, full screen-reader testing, physical display removal, Linux GPU acceleration, Wayland, or Windows standard-user MSI execution where hosted-runner policy enforces `DisableMsi=1`.

## Acknowledgements

Thank you to [@repentandliveholy](https://github.com/repentandliveholy) for testing MicCamWatch on macOS and contributing feedback and issue reports.
