# Changelog

## v0.24.0 — 2026-12-25

- Redesigned the desktop UI with a centralized design system (`docs/DESIGN_SYSTEM.md`), integrated 40 px Windows title bar, Fluent 40×20 switches, improved History columns, and polished Overview/Controls/Settings/Diagnostics/About pages across all 7 languages.
- Overview hero cards now list all confirmed active apps simultaneously with friendly names, read-only local icons, observed durations, and explicit `Unidentified application` when attribution is unavailable.
- Expanded Windows per-app protection discovery to include installed MSIX/UWP packages declaring `microphone`/`webcam` in `AppxManifest.xml` (not only prior `ConsentStore` entries), plus informational read-only listing of observed classic Win32 (`NonPackaged`) apps with a `Compatible only` filter.
- Fixed Windows toast notifications to show the official MicCamWatch logo (`IconUri` + `ToastGeneric` `appLogoOverride`) and friendly localized messages by default (`detailed_notifications = false`).
- Fixed Windows autostart ownership matching for legacy verbatim `\\?\` paths in `src/autostart.rs` and `src/updater/msi_actions.rs`.
- Added opt-in metadata-only local network correlation (`mcw network`), original synthesized sound alerts with per-event toggles, `mcw busy`, `mcw privacy-lock status`, and `mcw notifications test`.

[Release notes and limits](docs/RELEASE_0.24.0_NOTES.md).

## v0.23.0 — 2026-12-23

- Added simple and advanced views, with the display mode in Settings. The simple overview brings available microphone and camera controls into their cards.
- Separated confirmed activity from device availability. History can be searched and shows local times, with process details available on demand.
- Added system theme support, explicit theme selection, a first-run guide, saved navigation and configurable update checks.
- Updated the Windows MSI upgrade flow to restart a previously running resident tray after a successful per-user upgrade.
- Updated `self_update` to `1.3.4` (`cargo audit`: zero known vulnerabilities) and localized Windows `sensor_activity` diagnostics across all seven languages.
- Improved the public site in seven languages and redirected older English URLs to their canonical pages.

[Release notes and limits](docs/RELEASE_0.23.0_NOTES.md).

## v0.22.2 — 2026-11-27

- Open the packaged Flutter window from Finder and the macOS menu on Intel and Apple Silicon.
- Reunite Windows, Linux and macOS releases under one stable version while preserving the Windows v0.22.1 fix.

[Release notes and limits](docs/RELEASE_0.22.2_NOTES.md).

## v0.22.1

- Fixed Windows Flutter startup when MicCamWatch runs from the tray or a
  shortcut without a console.
- Translated the Windows tray's notification, autostart and quit actions into
  all seven supported languages.

## v0.22.0 — 2026-11-26

- Added a Flutter consultation window in seven languages and two themes.
  Rust retains the monitor, CLI, tray, privacy controls and local data.
- Improved keyboard navigation, scaling and window placement. Windows and
  Linux restore the previous window geometry within the available desktop.
- Added normal app closure on macOS with confirmation and observed exit.
  Improved camera gap reporting and stabilized the installed notification
  helper's bundle path.
- Added complete hybrid packages for Windows x64, Linux x64 and ARM64, and
  macOS Intel and Apple Silicon. Windows MSI and portable maintenance verify
  the complete bundle. MSI checks Windows Installer registration separately
  from files on disk.
- Updated the Rust dependency lock and reduced redundant Flutter updates.

[Release notes and limits](docs/RELEASE_0.22.0_NOTES.md).

## v0.21.0 — 2026-10-26

Native consultation windows, unified desktop and tray activation, and native
GNU/Linux ARM64 packages. [Full release history](docs/RELEASE_HISTORY.md).
