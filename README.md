<div align="center">

<br />

<img src="docs/assets/readme/logo.svg" width="84" height="84" alt="MicCamWatch official logo" />

# MicCamWatch

**Know when your microphone and camera are in use.**

A privacy-focused desktop monitor for Windows, Linux, and macOS.

<br />

[![Latest release](https://img.shields.io/badge/release-v0.24.0-10B981?style=flat-square&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0)
[![CI](https://img.shields.io/github/actions/workflow/status/Roman-Cuisset/miccamwatch/ci.yml?branch=main&style=flat-square&label=CI&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/actions/workflows/ci.yml)
[![Downloads](https://img.shields.io/github/downloads/Roman-Cuisset/miccamwatch/total?style=flat-square&label=downloads&color=0D9488&labelColor=0F172A)](https://github.com/Roman-Cuisset/miccamwatch/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-38BDF8?style=flat-square&labelColor=0F172A)](LICENSE)
[![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20Linux%20%7C%20macOS-14B8A6?style=flat-square&labelColor=0F172A)](#downloads)

<br />

[Website](https://miccamwatch.pages.dev/) &nbsp;·&nbsp;
[Downloads](#downloads) &nbsp;·&nbsp;
[Documentation](docs/README.md) &nbsp;·&nbsp;
[GitHub](https://github.com/Roman-Cuisset/miccamwatch)

<sub>
<b>English</b> · <a href="docs/i18n/README.fr.md">Français</a>
</sub>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/hero-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/hero-light.svg" />
  <img src="docs/assets/readme/hero-dark.svg" width="900" alt="MicCamWatch v0.24.0 desktop overview showing live Microphone and Camera status cards with active application attribution and elapsed duration" />
</picture>

</div>

<br />

> Most operating systems hide microphone and camera access behind tiny indicator dots. **MicCamWatch** gives you a clear desktop view, local history, native alerts, and supported controls — reading system metadata locally, **without recording audio, capturing video, or sending telemetry.**

<br />

## Why MicCamWatch?

- **Live visibility** — See at a glance when your microphone or camera is actively in use, or merely open and ready.
- **Process attribution when available** — Identify which application is using a device, with an explicit *unidentified* label whenever the OS does not expose reliable identity.
- **Native notifications & alerts** — Get clear desktop notifications and optional gentle synthesized chimes in seven languages (`en`, `fr`, `de`, `es`, `ja`, `zh`, `ru`).
- **Scoped controls & privacy rules** — Mute supported microphones, block supported cameras, and manage per-app permissions where the platform genuinely supports them.
- **Local activity history** — Review recent access events in local time with search, resource filters, and automatic size-based rotation.
- **Built for privacy** — No accounts, no cloud dashboards, no analytics, and no media capture.
- **Cross-platform, free & open source** — Native integrations for Windows, Linux, and macOS under the MIT License.

Detection and controls always respect real operating-system boundaries. MicCamWatch never turns an incomplete observation into a false all-clear or simulates a block the OS does not enforce.

<br />

## How It Works

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/pillars-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/pillars-light.svg" />
  <img src="docs/assets/readme/pillars-dark.svg" width="900" alt="Four steps of MicCamWatch: Observe OS metadata, Identify applications when verifiable, Control supported protections, and Stay informed with alerts and local history" />
</picture>
</div>

<br />

## Inside v0.24.0

Authentic renders of the MicCamWatch **v0.24.0** Flutter interface generated directly from the application codebase using synthetic demonstration data — zero personal data.

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/board-rules-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/board-rules-light.png" />
  <img src="docs/assets/readme/board-rules-dark.png" width="900" alt="MicCamWatch v0.24.0 Controls and per-app protections view showing ConsentStore discovery, owned-only restoration, and classic Win32 limitations" />
</picture>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/board-workspace-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/board-workspace-light.png" />
  <img src="docs/assets/readme/board-workspace-dark.png" width="900" alt="MicCamWatch v0.24.0 Local Activity History and Settings views side by side, featuring searchable history, category tabs, and Fluent switches" />
</picture>

<br /><br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/board-themes-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/board-themes-light.png" />
  <img src="docs/assets/readme/board-themes-dark.png" width="900" alt="MicCamWatch v0.24.0 Overview shown in both Dark Mode and Light Mode side by side" />
</picture>

<sub>Historical v0.17.1 terminal and tray captures remain archived with their provenance in <a href="site/assets/captures.json"><code>site/assets/captures.json</code></a>.</sub>

</div>

<br />

## Hybrid Architecture

MicCamWatch separates its **resident Rust engine** from its **on-demand Flutter interface**. Closing the desktop window leaves monitoring, tray status, notifications, and active protections running in the background.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/architecture-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/architecture-light.svg" />
  <img src="docs/assets/readme/architecture-dark.svg" width="900" alt="MicCamWatch hybrid architecture diagram showing Flutter UI, native tray, CLI/TUI, local IPC protocol v10, resident Rust core, local storage, and Windows/Linux/macOS native integrations" />
</picture>
</div>

<br />

## Downloads

Latest stable release: **[v0.24.0](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0)** (published 2026-12-25)

| Platform | Packages | Requirements & Notes |
| --- | --- | --- |
| **Windows x64** | [MSI](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-windows-x86_64.msi) *(17.2 MiB)* · [ZIP](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-windows-x86_64.zip) *(18.7 MiB)* | Windows 10/11. Per-user MSI adds PATH & Start Menu. **Unsigned** EXEs/MSI. |
| **Linux x64** | [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-linux-x86_64.tar.gz) *(14.7 MiB)* | glibc 2.35+, PipeWire, GTK3 & EGL/GLES for Flutter. |
| **Linux ARM64** | [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-linux-aarch64.tar.gz) *(13.9 MiB)* | Same prerequisites. Hosted-runner qualification only; no physical ARM board certified. |
| **macOS Apple Silicon** | [DMG](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-aarch64.dmg) *(23.5 MiB)* · [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-aarch64.tar.gz) *(20.5 MiB)* | macOS 15+. **Ad-hoc sealed**, not Developer ID signed or notarized. |
| **macOS Intel** | [DMG](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-x86_64.dmg) *(23.7 MiB)* · [tar.gz](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-hybrid-macos-x86_64.tar.gz) *(20.5 MiB)* | macOS 15+. **Ad-hoc sealed**, not Developer ID signed or notarized. |

- **Integrity verification:** Verify every download against [`SHA256SUMS`](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/SHA256SUMS) · [SPDX SBOM](https://github.com/Roman-Cuisset/miccamwatch/releases/download/v0.24.0/miccamwatch-sbom.spdx.json) · [Signing & verification notes](docs/SIGNING.md).
- **WinGet:** Check the version available from the WinGet source with `winget show --id RomanCuisset.MicCamWatch --exact --source winget`. The [v0.24.0 manifest](https://github.com/microsoft/winget-pkgs/pull/517433) has been merged. The MSI and ZIP above are available directly from GitHub.
- **Signing note:** Checksums and provenance attestations verify package origin, not publisher signing or antivirus clearance. Do not bypass Gatekeeper, SmartScreen, or organizational security policies.

<details>
<summary><b>Verify SHA-256 checksums</b></summary>

<br />

```powershell
# Windows (PowerShell) — compare against the matching line in SHA256SUMS
Get-FileHash .\miccamwatch-hybrid-windows-x86_64.msi -Algorithm SHA256
```

```sh
# Linux
sha256sum --check --ignore-missing SHA256SUMS

# macOS
shasum -a 256 miccamwatch-hybrid-macos-aarch64.dmg
```

</details>

<br />

## Quick Start

1. **Install & launch:**
   - **Windows:** Run the per-user MSI, then launch **MicCamWatch** from the Start Menu (or run `mcw-tray.exe --open` from a portable ZIP).
   - **macOS:** Mount the matching DMG, drag `MicCamWatch.app` into **Applications**, and open it from there.
   - **Linux:** Extract the complete hybrid bundle and follow the [managed installation guide](docs/HYBRID_DISTRIBUTION.md).
2. **Check status & health from your terminal:**

```sh
mcw status       # Current microphone/camera observation and health
mcw doctor       # Native capabilities, prerequisites, and coverage limits
mcw top          # Interactive terminal dashboard
mcw tray open    # Open or focus the desktop consultation window
```

<details>
<summary><b>More v0.24.0 CLI commands</b></summary>

<br />

```sh
mcw status --json            # Machine-readable snapshot
mcw rules capabilities       # Real native per-app blocking support
mcw privacy-lock status      # Coordinated mic mute vs. camera block status
mcw busy                     # Diagnose busy or unattributed devices
mcw network                  # Opt-in local socket counts per active PID
mcw history path             # Locate local activity history
mcw config settings-path     # Locate saved preferences
```

Use `mcw --help` or `mcw --lang fr --help` for full localized options. See the [usage guide](docs/USAGE.md) for safe upgrade, profile, and restoration commands.

</details>

<br />

## Platform Capabilities & Limits

Capabilities reflect what each operating system genuinely exposes — **not** uniform promises across platforms.

| Capability | Windows 10/11 (x64) | Linux (x64 / ARM64) | macOS 15+ (ARM64 / Intel) |
| --- | --- | --- | --- |
| **Microphone observation** | WASAPI sessions | Active PipeWire capture links | CoreAudio input activity |
| **Camera observation** | Media Foundation + privacy store | PipeWire links; limited V4L2 handles | CoreMediaIO device running-state |
| **App / PID attribution** | Verified when exposed by the OS | Authenticated PipeWire client + `/proc` | Mic via `libproc`; **camera PID unknown** |
| **Per-app blocking** | **Packaged apps only** (MSIX/Store)¹ | Unavailable *(rule store ready)* | Unavailable *(TCC/SIP protected)*² |
| **Global device controls** | Endpoint SDK mute; camera PnP (UAC) | PipeWire mute; optional Polkit USB helper³ | Writable input mute; manual Restrictions profile |
| **Native notifications** | ToastGeneric with official icon | `org.freedesktop.Notifications` | Native macOS notifications (user-authorized) |
| **Flutter desktop UI** | Included *(integrated 40 px title bar)* | Included *(requires GTK3 & EGL/GLES)* | Included *(AppKit menu bar companion)* |
| **CLI & `mcw top` TUI** | Full support | Full support | Full support |

<sub>
¹ Windows classic Win32 (<code>NonPackaged</code>) executables cannot be blocked per app via <code>ConsentStore</code> (empirically verified on Windows 11 26H2); MicCamWatch marks them informational only and points to global controls. Software microphone mute is not capture permission denial.<br />
² MicCamWatch never modifies <code>TCC.db</code> or weakens SIP.<br />
³ Linux USB <code>uvcvideo</code> camera blocking requires a separate reviewed root helper and explicit Polkit approval; non-USB cameras are unsupported.
</sub>

<br />

## Privacy & Security

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/privacy-flow-dark.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme/privacy-flow-light.svg" />
  <img src="docs/assets/readme/privacy-flow-dark.svg" width="900" alt="MicCamWatch privacy boundary: reads OS metadata locally, never records microphone audio or camera frames, and sends no telemetry" />
</picture>
</div>

<br />

- **No audio recording** — MicCamWatch never opens or stores microphone samples.
- **No camera capture** — It never reads frames, images, or video streams.
- **No telemetry** — Monitoring paths contain no analytics, tracking, or automatic crash uploaders.
- **Local storage** — Settings (`settings.toml`), policy (`policy.toml`), rules (`app-rules.json`), and rotating history (`history.jsonl`, 5 MiB rotation with three backups, no age-based expiry) stay on your computer.
- **Honest network exceptions** — Explicit download/update commands contact GitHub, and an explicitly enabled `trust_policy = "online"` may query OS certificate/revocation or keyserver endpoints.
- **Observation honesty** — An unknown, degraded, or incomplete observation is **not** proof that nothing is accessing your microphone or camera.

Read the [official Privacy Policy](https://miccamwatch.pages.dev/privacy), [`PRIVACY.md`](PRIVACY.md), and [Signing & Safe Handling](docs/SIGNING.md).

<br />

## Under the Hood

- **Rust core & native bridges** — Platform-specific collectors (`WASAPI`, `Media Foundation`, `PipeWire`, `V4L2`, `CoreAudio`, `CoreMediaIO`), policy evaluation, protection ownership, and CLI/TUI live in one shared Rust codebase.
- **On-demand Flutter UI** — A clean desktop design system ([`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md)) with integrated Windows title bar, Fluent 40×20 switches, seven languages, and dark/light/system themes — launched only when needed.
- **Authenticated local IPC (v10)** — Bounded per-user channels connect Flutter, tray/menu bar, and CLI frontends to the resident engine without cloud services or open network ports.
- **Opt-in local socket metadata** — Optional correlation (`network_correlation_enabled = false` by default) counts active TCP/UDP sockets per active PID (`iphlpapi.dll` on Windows, `/proc/net` on Linux) with zero packet inspection; simultaneous network activity never proves audio/video transmission.
- **Original synthesized chimes** — Pure in-memory sine audio alerts with per-event cooldowns and no external sound files.
- **Designed to stay lean** — Resident engine and protections do not depend on keeping Flutter open. See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for documented resource measurements, protocol details, and methodology.

<br />

## Documentation & Community

| Topic | Link |
| --- | --- |
| User guide & commands | [Usage and safety](docs/USAGE.md) |
| Installation, updates & uninstall | [Installation guide](docs/INSTALLATION.md) · [Hybrid distribution](docs/HYBRID_DISTRIBUTION.md) |
| Design system & UI tokens | [Design system](docs/DESIGN_SYSTEM.md) |
| Per-app privacy rules | [Per-app rules](docs/PER_APP_RULES.md) |
| Technical architecture | [Architecture](docs/ARCHITECTURE.md) |
| Signing, provenance & Defender notes | [Signing and safe handling](docs/SIGNING.md) |
| Platform limits & qualification | [Validation](docs/VALIDATION.md) · [v0.24.0 release notes](docs/RELEASE_0.24.0_NOTES.md) |
| Priorities & roadmap | [Roadmap](docs/ROADMAP.md) |
| Report bugs or share feedback | [GitHub Issues](https://github.com/Roman-Cuisset/miccamwatch/issues) |

Before posting diagnostics in an issue, redact usernames, file paths, and private application identities.

---

<div align="center">

<sub>
Licensed under the <a href="LICENSE">MIT License</a> ·
<a href="https://miccamwatch.pages.dev/">miccamwatch.pages.dev</a> ·
<a href="https://miccamwatch.pages.dev/privacy">Privacy Policy</a> ·
<a href="https://github.com/Roman-Cuisset/miccamwatch/releases">Releases</a> ·
<a href="https://github.com/Roman-Cuisset/miccamwatch/issues">Issues</a>
</sub>

</div>
