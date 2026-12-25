# MicCamWatch roadmap

[Français](i18n/ROADMAP.fr.md) · [Releases](https://github.com/Roman-Cuisset/miccamwatch/releases) · [Documentation](https://miccamwatch.pages.dev/en/documentation) · [Technical archive](ROADMAP-HISTORY.md)

MicCamWatch helps people see when their microphone or camera is in use and manage protection within the limits of their operating system. It focuses on Windows, Linux and macOS desktops. The native Rust engine stays lightweight in the background, and the Flutter interface opens on demand.

## Release plan

| Version | Focus | Status |
| --- | --- | --- |
| [v0.24.0](#v0240) | Desktop redesign and privacy controls | Completed and released |
| [v0.25.0](#v0250) | Automation & Integrations | Planned |
| [v0.26.0](#v0260) | Distribution & Accessibility | Planned |
| [v0.27.0](#v0270) | Detection & Protection | Planned |
| [v0.28.0](#v0280) | Performance & Consolidation | Planned |
| [v0.29.0](#v0290) | Release Readiness | Planned |
| [v1.0.0](#v100) | First Major Stable Release | Subject to qualification |

The plan has no fixed release dates. **Conditional** items require feasibility and qualification. **Study** items have no delivery commitment. Closed historical work is recorded in the [technical archive](ROADMAP-HISTORY.md).

### v0.24.0

The v0.24.0 milestone is complete. [GitHub release and downloads](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.24.0) · [Release notes and platform limits](RELEASE_0.24.0_NOTES.md)

- The hybrid architecture pairs a native Rust engine, CLI, TUI and tray with an on-demand Flutter interface. The redesigned desktop UI offers simple and advanced modes and light, dark and system themes.
- Microphone and camera monitoring report the evidence available on each OS. Application attribution depends on the native collector and permissions. For example, macOS can observe camera device activity without identifying the application.
- Windows per-app microphone and camera protections apply to compatible packaged apps. Classic Win32 entries are informational, and equivalent per-app blocking is unavailable on Linux and macOS in this release.
- Native notifications and optional sound alerts use the desktop session’s services. Optional local network correlation on Windows and Linux counts sockets for observed processes. It inspects no packet contents and cannot establish whether media was transmitted.
- The release includes busy-device diagnostics (`mcw busy`) and coordinated privacy-lock status (`mcw privacy-lock status`). Automatic session-lock actions are opt-in and platform-specific. Windows camera authorization must be handled before locking when required, Linux session-lock actions cover the microphone in supported graphical sessions, and macOS automatic session-lock actions are unavailable.
- Packages are published for Windows x64, Linux x64 and ARM64, and macOS Intel and Apple Silicon. The app and documentation center support English, French, German, Spanish, Japanese, Simplified Chinese and Russian. The English and French GitHub READMEs, official site and multilingual documentation center are complete.
- The WinGet v0.24.0 manifest has been merged and matches the GitHub MSI. The package index queried at the time of this update still listed v0.23.0 as its latest available version. [WinGet manifest PR](https://github.com/microsoft/winget-pkgs/pull/517433)

### v0.25.0

**Automation & Integrations**

- Add local hooks for microphone and camera activity transitions, with explicit opt-in to run user-selected scripts under the current user’s permissions. Bound execution and handle script failures without interrupting monitoring.
- Document and reuse the existing JSON event stream for Linux and macOS status bars and an optional local OBS Studio integration (**medium priority**). Use the resident engine as the single source of events.
- Add a manual action to coordinate supported protections, with explicit native authorization and visible partial outcomes.
- Add favorite apps and quick access to commonly used protections, plus per-app notification preferences that extend existing global controls (**high priority**).
- **Conditional** — Add native keyboard shortcuts where the platform supports them safely and reliably.

### v0.26.0

**Distribution & Accessibility**

- Prepare, validate and maintain Homebrew packaging for macOS and AUR packaging for Arch Linux in the repository. Public submission and ongoing publication depend on owner authorization, the required external accounts or maintainer access, and each channel’s acceptance.
- **Study** — Evaluate DEB and RPM packages and the maintenance cost of their distribution paths.
- Improve existing update mechanisms, simplify Linux installation and improve graphical and keyboard accessibility with the v0.24.0 design system.
- Add local backup, export and import of preferences (**medium priority**). Keep native protection ownership and device-restoration records outside portable preferences.

### v0.27.0

**Detection & Protection**

- Improve application attribution and deepen busy-device diagnostics. Improve Linux and macOS capabilities within their native APIs, actual permissions and qualified environments.
- **Study** — Assess additional individual protections for classic Win32 apps. Any supported action needs verifiable OS enforcement and a safe restoration path.
- **Conditional** — Consider push-to-talk only with a safe and reliable implementation that respects OS permissions.
- Extend existing history search and filters with richer criteria, and add explicit CSV/JSON export over retained local records (**high priority**).
- Extend existing profiles with user customization within supported protection settings and permission boundaries (**medium priority**).

### v0.28.0

**Performance & Consolidation**

- Optimize the resident Rust engine and Flutter startup and resource use. Track CPU and memory in reproducible idle, activity and UI scenarios. Run sustained-operation and leak checks, and compare results with a recorded baseline.
- Add optional local microphone and camera usage statistics and local daily and weekly reports from retained history (**medium priority**). Reflect gaps in observation and keep processing bounded.
- **Conditional** — Retire the legacy native window only once an adequate launch-failure fallback is available and qualified on the supported targets.

### v0.29.0

**Release Readiness**

- Run an in-depth security audit, qualify hardware where equipment is available, and address user-reported issues.
- Stabilize the CLI interfaces and JSON/IPC contracts. Verify installs, migrations, upgrades, restoration and uninstalls through the supported entry points.
- Consolidate documentation, review optional features against the same qualification criteria, and prepare the v1.0.0 release evidence.
- **Study** — Evaluate a local Stream Deck integration using the documented interfaces and available hardware. This study does not gate v1.0.0.

### v1.0.0

The first major stable release must be reliable, lightweight, secure, documented and maintainable across the five desktop targets. Publication depends on the following evidence for the actual release candidate.

| Area | Evidence required |
| --- | --- |
| Platform coverage | A qualification matrix for the five targets records OS and hardware, expected capabilities, observed results, and unsupported or untested cases. Published capability claims are limited to what the evidence supports. |
| Installation and recovery | Fresh install, supported migration and update paths, restoration and uninstall checks pass for the published package paths. Results record the exact candidate and verify preservation of preferences and owned protection state where applicable. |
| Security and privacy | The audit covers permissions, local IPC, integrations and protection ownership. Release-blocking findings are resolved and verified. Permission refusal, partial enforcement and restoration are exercised on supported platforms. |
| Performance and reliability | Repeatable measurements record the environment, workload and build. CPU, memory, Flutter startup and sustained operation are compared with a qualified baseline. Regressions that block release are resolved and verified. |
| Interfaces and usability | Published CLI, JSON and IPC contracts have compatibility checks. Core monitoring, protection and recovery flows are verified where supported, with keyboard accessibility and coverage of all seven languages documented. |
| Release documentation | Both READMEs, the site and documentation match the candidate’s features, download paths and platform limits. Each shipped package is traceable to the qualified candidate and its verification metadata. |

## Permanent commitments

- Keep the lightweight resident Rust engine, the on-demand Flutter interface and the native desktop entry points. Evolve the v0.24.0 design system consistently and maintain all five targets and seven languages.
- Keep MicCamWatch free and open source under the [MIT license](../LICENSE), with no telemetry, mandatory server or cloud account. Monitoring requires no audio or video recording.
- Require explicit authorization for privileged actions. Respect OS permissions and protections and document platform limitations and unknown states.
- Put security, reliability and privacy first. Keep extensions optional, local and resource-efficient. Continue optimizing resource use while preserving quality.
- Maintain the documentation, both READMEs and the official site with each release. Group compatible work to reduce separate missions, builds and AI quota consumption while retaining the necessary qualification.

[Repository documentation](README.md) · [Architecture](ARCHITECTURE.md) · [Qualification records](VALIDATION.md) · [Release history](RELEASE_HISTORY.md) · [Technical archive](ROADMAP-HISTORY.md)
