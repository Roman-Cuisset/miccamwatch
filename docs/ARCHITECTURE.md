# Architecture

MicCamWatch has a shared Rust library, CLI, TUI and desktop lifecycle. Windows uses native capture/privacy APIs; Linux uses PipeWire and read-only V4L2 evidence; macOS 15+ uses CoreAudio, AVFoundation discovery and CoreMediaIO running-state with narrower attribution. Native implementation does not imply equal device-control coverage.

Public [0.21.0](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.21.0), source `3d74686ace7b04728794765f9eb57c0c0a8bc84c`, adds native Win32/GTK3/AppKit consultation and Linux ARM64 distribution. See [current interfaces](USAGE.md#native-consultation-and-activation) and [public-package versus source-specific qualification](VALIDATION.md#public-release-0210). Historical contracts and qualification records below retain their original versions; hosted ARM coverage is not physical-board validation.

## Layers

- `model`: versioned observations, evidence, risk, enforcement decisions, and diagnostics.
- `collector`: platform-neutral `CaptureScope`, `CaptureCollector`, and capability contracts.
- `platform`: Windows uses WASAPI, Media Foundation, ConsentStore, process inspection and Authenticode. Linux uses `pw-dump` against the real PipeWire graph, `/proc` process identity and `/dev/video*` inventory/read-only FD probes. macOS uses CoreAudio `AudioHardwareSystem.processes`, AVFoundation device discovery and CoreMediaIO `kCMIODevicePropertyDeviceIsRunningSomewhere`.
- `config`, `settings`, `history`: policy, persistent preferences, rotating event storage (Windows application data; XDG paths on Unix).
- `watcher`, `notify`, `updater`: native event dispatch and effects; managed Unix updates require an owned public-installer receipt, macOS also supports verified standalone replacement outside `bin`, and both preserve explicit autostart intent.
- `frontends/cli`, `frontends/tui`: shared controls and collector contracts. `frontends/tray`: Win32 Notification Area, Linux StatusNotifierItem, or macOS AppKit status item. The separate Windows tray executable requires the `windows-tray` Cargo feature; Unix desktop mode is part of `mcw`.
- `privacy/linux`, `mcw-camera-helper`: optional explicit USB `uvcvideo` driver detach/reconnect through generation-bound USBFS ioctls, authenticated on-demand Polkit root actions, root-owned identity journal, and no-prompt status. The helper binary requires `linux-camera-helper`; it is not included in default Windows/macOS builds.

The observable activity state, heuristic risk, confidence, and enforcement decision remain independent. A collector must not convert incomplete evidence into an enforcement denial.

## Unix installer boundary

`installer/install.sh` selects the published OS/CPU archive, resolves `latest`
to a concrete release tag, and verifies its named SHA-256 manifest entry before
extracting the CLI and, from Linux `0.16.0`, its same-version optional camera
helper, reviewed administrator installer and policy payload. Installation is
per-user, without `sudo`; files are staged on the destination filesystem and
validated before transactional replacement. Normal prefix installation never
overwrites unmanaged, running, externally modified, symlinked or hardlinked artifacts.

From macOS `0.16.1`, an explicitly selected standalone `mcw` outside `bin` can
be updated in place without claiming installer ownership. Rust inspection pins
its safe owned parent/file identity and SHA-256 before positional-argument exec
handoff. The embedded installer rechecks the expected digest under its install
lock, validates the same-volume staged CLI/package and refuses another running
target. Original rwx permissions and quarantine are retained before staged
execution; no Gatekeeper or TCC bypass is performed. No receipt or PATH change
is made. A removed/disabled autostart registration stays absent/disabled.
The private recovery copy also preserves the original quarantine bytes exactly:
macOS `cp -p` rewrites this attribute, so the installer reinstates and checks
the original value on that copy and refuses a concurrent source-attribute change.
Failure rollback restores only an unchanged owned new target; a concurrent
change or quarantined/missing file is preserved with the old backup for manual
inspection. SIGKILL cannot run cleanup: a verified old/new executable and
possibly a stale lock/backup require inspection. `bin/mcw` never falls back to
this mode on receipt errors; Linux still requires the managed layout.

The install receipt and exact managed PATH blocks belong to the installer, not
to capture collection or application preferences. Explicit `--add-path` or
terminal consent updates the active bash, zsh, or fish configuration;
noninteractive installation does not change it by default. Uninstall removes
only owned, unchanged artifacts and preserves unrelated configuration and data.
Installer staging and locks live under the install prefix or configuration
directory; a live macOS watcher's extracted helper in `TMPDIR` is not an
installer download leak.

The public `v0.14.0` Unix archives contain the monitoring CLI. The `0.15.1`
source adds native desktop frontends and scoped controls; installing it never
implicitly enables autostart, changes devices, or approves a macOS profile.

Linux camera payloads belong under `PREFIX/share/miccamwatch/linux-camera`,
with checksums in the existing data-only receipt. Managed update validates all
required payloads and preserves a usable old installation on failure. It never
updates `/usr/local/libexec/miccamwatch/mcw-camera-helper` implicitly.
Administrator setup is a separate reviewed `install-camera-helper.sh` action:
an explicit trusted archive digest, private root-copy checksum verification,
exact CLI/helper protocol/version pairing, fixed root-owned helper/policy paths
and unchanged-file receipts. Setup performs no device action or autostart.
User update/reinstall/uninstall refuses any root helper installation presence,
including malformed/untrusted remnants; an `Allowed` driver state is not an
empty-journal lifecycle guarantee. The ordered procedure is old matching CLI
explicit allow, reviewed root-helper uninstall, ordinary user update/remove,
then explicit new same-version root setup if desired. Root removal refuses
nonempty/malformed evidence. Explicit root uninstall transactionally removes only
integrity-verified empty journal/cache files and preserves the permanent
operation-lock inode; stale version-specific empty status does not survive the
cutover. User uninstall never removes root files.
Concurrent administrator reinstallation during the user lifecycle is outside
this procedure. No implicit elevation or compatibility shim is used.

Root installation prepares all rollback backups and the complete manifest in a
private uniquely named root-owned directory, fsyncs them, then atomically
publishes the fixed transaction directory and fsyncs state before changing
installed files. An interrupted unpublished preparation cannot poison the fixed
recovery path; a published durable transaction supports rollback.

The Polkit action `com.roman-cuisset.miccamwatch.camera` authorizes only the fixed
root-owned helper; it never elevates `mcw`, a user-prefix helper or a shell.
Bounded protocol actions contain no device path, command or chosen UID; caller
identity comes from authenticated `PKEXEC_UID`. Root mutation serializes on the
operation lock under `/var/lib/miccamwatch`. Journal/lock are root-only0600.
The helper revalidates its fixed executable after acquiring this lock; an already
mapped process cannot mutate devices after administrator uninstall.
The readable root-owned status cache cannot authorize a privileged mutation.
All executable/state ancestors and files are checked against symlink, hardlink,
ownership and mode substitution. Version mismatch, cancellation, denial,
unsupported devices and partial kernel changes remain truthful failures.


The [public installer verification run 36827199694](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/36827199694)
passed on Ubuntu 22.04, macOS 15 arm64, and macOS 15 Intel, downloading the
commit-pinned public script and released `v0.14.0` archives. It exercised fresh
interactive/login shells, PATH consent and idempotence, native CLI/watch,
same-version atomic replacement, hostile downloads, and uninstall preservation.
This run does not establish physical capture coverage or cross-version upgrades.

## Collector contract

A platform backend implements `CaptureCollector`:

1. `snapshot(CaptureScope)` returns observations plus explicit collector health.
2. `devices()` enumerates physical capture devices when the platform exposes them.
3. `diagnostics()` explains backend availability and degraded behavior.

`CollectorContract` records the evidence classes required from platform backends. These constants are design requirements, not proof that hardware was exercised in CI.

## Platform boundaries

- **Windows**: implemented and release-gated. WASAPI provides microphone session attribution; Capability Access Manager and capture-module inspection provide camera evidence.
- **Linux**: audio `Active` requires PipeWire `Stream/Input/Audio` and `Audio/Source` nodes in `running` state plus an `active` source-to-stream link. Video requires analogous video nodes and links. An idle/unlinked stream is at most `Ready` with `--include-ready`; opening `/dev/video*` is only `Ready`/low confidence. PID attribution requires protocol-authenticated Client identity and stable `/proc` executable/start-time reads. PipeWire failure reports `Unavailable`; V4L2 bypass or incomplete identity remains `Degraded`. Scoped microphone control uses native PipeWire Props and owned restoration tied to the live server cookie/node serial, never numeric-node guesses or ALSA/V4L2 revocation. Process termination uses a revalidated `pidfd`; unavailable authority is an error, never a PID-only fallback.
- **macOS 15+**: Cargo compiles and embeds a private Swift helper application linked with CoreMediaIO. CoreAudio microphone `Active` requires `AudioHardwareProcess.isRunningInput`; PID requires stable `libproc` executable/birth-time validation. Device enumeration never implies `Ready`. AVFoundation camera UIDs are translated through `kCMIOHardwarePropertyDeviceForUID` using `AudioValueTranslation`; CoreMediaIO [`kCMIODevicePropertyDeviceIsRunningSomewhere`](https://developer.apple.com/documentation/coremediaio/kcmiodevicepropertydeviceisrunningsomewhere) supplies a `UInt32` device running-state (zero idle, nonzero active). Both native calls require successful status and exact output sizes; an unknown translated device is refused. Swift `runningSomewhere: Bool?` maps to Rust `Option<bool>`: null/missing/read failure means unknown, not false. Inventory mode skips running-state queries. Camera evidence/collector is `coremediaio_video`, medium confidence, PID null, application unknown, enforcement `Unknown`; no frames, client attribution or per-app enforcement follow from device activity. Camera health stays `Degraded` for attribution/frame-flow/coverage limits; helper failure is `Unavailable`, never an all-clear. Writable input-mute controls retain original values. The separate owned camera Restrictions profile requires explicit manual approval; profile metadata is not physical frame-flow proof. Termination retains native task/audit-token authority; protected processes and failed authority are refused. No capture session, permission request, TCC bypass, private lock API, or PID-only kill fallback.
- **Android**: requires a separate application and permission architecture. Android does not expose a general third-party per-process capture collector, so the desktop contract must not be simulated.

PipeWire application properties are client-supplied: `/proc` alone does not authenticate their PID. Attribution additionally requires matching the owning Client's protocol-authenticated `pipewire.sec.pid`; forwarded PulseAudio/portal identity remains unknown when this cannot be established. See [PipeWire client security properties](https://docs.pipewire.org/page_man_pipewire-props_7.html#client-prop__pipewire_sec_pid).

`Snapshot.observation_gaps` is internal and separate from health: permanently degraded CoreMediaIO coverage can still contain complete device running-state observations and normal START/STOP cycles. Empty camera discovery, null/missing camera state, failed CoreMediaIO translation/property reads or failed CoreAudio process properties create an observation gap; the Unix watcher suppresses STOP and rebaselines after recovery instead of treating missing data as inactivity. Known active cameras remain visible during partial errors, without authorizing unknown-owner enforcement.

Unsupported backends must report unavailable capabilities rather than emit synthetic activity or confidence.

## Resource matrix

| OS / environment | Microphone active / PID | Camera active / PID | Camera ready | Blocking / notifications / tray |
| --- | --- | --- | --- | --- |
| Windows 10/11 | WASAPI sessions / validated process | Media Foundation sensor streaming and capture evidence / validated process only where available | Unconfirmed pipeline evidence | Administrator-approved camera device control, owned endpoint mute, notifications and tray |
| Linux desktop | Running PipeWire capture link / authenticated Client PID validated with `/proc` | Running PipeWire video capture link / validated authenticated PID | Idle stream or V4L2 open FD, low confidence | Session-source mute; explicitly authorized USB `uvcvideo` controls with separate root setup; non-USB unsupported; native notifications and StatusNotifierItem host required |
| macOS 15+ | CoreAudio input activity / validated `libproc` PID if readable | CoreMediaIO device running-state / unknown PID | No camera ready inference | Writable input mute; manually approved owned camera profile; native notifications and AppKit menu bar |
| WSL / virtual or headless runners | Physical hardware and user session not guaranteed | Physical camera visibility not guaranteed | Inventory is not flow proof | No hardware assertion from CI |

Linux device inventory does not imply access permission. Direct V4L2 capture can bypass PipeWire and has no reliable frame-flow signal in this backend; `doctor` explains degraded coverage. On `serveur-asus` with PipeWire 1.0.5, a temporary virtual source and `pw-record` verified authenticated recorder PID plus idle/active/stop and watcher START/STOP; no physical microphone source was available and `/dev/video0` was denied to the SSH user. [Release dry run 36682926446](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/36682926446) passed native Windows, Ubuntu 22.04, macOS 15 arm64 and macOS 15 Intel builds and extracted-package smoke. The arm64 runner was macOS 15.7.9; the embedded helper targets macOS 15.0, with 23 macOS tests passing. Physical capture remains unverified; Linux/macOS packages in v0.14.0 are experimental.

## Frontend invariants

CLI, TUI, and tray may format, filter, and initiate explicit user controls. They do not collect evidence or reinterpret enforcement. New frontends consume the public library contract instead of importing Windows internals.

In 0.21.0, explicit `mcw tray open` and platform application launchers open/reopen the owned native consultation window. Repeated activation retains the existing owner/window; closing the consultation hides it without stopping monitoring or releasing protection. Windows plain `mcw-tray.exe` and session autostart remain background-only. Linux loads GTK3 for consultation, not headless CLI; a graphical session and GTK3 runtime are required for that window. These presentation/lifecycle changes do not widen collector, authorization or restoration contracts.

## Functional parity baseline and native targets

The public `v0.14.0` Unix packages are monitoring-only. This table describes
the current source implementation and its runtime prerequisites, not hardware proof.

| Family | Windows baseline | Linux target / prerequisite | macOS target / prerequisite |
| --- | --- | --- | --- |
| Observation and CLI | WASAPI and Media Foundation sensor streaming; streaming can be confirmed without an attributable PID | Authenticated PipeWire graph and read-only V4L2 evidence | CoreAudio input and unattributed CoreMediaIO camera running-state |
| Policy and trust | Executable, publisher and path rules; offline/explicit-online Authenticode | Full verified OpenPGP primary fingerprint pin; missing/unavailable trust stays unknown | Native configured code-signing validation against trusted certificate anchors; ad-hoc integrity is not publisher trust |
| Events and storage | START/UPDATE/STOP, schema 3, JSONL, rotating history | Preserve observation-gap reconciliation, history and persistent locks | Same portable contracts; STOP retains the last observed active evidence |
| System journals | Windows Application Event Log | Native journal/syslog delivery on explicit `--eventlog` | Native Unified Logging on explicit `--eventlog` |
| Microphone controls | WASAPI endpoint mute, not an access-denial guarantee | Approved scope: session PipeWire mute/restoration, not direct ALSA blocking | Approved scope: input mute properties that are actually writable |
| Camera controls | Approved PnP disable and owned-device restoration | Explicitly approved USB video-class `uvcvideo` detach and exact owned reconnect via pinned-generation USBFS; matching root helper/Polkit and kernel generation metadata required; non-USB unsupported | Approved scope: manually approved camera restriction profile; pending approval is not blocked |
| TUI | Dashboard, mic/camera actions, verified double-confirmed termination | Shared dashboard, explicit authorized USB actions; honest capability/state/setup diagnostics | Same dashboard, with explicit profile-approval and supported-input control scope |
| Tray / menu bar | Win32 icons, popup actions, singleton and stop/status IPC | Native StatusNotifierItem, supported desktop host and per-user IPC | Native AppKit status item and per-user IPC |
| Notifications and sound | WinRT, event cooldown, pause, optional chime | Native notification service and desktop sound availability | Native application identity, notification authorization and system sound |
| Autostart | Limited per-user Task Scheduler / Run registration | Opt-in native desktop-session registration | Opt-in per-user LaunchAgent in a graphical login session |
| Session lock and profiles | Native lock tri-state; opt-in tray actions and owned restoration | Native logind microphone actions; SSH without graphical session stays unknown; automatic camera-on-lock refused because authorization must be explicit before locking | Public lock state stays unknown; enabling lock policy is refused; camera approval remains manual |
| Enforcement | Active + explicit Deny, two observations, process-instance revalidation | Same safeguards and a stable pidfd before termination | Same safeguards; retained task/audit-token authority and protected-process refusals |
| Languages and help | Seven display languages, including command help | Seven-language locale detection and truthful command availability | Same; no Windows privacy/task/session descriptions |
| Distribution and update | ZIP/MSI, paired updater and autostart refresh | Public installer receipt, same-version CLI/helper/admin assets and preserved opt-in; root-helper refresh separate and explicit | Same-version embedded helpers/frontends, public archives and preserved opt-in |

Camera restrictions and microphone mute are different operations. Apple allows
manual installation of the [Restrictions payload](https://developer.apple.com/documentation/devicemanagement/restrictions);
[PPPC camera/microphone denials](https://support.apple.com/en-gb/guide/deployment/dep38df53c2a/web)
are per-application controls requiring device management. The user explicitly
approved limited native controls instead of a universal macOS microphone block.

The user approved limited Linux session PipeWire controls and separately
administrator-authorized USB camera controls. PipeWire
[access policy](https://docs.pipewire.org/page_module_access.html) and
[node mute](https://pipewire.pages.freedesktop.org/wireplumber/man/wpctl.html)
are not kernel device revocation and do not deny direct ALSA/V4L2 access.
The camera helper instead journals exact original identities before targeted
`USBDEVFS_IOCTL(DISCONNECT)` of `uvcvideo` interfaces, and restores through
`USBDEVFS_IOCTL(CONNECT)`. Mutation is bound to a pinned `/dev/bus/usb` device FD,
with zero claimed interfaces. `USBDEVFS_CONNINFO_EX` supplies generation-bound
metadata (kernel 5.9+; documented Linux 5.15+ baseline), followed by independent
driver/generation readback. Sysfs provides read-only inventory/status; mutation
never uses reusable sysfs interface names as write targets, and unsupported
generation metadata is refused rather than using an unsafe fallback.
Restoration reconnects only owned unchanged identities, including descriptor/serial,
topology, boot and device/interface generation checks; unplug/replug or replacement
cannot silently restore another camera. Explicit allow retires records only from
a prior boot or a proven vanished/replaced parent USB device generation, without
touching replacement devices; changed interface inodes alone do not justify
retirement. Partial or stale state is not a global block. USB audio/storage interfaces, device-node
permissions and global modules are untouched; no interface claims, URBs, reset
or automatic close-time reattach are used. Newly connected cameras are not
automatically blocked.
For a new camera, mixed `uvcvideo`-bound/unbound video-class siblings are treated
as externally managed and refused before intent recording or mutation. Fully
bound original UVC arrangements are supported; initially all-unbound cameras
are untouched. Restoration never claims a sibling interface to manufacture a
binding arrangement.
Immutable full descriptors admit exactly one USB configuration. Every alternate
of a selected interface number must remain video class `0x0e` with the same
expected control/streaming subclass. Damaged, duplicate or ambiguous descriptor
maps and current-configuration-number mismatches are rejected before intent or
mutation. Multi-configuration/role-changing cameras have no fallback. A
single-configuration composite with separate audio/storage interface numbers
remains supported, with those unrelated interfaces untouched.
The kernel documents that [V4L2 unregister](https://docs.kernel.org/driver-api/media/v4l2-dev.html)
rejects new opens and existing file operations; a pathname permission change or
suspended PipeWire node must not be advertised as that operation.
Native hosted CI builds/packages the paired helper without root installation or
device mutation. Physical USB capture-denial/restoration proof is still required.

CoreAudio [`AudioHardwareProcess.devices`](https://developer.apple.com/documentation/coreaudio/audiohardwareprocess)
describes output devices. It is not evidence identifying the microphone used by
Sound or Telegram; their input-device attribution remains unknown.

## Native 0.15.1 verification boundaries

[Release dry run 37299191864](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37299191864)
passed Ubuntu 22.04/PipeWire 0.3.48 (55 tests), macOS 15.7.9 arm64 and Intel
(45 tests each), native format/Clippy, debug/release builds, extracted packages,
the SPDX bundle and provenance attestation. Apple helpers used SDK 15.5 and
Swift 6.1.2 in Swift 5 mode with deployment target 15.0.

[Tag publication 37299861471](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37299861471)
passed all three Unix package smoke runs and published only the three archives,
SPDX SBOM and checksum manifest as prerelease `v0.15.1`. Stable/latest remains
`v0.14.0`; the immutable, unshipped `v0.15.0` tag has no release/assets.
[Public installer run 37301377449](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37301377449)
passed real HTTPS installation and `v0.14.0` → `v0.15.1` upgrade with bash/zsh/fish
on all three native hosts, preserving PATH, preferences/history and failed/running
installations. Public archive/SBOM digests and exact source/tag/workflow attestations
were independently verified; `SHA256SUMS` is not separately attested.
The real SSH host also passed bash interactive/login resolution, owned upgrade and
uninstall, and managed `mcw update` without downgrading to stable `v0.14.0`, using a
private temporary prefix. Its system shell startup banner was left untouched.

Linux proof includes an authenticated virtual capture PID, independent mute
readback and owned restoration, preservation of an already-muted source, actual
PTY cancellation, a visible XFCE StatusNotifierItem and notification, real
schema-3 START delivery to journald, and no fabricated START/STOP during a real
PipeWire outage. The owned desktop entry starts and stops the actual tray.
The native sound API accepted playback through a private PulseAudio null sink;
that is not physical audibility. Screenshots were visually reviewed.

Both macOS architectures registered visible AppKit status items in real Aqua
sessions, removed them on owned stop, accepted native NSSound playback and
bootstrapped/disabled the actual owned LaunchAgent in its login environment.
This does not establish notification permission or physical capture controls.
Windows [CI 37299189617](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37299189617)
passed 99 tests, dependency audit and the native per-user MSI install/uninstall
smoke. Source validation does not lift the Windows publication hold.

The real `serveur-asus` PipeWire 1.0.5 session also passed virtual capture,
False→True→False mute, preservation of a pre-muted source, selected-row K/Esc/Q
cancellation, and human STOPPED explicitly labeled retained last observation.
No physical source or camera permission was added to that host.

The AppKit protocol acknowledges readiness only after applying the first complete
menu state. Its stdin reader uses POSIX `read`, which accepts currently available
pipe bytes instead of waiting for a full 4096-byte Foundation read. Shutdown is
scheduled in common main-run-loop modes, wakes that loop and cancels menu tracking
before removing the status item. Native popup-open/owned-stop smoke exercises
this lifecycle, including the formerly blocked small bootstrap/stop frames.

Friend-reported evidence from **[@repentandliveholy](https://github.com/repentandliveholy)** on a
MacBook Pro with Apple Silicon/macOS 27: Telegram circle recording kept the old
AVFoundation activity property false; a passive CoreMediaIO probe transitioned
0 → 1 → 0, and their locally patched release reported FaceTime HD Camera
START/STOP. The production `0.16.0` source integrates this correction without
modifying published `v0.15.1` or publishing their raw logs.

Not exercised by maintainers or hosted CI: that macOS 27 hardware/session,
physical Linux input mute and macOS capture/mute transitions, approved camera-profile
effectiveness, real lock/unlock actions, macOS notification authorization or
physical speakers. There is no configured Mac SSH target or self-hosted runner
providing that hardware/session. The revised helper passed native macOS 15.7.9
arm64/Intel builds, regressions and real CLI/TUI/menu-bar smoke with SDK 15.5
in the [successful three-platform dry run 37425122074](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37425122074).
Separate system and MCW inventories both reported zero cameras; these runs do
not establish physical/macOS 27 parity.

## Native 0.16.0 software verification boundaries

The latest successful [dry run 37429480145](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37429480145) used source
`8be1f1b78a907fbeaa47c60e3995369974212588`; it generated and attested a
candidate Unix bundle, **not a public release**. Ubuntu 22.04 passed Clippy
with warnings denied, 74 library tests plus one CLI test, debug/release builds,
and real extracted CLI/PTY/desktop lifecycle. The Linux StatusNotifier menu
and capture notification were visually inspected. PipeWire capture/mute
evidence uses an isolated virtual source, not a physical microphone.

The genuine six-member archive also passed ordinary-user payload install,
update, rollback and removal checks, explicit administrator bootstrap,
same-version refresh and owned uninstall. Real strace SIGTERM/SIGKILL
interrupted archive copying, preparation, transaction publication and
completion; recovery/orphan removal retained the permanent lock inode.
Root-presence checks refused user install/update/uninstall before release
transport and preserved existing assets. Wrong archive digests were refused
before any archive executable ran. Invalid protocol/version/action/caller
requests preserved journal/cache/device state.

Administrator read-only status used explicit sudo and the real runner UID,
**not an interactive Polkit authentication dialogue**. No supported USB
camera was present: the helper returned a real unavailable error, never a
fake Allowed state. No block/allow/toggle or physical camera mutation ran
on hosted runners. The separate physical Linux checks below establish
detach/revocation, restoration/capture and cancelled Polkit approval on one
supported webcam. No non-USB control, hotplug reblock or camera-on-lock is claimed.

The [public installer run 37422717465](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37422717465)
passed real `v0.14.0` to `v0.15.1` upgrades on Linux x64 and macOS ARM/Intel
with bash/zsh/fish. Linux hosted system directories were observed as root-owned
but mode 0777; only disposable hosted VM prerequisites secure the fixed
ancestry. Production installer safety checks were not weakened.

### Authorized Linux physical verification

The same exact `e4886c3` Linux archive was SHA-256 checked locally and after
SSH transfer; GitHub provenance verified the release workflow, full source
digest, branch ref and hosted runner. Its archive digest was
`2fb1dbabeb5f297317c3fc99c32164b2cc3485646573a3f40b58d07541e4b86a`.
The host used kernel `7.0.0-28-generic`, PipeWire `1.0.5` and ordinary UID 1000.
USB `13d3:5a11` had one configuration and two UVC interfaces,
`1-6:1.0` (control) and `1-6:1.1` (streaming), both originally `uvcvideo`.

The reviewed root installer installed only its authenticated fixed payload.
Cancelling real Polkit approval left every USB binding and video node unchanged.
An ordinary-user `mcw camera block` with fresh Polkit administrator approval
then detached those two interfaces only. Ongoing FFmpeg V4L2 capture terminated
with `VIDIOC_DQBUF: No such device`, not a timeout. Both video nodes disappeared;
a new capture attempted as root failed with `No such file or directory`.
Unprivileged `mcw camera status` read back `blocked` without authorization.
USB hubs, Bluetooth and Ethernet bindings were unchanged.

Fresh Polkit approval for ordinary-user `mcw camera allow` restored the exact
original interface drivers and video nodes; FFmpeg captured five YUYV 640x480
frames to the null output again. No images were saved. A separate explicit-sudo
cycle also verified repeated block ownership. The original-state journal was
empty after allow. Reviewed root uninstall then removed only unchanged owned
helper/policy/receipt and validated empty journal/cache, preserving the permanent
operation-lock inode and all restored device bindings.

The host's internal `pkexec` text agent failed with `No session for cookie`,
including a native read-only invocation outside MCW. Restarting the daemon did
not fix it. Successful CLI actions used a standard unprivileged `pkttyagent`
registered for the CLI PID and the genuine policy/password challenge; no
authorization rule, PAM file, account or permission was changed. This is proof
with a functioning registered agent, not proof that this host's internal agent
or every graphical authentication dialogue works.

No physical microphone was exported in this host's MCW inventory. Real
lock/unlock and speaker audibility were not established from SSH; the active
seat was a display-manager greeter, not a logged-in graphical test user.

### Socket-activated PipeWire mute verification

The same hardware host exposed its connected socket's `SO_PEERCRED` PID as
the systemd user manager, not the PipeWire daemon. The previous
session-control probe failed resolving `/proc/1021/exe`, even though graph
access and the peer UID were valid. Source `8be1f1b` verifies this socket
creator's UID and PID/starttime twice without requiring an executable.
Boot identity, socket device/inode, native core cookie and node serial still
pin restoration ownership. Full executable/process verification for capture
attribution and enforcement remains unchanged; no `/proc` permissions or
systemd/PipeWire configuration was relaxed.

The corrected Linux archive digest was
`df7c4700ad34d1c141dbdf806c044f15972de511f80460d48b9b82a55383d966`;
all bundle digests matched, Linux provenance verified its full source/ref,
and the transferred archive matched again. Extracted CLI `doctor` changed
from an error to exit 0 with working source-mute controls. An owned silent
virtual source independently read back **false → true → false** through
`pw-dump`. Starting with that source already muted, `mcw mute`/`mcw unmute`
correctly left it muted. Final capabilities retained zero original states
and zero pending restorations. The virtual source and private candidates
were removed; existing user configuration and physical inputs were untouched.
This verifies PipeWire signal mute, not physical microphone denial/audibility.

A permanent regression uses a real non-dumpable child process and requires
peer-generation verification to succeed while rejecting the wrong UID.
Linux passed 75 total library/CLI tests and the real desktop/PTY smoke;
Apple Silicon and Intel also passed their native regression/build/smoke jobs.

## Stable v0.16.0 publication and public consumers

PR #2 was merged into `main` as `0e7cc9c97d6cb926ad61ab2b26a25ae85096638a`.
The owner subsequently authorized complete stable publication, including
Windows; `WINDOWS_RELEASE_APPROVED=true` is approval, not a signing certificate.
Tag `v0.16.0` fixes source `9515fb664ac0c75601ebf6b8321b6954666faec9`.
[Main CI 37435307905](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37435307905)
passed all four native jobs before tagging.
[Release 37437092551](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37437092551)
then built/exercised Windows ZIP/MSI and three Unix packages, generated SPDX,
checksums and attestations, and published stable latest on 2026-10-06.

Public `/releases/latest` returned `v0.16.0`, release ID `404493096`,
`draft=false`, `prerelease=false`, and all seven expected assets. Downloads
matched API digests; six payload/SBOM entries matched `SHA256SUMS` and
attestations constrained to the exact source, `refs/tags/v0.16.0`, release
workflow and hosted runner. The manifest itself is not separately attested.
Old assets/tags were not replaced.

Public current-installer migrations from
[v0.14.0](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37438076601)
and [v0.15.1](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/37438076504)
passed on Linux x64 and macOS ARM/Intel with bash/zsh/fish.
The real Linux SSH host also installed unpinned stable latest without root,
device mutation, PATH edits or changes to existing user configuration.

**Legacy Linux updater boundary:** v0.15.1 embeds its three-member installer
and rejects the new six-member Linux archive before replacing its installation;
the actual failed call retained CLI 0.15.1. Re-running the current public
installer at that same managed prefix migrated to 0.16.0 with matching user
camera payload. The new CLI's `mcw update` then reported up-to-date.
Immutable older clients cannot acquire the new embedded parser automatically.

A real Windows 0.15.1 pair in a private portable prefix updated from public
latest to the exact downloaded 0.16.0 CLI/tray bytes; the second call was
up-to-date and existing HKCU startup values were preserved. Native hosted
ZIP tray and MSI install/remove smoke passed. Both EXEs and MSI independently
reported `NotSigned`; local Defender completed its exact custom scan with
active protections and no detection/remediation events in the observed window.
See [signing evidence](SIGNING.md); this is not universal antivirus clearance.

## Candidate 0.17.0 Windows-first protection contract

This pre-publication source contract is now released as immutable stable/latest
`v0.17.0`, with software/native P1-RAM/P1-RESTORE qualification, not physical
certification or an achieved 15 MB target. Previous installation artifacts, hashes
and historical proofs remain unchanged. Windows-first persistent protection was
explicitly chosen; Linux/macOS remain scoped one-shot controls, not substitutes
for this owner. Post-publication evidence is recorded separately below.

### Intent, effect and observation

Requested protection is an owned intent, SDK mute/PnP state is an effective
control readback, and observed capture is collector evidence. They are distinct:
muted does not mean capture access is denied, and no capture observation is not
proof of enforced protection. Windows microphone control operates on capture
endpoint mute, not electrical isolation, exclusive/ASIO/direct-driver denial or
a universal hardware mute. Hardware mute capability is not proof of such denial.

Manual microphone protection is owned by MCW's native background broker until
explicit release, even after CLI, `top` or tray exit. It is launched on demand;
there is no implicitly installed login service, autostart or promise of reboot
persistence. Automatic owners record each stable endpoint's original mute,
generation, applied/readback state and intention token. Restoration uses this
record, never an aggregate `Mixed`/`Muted` boolean applied to all endpoints.
Generation changes, disconnects, hotplug and partial failures do not become
silent success. A newer manual intent takes precedence over an older automatic
restore. When release cannot safely finish, original/ownership evidence remains
release-pending; dropping a UI or request is not permission to erase it.

Automatic restoration relinquishes ownership after observable external changes.
Manual persistent protection deliberately reasserts mute until explicit MCW
release; an application's unmute does not deactivate the requested protection.
CoreAudio's event-context
GUID is advisory, not authenticated caller identity. `SetMute` of the same
value can return `S_FALSE` without emitting a callback. The SDK cannot identify
an exact Ktalk/Audition actor or detect every invisible same-valued external
intent. Generation/readback/manual precedence are safeguards, not an absolute
ownership or security boundary against other software or administrators.
Missing helper endpoint is normal only when no protection is requested, no
automatic token exists and no resource conflict is present; requested-owner
failures and other native transport errors stay explicit.

The [IAudioEndpointVolume SDK contract](https://learn.microsoft.com/en-us/windows/win32/api/endpointvolume/nn-endpointvolume-iaudioendpointvolume)
distinguishes hardware and software controls: advertised hardware mute affects
shared/exclusive endpoint streams, while software-only mute affects shared mode
and is bypassed in exclusive mode. `QueryHardwareSupport` reports capability,
not actual capture denial. Direct-driver/ASIO paths are not certified by that
readback. MCW's reassertion is reactive, not an atomic permission boundary or a
guarantee of zero intervening audio frames.


### Global Windows camera ownership

Global Block/Allow is an intention independent of discovered count, including
zero, one or 1,000 cameras. Explicit Block requests UAC for a temporary native
background helper, which maintains the requested block for supported present
devices and future arrivals. UI exit does not release this manual intent.
Allow clears the global intent and restores only the journaled protected owned
changes. It is not "enable all cameras": externally disabled or initially
disabled devices are not borrowed as MCW-owned changes.

Inventory is current observation, not a retained list of expected cameras:
an absent camera is neither an expected inventory entry nor an error by itself.
Owned restoration evidence is separate. Device arrival and subsequent SDK
enforcement have a brief window; restart-required changes, SDK vetoes, unknown
status and partial failure remain reported. Intent alone cannot promise instant
capture revocation, successful driver restart or verified denial.

Ownership evidence is in an administrator-protected journal. Unsigned legacy
user-writable ownership is not imported into elevated authority. Explicit
`mcw camera allow --restore-legacy INSTANCE_ID` instead requests fresh UAC for
that one target, validates its camera class and reports the actual result.
It is general recovery, not an automatic unsigned-journal migration, arbitrary
device-enable RPC or hardcoded Logitech privilege exception.

The temporary helper requests no new console through `SEE_MASK_NO_CONSOLE`,
then clears/closes unique inherited standard handles and calls `FreeConsole`
after validating its administrator token and invoker. `FreeConsole` alone does
not release redirected pipes inherited through the shell launch.
It uses IPC, not a hidden console host, and must not share the caller's
console-close lifetime. `SEE_MASK_NOASYNC` completes shell launch before the
short-lived caller exits. The invoker's console is not destroyed by detachment.


### Shared native control boundary

Microphone/camera owners use the shared fixed-capability native IPC transport.
Endpoints bind the exact user SID, session and hash of the operationally scoped
data directory; native peer tokens/processes are checked rather than trusting
caller-supplied PID/name fields. Retained process handles and creation times
authenticate process birth, preventing recycled numeric PIDs from authorizing
an invoker. Native resource ownership refuses conflicting SDK mutations across
owners/scopes.

Normal RPC has typed fixed actions, no arbitrary path, device, command or shell
payload. Frames are bounded (4,096 B request, 65,536 B response), with bounded
three-second transport phases and a bounded reply acknowledgement before
disconnect. Malformed/untrusted clients are disconnected without terminating
the owner. Alternate-administrator UAC delegation permits QUERY-only native
process/token inspection needed to validate the invoker; it grants neither
token use/adjustment, termination nor general privileged authority.

The microphone owner starts detached with native handle inheritance disabled.
Redirecting Rust `Command` standard streams to NUL is insufficient on Windows:
other inherited caller pipes can keep a completed CLI's output open. Operational
scope files and locks stay outside the directory uploaded as native CI evidence.

Updates must not implicitly release protection to replace a locked executable.
Explicitly release microphone and camera intent and complete pending restoration
before replacing binaries, including portable, MSI/package-manager or manual
replacement. Merely closing the tray/top is insufficient. A missing readiness
proof or a failed/pending release must not be described as safe ownership loss.

Candidate portable Windows `mcw update` obtains the camera and microphone
request locks and both validated global native `ResourceLease` reservations
before tray shutdown or installed-byte swaps. It refuses active/foreign owners,
requested manual intent, automatic microphone token/generation, pending
microphone release/restore, desired global camera Block, and protected camera
journal requested/owned/unfulfilled receipts or unreadable/corrupt/unsupported
records. Unsigned legacy `restore_on_arrival` owed-only history alone neither
authorizes elevated changes nor blocks an otherwise permitted update: it is
preserved unchanged for explicit legacy recovery. Readiness inspection is
read-only: it constructs no capture/trust collector, starts no helper, changes
no SDK state and never selects Allow/unmute or clears intent.

Reservations cover replacement and rollback, are released before restart and
reacquired before rollback following restart failure. If protection resumed,
rollback refuses and keeps backups rather than disturbing the new owner.
Same-version already-matching CLI/tray no-op skips replacement reservations;
explicit tray stop remains unchanged and is not release. A delayed unarmed
helper after startup timeout can temporarily make ownership busy; this is not
proof of successfully armed protection, and it cannot receive mismatched-version
intent or write a false default. External MSI upgrades and manual/package-manager
replacement bypass this portable-updater mechanism: no MSI enforcement or
permission action is claimed. Explicit prior release remains the procedure.


### Bounded collection and frontends

The candidate Linux `pw-dump` reader parses the graph as a bounded stream rather
than retaining a full raw document plus `Vec<Value>`. Child stdout/stderr,
retained graph data and deadlines are bounded; oversized, malformed, stalled
or failed child output becomes explicit unavailable/degraded health and an
observation gap. Never silently truncate captures or infer STOP from that gap;
recovery rebaselines. Identity evidence is not discarded to make RSS attractive.

UI delivery queues, notification work, cooldown and identity caches are bounded.
Refresh can coalesce where appropriate; control/failure state stays truthful.
Read-only camera refresh uses the coalesced observation worker, not the joined
action worker. The latter accepts only actual mutations; Quit never waits for
a read-only refresh to finish. Camera reads started before a completed mutation
cannot overwrite that newer state, including failed/partial completions.
The shared TUI has one horizontal row of six controls, with compact labels at
narrow widths rather than wrapping the controls into multiple rows. Narrow
representations retain shortcuts, capability state and mouse hitboxes. These
bounds do not prove every native OS memory/latency budget.

### Local candidate evidence and remaining qualification

Observed in the private Windows clone at source `fe86151`: strict feature Clippy,
both native unit suites and the optimized build passed, with 160 library + 1 main
feature tests and 1 ignored visual test. This includes normal missing-owner status,
native error preservation and portable-update reservations. Eight real native IPC
tests passed after queued-overlapped ownership and bounded response-ACK fixes.
An isolated native process fixture reproduced the completed parent's pipes
remaining open until its five-second child exited. The non-inheriting native
launch released both pipes in 0.282 seconds with the child still alive.

Actual native ConPTY `top` passed seven languages at 120/150/40/20 columns with
refresh, mouse and quit. The outside-Quit hitbox was tested at 150 columns;
the rendered French 150-column screenshot was visually inspected: six compact
bordered controls on one row, no overflow. The read-only host inventory has one
active microphone advertising hardware mute and one present camera. No
physical endpoint/capture/device setting was changed by this candidate proof.

The latest completed read-only local resource comparison used the `fe86151`
candidate binary (SHA-256 `059c06062f814ad12488f4a7d2d9efb84d86e51f11d98c94079a201e371e429e`)
and checksum-verified immutable `v0.16.1`. Functional/completed were true;
**15,000,000 B is unmet**. Values below are decimal MB; CPU is process-tree
CPU seconds over the approximately 20-second sustained interval after two
seconds of warm-up. No active protection guard or tray was included.

| Product / profile | Sustained RSS median MB | RSS p95 MB | Sampled concurrent peak MB | OS root peak MB | Sustained CPU seconds |
| --- | ---: | ---: | ---: | ---: | ---: |
| v0.16.1 watch idle | 17.805 | 17.965 | 23.769 | 23.880 | 2.078 |
| 0.17.0 watch idle | 20.079 | 20.713 | 25.653 | 26.206 | 2.141 |
| v0.16.1 top idle | 19.091 | 19.419 | 24.068 | 25.141 | 2.453 |
| 0.17.0 top idle | 21.123 | 21.512 | 26.350 | 27.111 | 2.484 |
| v0.16.1 top refresh burst / slow consumer | 19.227 | 19.800 | 23.306 | 25.330 | 3.000 |
| 0.17.0 top refresh burst / slow consumer | 21.152 | 21.742 | 25.027 | 27.193 | 3.109 |

Three status runs had OS root peaks of 21.373–21.385 MB for the baseline
and 21.672–21.742 MB for the candidate, with complete validated JSON observed
in 0.781–0.797 seconds for the candidate. Top's first native output arrived in
0.109–0.125 seconds; the rendered Quit control was validated after the harness's
three-second drain, not a measured first-frame/physical-event deadline.
Watch exposes no readiness protocol; survival is not proof of a first scan.
Maximum candidate sampling gaps were approximately 63 ms, not at most 50 ms.
Short-lived children and between-sample peaks may escape observation; OS peak,
sampled concurrent peak and sustained values are not interchangeable.

Qualification must account for the entire product process tree, including
native guard/tray/embedded helper and transient `pw-dump`/sound children, and
report shared resident pages without pretending summed RSS is unique physical
memory. A tree sum can count shared pages repeatedly; root-only RSS can omit
children. Report both the accounting method and known sampling gaps. The soft
target is 15,000,000 B; the approximately 30 MB reference is not a hard cutoff.
Neither bounded code nor these local numbers establish optimized sub-target RAM.

A private Linux PipeWire fixture actually proved external unmute remained
after five seconds; the fixture was cleaned, without physical audio access.
The macOS candidate has source-scoped limitation evidence only, not new physical
proof. Material multi-endpoint, hotplug, exclusive/ASIO capture and camera
denial/owned restoration remain unverified on physical devices. Historical
v0.16.1 publication and earlier hardware evidence do not certify this candidate.

### Historical native candidate qualification

[CI 38037123382](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38037123382)
passed at source `fe86151362bd4df71a9c6040dcbb99432aaf8bcd` on Windows,
Linux x86_64 and macOS ARM/Intel. Actual CLI, seven-language TUI, native
tray/menu/details, packaging and Windows MSI install/uninstall passed.
Resource comparisons against checksum-verified immutable `v0.16.1` completed
and passed their functional checks on all four runners. The following are
sampled whole-product-tree RSS, decimal MB; CPU is the observed whole-scenario
tree delta, including startup/shutdown; sustained windows last approximately 20 s.

| Runner / profile | v0.16.1 median MB | Candidate median MB | v0.16.1 concurrent peak MB | Candidate concurrent peak MB | Observed CPU seconds baseline / candidate |
| --- | ---: | ---: | ---: | ---: | ---: |
| Windows watch | 12.743 | 14.934 | 12.968 | 15.167 | 0.734 / 0.672 |
| Windows top idle | 13.779 | 15.909 | 14.021 | 16.175 | 0.672 / 0.891 |
| Windows top burst / slow consumer | 13.824 | 15.942 | 14.090 | 16.105 | 1.281 / 1.516 |
| Windows tray | 15.405 | 16.470 | 25.113 | 24.752 | 0.281 / 0.281 |
| Linux watch | 6.291 | 5.767 | 6.554 | 5.898 | 0.100 / 0.070 |
| Linux top idle | 10.269 | 10.039 | 10.473 | 10.826 | 0.390 / 0.320 |
| Linux top burst / slow consumer | 10.318 | 10.113 | 11.227 | 10.936 | 0.550 / 0.410 |
| Linux tray | 12.685 | 12.583 | 12.685 | 12.640 | 0.080 / 0.060 |
| macOS ARM watch | 5.407 | 5.374 | 18.760 | 17.416 | 0.025 / 0.009 |
| macOS ARM top idle | 6.537 | 6.521 | 25.117 | 20.152 | 0.018 / 0.014 |
| macOS ARM top burst / slow consumer | 12.304 | 6.521 | 25.805 | 18.596 | 0.046 / 0.017 |
| macOS ARM menu bar | 33.554 | 33.522 | 45.482 | 45.515 | 0.014 / 0.006 |
| macOS Intel watch | 3.670 | 3.690 | 12.247 | 12.337 | 1.867 / 2.574 |
| macOS Intel top idle | 4.772 | 4.719 | 15.819 | 13.341 | 3.108 / 2.833 |
| macOS Intel top burst / slow consumer | 8.987 | 8.708 | 16.749 | 13.263 | 4.026 / 4.167 |
| macOS Intel menu bar | 22.929 | 22.987 | 30.048 | 30.175 | 0.682 / 1.230 |

Guards were measured separately in a disposable administrator-owned Windows
profile with independently verified zero native inputs, zero present cameras
and no unknown inventory. Actual microphone and camera owners survived CLI/top
exit, foreign scope could not release the owner, explicit release retired the
helpers, and cleanup completed without error. Oversized/malformed peers and a
peer holding its pipe open recovered; the slow-peer case completed in 4.031 s.
No physical device mutation or audio capture occurred. At this pre-console-fix
source the two guards and their hidden `conhost.exe` used a sustained median/
p95 of 39.748 MB, with a sampled concurrent control/startup peak of 62.886 MB.
The console host alone had an observed peak of 11.796 MB and OS highwater of
12.202 MB. Those are measurements, not bytes subtracted from a newer result.

Source `2e6be9b` removed the camera console host, but
[qualification 38039480512](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38039480512)
found redirected CLI pipes retained by the background camera owner: the command
timed out after 25 s. Unix native jobs passed; Windows guard proof was incomplete,
with verified cleanup and no hardware changes. This failed run is not a RAM or
protection qualification. An isolated native ShellExecute fixture reproduced
pipe EOF only after the five-second child exited (5.235 s). Closing unique
inherited standard handles before detachment gave EOF in 0.250 s; the child's
image/birth-verified native process handle proved it was still alive afterward
and later exited 0. The corrected helper path needs actual hosted qualification;
do not project savings or replace the failed result with that fixture.

The [full native requalification `078cdc7`](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38047504453)
passed on all four targets, including actual detached Windows owners, captured
CLI pipes, explicit retirement and clean teardown. Foreign scope could not
release the owner; oversized/malformed peers recovered in 0.032/0.031 s and a
held-open peer in 4.047 s. No `conhost.exe` was observed in the guard product tree.
The measured guard-only sustained window still includes verification/control
commands; sampling gaps reached 62 ms, so no guaranteed 50 ms cadence is claimed.

| Windows hosted phase / source | Sustained median MB | Sustained p95 MB | Sampled concurrent peak MB | Observed whole-scenario CPU seconds |
| --- | --- | --- | --- | --- |
| Both guards + console host, `fe86151` | 39.748 | 39.748 | 62.886 | — |
| Both guards, no console host, `078cdc7` | 27.959 | 27.959 | 50.991 | 1.156 |
| Baseline v0.16.1 watch idle, same `078cdc7` runner | 12.726 | 12.743 | 12.923 | 0.844 |
| Candidate watch idle, `078cdc7` | 14.901 | 14.905 | 15.135 | 0.750 |
| Baseline v0.16.1 top idle, same runner | 13.730 | 13.730 | 13.926 | 0.938 |
| Candidate top idle, `078cdc7` | 15.892 | 15.901 | 16.089 | 1.031 |
| Baseline v0.16.1 top burst / slow consumer, same runner | 13.799 | 13.799 | 14.017 | 1.656 |
| Candidate top burst / slow consumer, `078cdc7` | 15.929 | 15.946 | 16.372 | 1.578 |
| Baseline v0.16.1 tray, same runner | 15.450 | 15.450 | 27.967 | 0.453 |
| Candidate tray, `078cdc7` | 16.519 | 16.519 | 24.183 | 0.453 |

Decimal MB and shared-page-counting caveats apply. Guard steady-window observed
CPU was 0.015625 s; the table's CPU includes control/startup/release instead.
Current Windows budget qualification remains **unmet**, not sub-15 MB. Status
completed in 0.031–0.047 s but had only one/two RSS samples; OS highwater and
unobserved transient costs still matter. This empty runner does not supersede
the local populated-machine measurements or certify hardware enforcement.

### Pre-publication qualification at 32f87cd

[CI 38051530685](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38051530685)
passed Windows, Linux x86_64 and macOS ARM/Intel at
`32f87cd941171c1d9174e1c5845694873802439f`. All four resource reports completed:
baseline and candidate functional checks passed, and `comparison_qualified=true`.
Earlier failed baseline runs remain failure evidence, not discarded measurements.
Actual native menus/details, seven-language TUI, finite IPC, Windows MSI and
Unix package/bootstrap smoke passed. No physical enforcement claim follows.

| Runner / profile | v0.16.1 median MB | Candidate median MB | v0.16.1 concurrent peak MB | Candidate concurrent peak MB | Observed whole-scenario CPU seconds baseline / candidate |
| --- | ---: | ---: | ---: | ---: | ---: |
| Windows watch | 12.726 | 14.914 | 13.017 | 15.139 | 0.641 / 0.719 |
| Windows top idle | 13.693 | 15.872 | 13.943 | 16.069 | 0.844 / 0.984 |
| Windows top burst / slow consumer | 13.840 | 15.933 | 14.127 | 16.200 | 1.562 / 1.500 |
| Windows tray | 15.385 | 16.531 | 25.170 | 28.664 | 0.344 / 0.391 |
| Linux watch | 6.423 | 5.898 | 6.423 | 5.898 | 0.200 / 0.100 |
| Linux top idle | 10.375 | 9.892 | 11.301 | 10.756 | 0.650 / 0.480 |
| Linux top burst / slow consumer | 10.437 | 10.281 | 11.166 | 11.293 | 0.870 / 0.600 |
| Linux tray | 12.734 | 12.599 | 12.915 | 12.730 | 0.120 / 0.080 |
| macOS ARM watch | 5.374 | 5.423 | 19.857 | 18.842 | 0.035 / 0.026 |
| macOS ARM top idle | 6.554 | 6.537 | 23.953 | 21.168 | 0.043 / 0.028 |
| macOS ARM top burst / slow consumer | 13.025 | 10.650 | 25.805 | 19.939 | 0.075 / 0.046 |
| macOS ARM menu bar | 33.522 | 33.391 | 45.449 | 45.384 | 0.013 / 0.016 |
| macOS Intel watch | 3.690 | 3.678 | 12.247 | 10.822 | 2.120 / 2.003 |
| macOS Intel top idle | 4.772 | 4.714 | 15.917 | 12.517 | 2.444 / 2.326 |
| macOS Intel top burst / slow consumer | 9.023 | 8.196 | 17.084 | 13.144 | 3.914 / 3.086 |
| macOS Intel menu bar | 22.909 | 22.934 | 30.077 | 30.142 | 0.801 / 0.983 |

The Windows composed proof retained both actual owners throughout each frontend
window and verified all three roles in every sample. Quit and owned WM_CLOSE
preserved both requested/active protections; explicit release retired them and
cleanup had no errors. These are measured totals, not sums of separate medians:

| Windows composed sustained phase | Duration s | Samples | Median MB | p95 MB | Concurrent sustained peak MB | Observed phase CPU seconds |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Both guards + top | 20.078 | 804 | 42.820 | 42.902 | 43.098 | 0.922 |
| Both guards + tray | 20.016 | 801 | 43.516 | 43.524 | 43.721 | 0.344 |

The guard-only median/p95 was 27.922 MB. Whole control/startup/release concurrent
sampled peak was 56.041 MB. Summed native RSS can count shared pages repeatedly;
it is not unique physical RAM or PSS. The complete composed scenario exceeds
both the 15 MB soft target and 30 MB reference; no optimized-budget success is
claimed. Windows guard sampling gaps reached 63 ms; macOS ARM/Intel had larger
gaps (up to 343/206 ms here), and transient-helper/final CPU remain lower bounds.
Native functional qualification does not remove those measurement limits.


The main runs [72a0bdd](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38049013635)
and [6847482](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38050188591)
retained a macOS ARM **immutable v0.16.1 baseline** failure: after the controlled
refresh burst, native top did not exit within its 20-second Quit deadline.
Those runs aborted resource comparison before measuring the candidate; they
are not passing candidate evidence. The second Windows run also stopped before
composed phases because its foreign-scope status probe incorrectly required
exit 0, unlike other probes allowing status 1/2 with validated native protection
fields. It now reuses that same strict zero-device/no-protection-error validator.

CI resource qualification explicitly uses `--gate-candidate`: all candidate
profiles must pass; immutable-reference functional failures are retained as
failed rows and emitted as CI warnings, without stopping the remaining profiles.
`functional_success` retains its all-products meaning. Separate
`baseline_functional_success`, `candidate_functional_success` and
`comparison_qualified` distinguish current-product qualification from a complete
passing comparison. Default CLI behavior remains strict for all measured products;
integrity, isolation, OS sampler and cleanup failures remain fatal in either mode.
No failed reference row is relabeled passed and no 15/30 MB result is inferred.


The [documentation-head CI at 016df87](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38053174757)
passed Windows/Linux/macOS Intel but failed the **candidate** macOS ARM native
tray stop. All baseline profiles and other candidate profiles passed; the report
kept candidate qualification false and publication remained blocked. Unlike the
earlier reference failures, this is a current-product shutdown failure.

The Unix control server and AppKit host share native readiness. The stop handler
used to clear it immediately after requesting stop, while the main loop could
have already checked the stop bit and be entering `host.check()`. That interleaving
can turn a legitimate stop into a false AppKit-disconnected error and failed
shutdown acknowledgment. The correction leaves readiness retirement to the main
loop after it accepts stop; genuine host disconnect/error checks stay intact.
This race is source evidence; the failed run did not retain its exact stop reply.
Native stop assertions remain strict, with bounded control-only diagnostics now
retained on failure. [Native requalification at 29db092](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38055262096)
passed all four targets. macOS ARM/Intel and Linux real tray stop controls and
process exits returned 0, with no descendant cleanup failures. All four baseline/
candidate resource comparisons completed and qualified. Windows composed proof
also passed again, preserving both owners through frontend exit. The prior
candidate failure remains recorded; no failed stop was accepted as success.

An approved one-target legacy recovery cleared the disconnected camera's native
disabled-configuration flag from 1 to 0. Its protected receipt is fulfilled,
generation 1, requested=false, with no owned entries. The medium client then
failed opening the two shared metadata-only parents, although named ACL queries
and handles to the scoped directory/journal succeeded. The correction uses named
security inspection plus a reparse-attribute check for those admin-owned shared
parents only; existing ancestor/scoped-directory/journal handle checks remain.
ACLs are unchanged. This is not protection against malicious administrators.
A native restricted-medium regression verifies metadata readability and denied
journal-data creation; its administrative fixture runs in hosted Windows CI.
The rebuilt normal medium client completed `mcw --lang fr camera status` in
1.000 s, exit 0: allowed, present=1, blocked/pending/absent/unknown=0, guard
inactive, no stderr or new UAC. Only the previously authorized disconnected
camera's historical flag was changed; no microphone mutation or capture.
Local fmt, both native unit suites (161 library +1 main, 1 visual ignored),
strict feature Clippy and release build passed. The new administrative
restricted-medium fixture returns without impersonation on this medium host.
It passed in both hosted native Windows unit suites, with the administrator
fixture enabled; the guard harness separately verified hosted administrator
authority and zero-device SDK inventories. Its skip checks now interrogate
TokenElevation explicitly and propagate unexpected native errors.

Linux's real owned virtual PipeWire capture remained identifiable after adding
16,384 irrelevant objects (3,080,587 output bytes). Malformed input, retained
object limit, stdout/stderr flood, blocked child and inherited-pipe orphan
reported unavailable health, explicit watch gaps and subsequent recovery,
never a false STOP for the continuously owned capture. The baseline orphan
timed out after 8.067 s; the candidate returned its timeout diagnosis in 3.038 s.
This is controlled virtual/native-subprocess evidence, not hardware recording.

The 15 MB target is unmet on Windows and macOS. Linux's full budget is
**not proven**, not "met": fast status and transient children escaped samples.
Maximum observed candidate gaps were about 63 ms on Windows, 31.4 ms in Linux
long-lived profiles, 191 ms on macOS ARM and 294 ms on macOS Intel; macOS does
not supply OS RSS highwater here. Shared pages remain counted in summed RSS.
Brief helpers and their final CPU can escape sampling, so observed CPU is a
lower-bound measurement, particularly on macOS, not a complete CPU total.
Top readiness follows the harness's three-second drain; watch has no first-scan
readiness protocol. No ≤50 ms sampling or physical-event latency is claimed.
The macOS ARM menu bar also exceeds the 30 MB reference; that reference is not
a hard cutoff. No working-set trimming, hidden helper cost or false sub-target
claim is used.

### Post-publication v0.17.0 evidence

The annotated immutable tag points to `d1b8557f827e102df20c33dbac4ec99badba7d1a`.
[Exact source CI](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38056837640)
and [release packaging/publication](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38058344725)
passed Windows, Linux and macOS ARM/Intel. Public tag/latest API responses agree:
stable, non-draft, exactly seven assets. All downloaded assets matched API
digests; all six payload/SBOM manifest entries and authenticated attestations
matched the exact release workflow, tag ref, source digest and hosted runners.
Older tags/assets were not modified.

A genuine private public Windows 0.16.1 CLI/tray pair ran its actual updater to
0.17.0; both EXEs matched the verified public ZIP. Preferences survived, a second
update preserved hashes/mtimes, and the unrelated user's existing tray stayed
alive through its retained exact process handle. Published native read-only
status returned schema 3/version 0.17.0; camera Allow reported present=1 with
blocked/pending/absent/unknown=0. The user installation was not replaced and no
microphone/camera/capture-permission mutation was made by these release smokes.
Actual public EXE/MSI Authenticode status is `NotSigned`, not AV clearance.

[Public Unix installation/migration](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38059262974)
passed Linux and both macOS architectures using genuine published packages.
Managed 0.16.1→0.17.0 upgrades exercised bash/zsh/fish PATH, settings/history
preservation, reinstall and owned removal. Linux's installer session had no
usable PipeWire session; unavailable devices remained explicit, not healthy
empty inventory. The release's separate native desktop/virtual-PipeWire proofs
do not turn this installation-only session into hardware evidence.

macOS standalone bootstrap began with the immutable public 0.16.0 executable
and the verified public 0.17.0 archive. Quarantine retention, interruption,
concurrent replacement preservation and actual current public no-op were
exercised. The separate cross-version corrected-updater fixture uses current
source with private 0.16.0 metadata and transport-only selection; it is not
proof that the historical 0.16.0 updater supports standalone replacement.
No enabled autostart registration, Gatekeeper approval or physical capture
transition was proven by this fixture.

The HTTPS `/mcw/` page now describes 0.17.0; only documentation was replaced,
with no Caddy configuration change/restart or binary mirror. The served 51,052 B
installer exactly matches immutable tag-source bytes, SHA-256
`0aae803ddbf483579dd4d6d191986a70ef76e505bffa4341414dd52252ee34a1`.
Strict TLS GET verified page/script 200, `/mcw` redirect 308, unknown file 404,
`nosniff` and the existing root route 200. Real Chromium desktop/mobile views
had no document-wide horizontal overflow, and the exact published PowerShell
curl example downloaded the ZIP with matching digest/manifest without executing
it. RAM/physical/exclusive/ASIO and signing limits above are unchanged.

## Corrective 0.17.1 candidate qualification

The public release remains 0.17.0 until a new immutable tag, native release
artifacts and provenance have been verified. Candidate source
`6ce11366b326e50144eb8d04256b36a9d92d24ec` has archive SHA-256
`78dd6cfa7cdb9e53d3bf37a9e609607f52a88a51a15c4852638a280d283f7c5c`.

Windows status rows now keep only a compact summary; complete native details
remain available. A requested camera Block with no active approved owner stays
a warning. Privacy-operation failures are scoped by resource and origin:
automatic success cannot acknowledge a failed manual request or another
resource's failure. Successful native notification API calls clear current
unavailability but retain failure history; this does not prove visible delivery.

Local Windows strict Clippy, 162 library tests, one CLI test and release build
passed. Real Win32 popup widths at 125% DPI were 327/350/359 pixels for idle,
long failure and Unicode/control cases; complete native edit text was preserved.
The local details screenshots were occluded and are not visual proof.
[Candidate CI](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38150000607)
passed Windows native guards, resource scenarios, tray/details and per-user MSI,
and both macOS native lifecycles. Its Linux job passed compile/tests and the C/Rust
SPA regression, then failed an obsolete installer-wording assertion. That
assertion is removed, not re-pinned to the new message; strict lifecycle refusal,
file/receipt preservation and no-network checks remain. The overall run is failed,
not a green release gate.

The actual HTTPS `curl | sh` path installed the independently checksum-verified
public 0.17.0 native executable on Linux and macOS ARM/Intel, preserved shell
configuration and did not register autostart. Progress includes platform,
destination, verification and an executable next command with quoted paths.
[Unix installation](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38150000375)
passed both complete macOS jobs; Linux's successful public smoke was followed by
the same obsolete wording assertion in controlled fixtures. No DNS script change
or new public binary is claimed by that source-only proof.

Clang 22+ returns forward declarations differently to libclang clients. Bindgen
0.69.5 consequently generated an opaque SPA pod builder; the native layout itself
did not change. The vendored published libspa-sys 0.8.0 build now selects the
upstream [bindgen complete-declaration fix](https://github.com/rust-lang/rust-bindgen/pull/3278)
in 0.72.1. Native size/alignment and a nested POD roundtrip with buffer growth are
checked independently by C and Rust, not by handwritten FFI offsets.
[Arch qualification](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38150267283)
built the real package and passed that regression (one test), then failed strict
pacman integrity before native CLI probes: the official slim image excludes
`usr/share/doc/*`. Its [exact rootfs source configuration](https://gitlab.archlinux.org/archlinux/archlinux-docker/-/raw/34b87485162b028c8d957bdcd2674359d883cd21/pacman-conf.d-noextract.conf)
explains the missing directory. Qualification now records the extraction policy
and restores documentation extraction only inside the disposable container;
integrity checks, signatures and sandbox rules are not relaxed.

Homebrew registration resolves and validates the physical executable on macOS.
An owned registration is refreshed to the new Cellar target before old-keg
cleanup; dormant/disabled intent is preserved and a current registration is a
no-op. Historical 0.16.1 is invoked through its authentic physical executable,
without patching it or changing filesystem permissions. Native Intel prerequisites
are genuine Homebrew source packages, not rustup pretending to own a keg.
Six ARM/Intel × loaded/dormant/disabled lifecycle jobs must pass before tap
publication. AUR SSH host identity was verified against its official published
Ed25519 fingerprint using isolated known_hosts; current authentication returns
`Permission denied (publickey)`. Maintainer-authorized SSH access is required
for actual AUR submission; no global SSH trust or package publication was changed.

The user's protected Windows installation remains untouched. Corrective
replacement must not stop its guards or release requested protection implicitly.
SITE-PAGES is recorded as an urgent complete static site deliverable for Cloudflare
Pages; this is not a deployed site. Deferred ASUS root/page redesign stays separate.

### Final source and delivered installer evidence

Source `dd35f7ddc1bb36c079017f235703175c52d77da5` passed
[complete native CI](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020817)
and [all three Unix installer jobs](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020898).
Its source archive SHA-256 is
`cb6da0697df60e4f5a5ff3286154b29b9eee6ab994c5710a04726fbbe64c2575`.
The tag is annotated and immutable; distributable publication is recorded
separately only after public verification.

Hosted Win32 idle status is compact and complete native details are visibly
separate; copied text exactly matches the diagnostics. Local screenshot occlusion
does not invalidate the separately observed hosted surface.
Arch's [complete native package run](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38152020811)
passed source build, C/Rust regression, pacman integrity, install/reinstall,
pkgrel upgrade/removal, private PipeWire, real PTY and user-state preservation.
This is not a physical capture test or AUR submission.

The DNS installer was replaced without modifying Caddy, `/`, `/mcw/` page content
or other routes. Strict TLS GET returns 200, text/plain and nosniff; all 51,249
bytes match tag-source SHA-256
`b7348c9a6f37a3d4f89faa2b767fd4880162d90c8f5d7c151185e0823384d1bb`.
A real remote terminal curl pipeline selected public stable 0.17.0, showed native
progress and colors, preserved shell files/autostart and uninstalled its owned
temporary prefix. Closing an SSH PTY needs explicit exit, not pipe EOF; the corrected
verification wrapper exited successfully and its exact temporary directory is absent.

Homebrew's [second qualification](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38150267717)
remains failed before candidate migration. Recorded ARM ancestry identifies
`/opt/homebrew/Cellar` UID 501/GID 80/mode 0775; direct physical invocation cannot
make that ancestry safe. Intel source provisioning fails in upstream z3
(`undefined local variable or method 'python3'`), then LLVM/Rust prerequisites.
No permission change, fabricated keg/receipt or patch to an unrelated formula is
used as a workaround. A safe native prefix and functioning upstream prerequisites
are still required before tap publication; AUR additionally needs authorized SSH.

### Post-publication v0.17.1

[Stable/latest v0.17.1](https://github.com/Roman-Cuisset/miccamwatch/releases/tag/v0.17.1)
was published by the [successful native release](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38210407613)
from source `dd35f7ddc1bb36c079017f235703175c52d77da5`.
Annotated tag object `32f8e1398238e8ec7b6fde4c072efaa3516b8dc1` is unsigned,
not moved after publication. All seven public assets were downloaded; API digests,
sizes and six exact SHA256SUMS entries matched. All six provenance statements
were verified against this repository, release workflow, tag ref and full source
digest with self-hosted runners denied.

The real public Windows CLI returned 0.17.1 from a private directory. The GUI
companion ignores command-line version flags, so its embedded version marker was
read without launching it. Both public executables and the MSI remain NotSigned.
Source-archive SHA-256 is
`cb6da0697df60e4f5a5ff3286154b29b9eee6ab994c5710a04726fbbe64c2575`;
recipes, current installer examples and workflow defaults now pin that release.
Frozen tagged README/proof snapshots remain historical; main documentation holds
post-publication results. Provenance is not signing identity or antivirus clearance.

[Actual public Unix migrations](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38212488807)
passed Linux/macOS ARM/Intel for 0.17.0→0.17.1, PATH/user-state preservation,
owned removal and separately bounded macOS standalone bootstrap/updater fixtures.
The [Arch source-release recipe](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38212488566)
passed the full native makepkg/pacman/PipeWire/PTY lifecycle with exact source
digest; AUR authentication and Homebrew prerequisites remain external blockers.
DNS curl latest independently selected and executed public 0.17.1 in an isolated
prefix and uninstalled it, without starting a tray, control or autostart.

A later read-only workstation snapshot still reports installed 0.17.0,
five healthy collectors and active microphone/camera accesses. Protection intent
is currently absent and camera Allow, unlike the earlier protected snapshot;
the change's origin is not attributed and we performed no SDK mutation.
The installed UI is not stopped/replaced during the active capture without
permission. A later update must revalidate native readiness at transaction time
and refuse any resumed/pending/unknown protection, never release it implicitly.
No physical media was read, saved or certified by any of these checks.

### Authorized workstation deployment

The user explicitly chose to update **now**, authorizing the brief MCW UI restart,
not a microphone/camera mutation. The installed 0.17.0 native updater verified
and replaced both files with exact public 0.17.1 ZIP bytes. A remaining tray
launched through the old main executable still displayed 0.17.0; CLI stop returned
not-running while its actual Win32 menu remained present. File replacement alone
was therefore not sufficient GUI-version evidence.

The identified old MCW tray accepted its native PID-bound cooperative stop message
and exited normally. No forced termination, Ktalk stop or privacy command was used.
The new companion started with caller handles closed and no console attachment.
Its real menu reports 0.17.1; the grey error cross is absent.

| Workstation surface | Observed value |
| --- | --- |
| Native menu dimensions | 356 × 262 px |
| Native DPI | 120 (125%) |
| Current icon | Orange readiness indicator, not grey error cross |
| Collector health | All five healthy |
| Microphone intent/state | Not requested, unmuted; unchanged |
| Camera intent | Allow; unchanged |
| Clipboard/privacy action | Neither invoked by visual proof |

The final snapshot reports no active access and the menu still shows a ready
camera pipeline. That change is not attributed to the update and is not evidence
of capture denial. The obsolete mapped-main backup could not be deleted before
that process exited; ordinary removal succeeded afterward, without ACL changes,
antivirus bypass or quarantine recovery. Proof helpers were removed.
P1-UPGRADE retains safe legacy-main-tray identity/handoff consolidation as open;
current delivery does not claim universal historical updater behavior.

### P0-CAM-TRAY source correction and native Zoom qualification (2026-10-13)

This correction is in source, not in the immutable public/installed 0.17.1
binaries. JSON schema remains 3. Sensor client PID and report-time query errors
are retained as HRESULT failure evidence; a successful zero FILETIME remains
unavailable for attribution, never a fabricated current report timestamp.
Creation identity and report-freshness checks remain enforced. Degraded sensor
health now includes the concrete attribution reason instead of generic coverage.

The tray separates Partial from Active/Ready/Error: amber exclamation for
incomplete coverage, amber pause for readiness, red for observed activity, grey
error for true unavailability/control failure. Known active/ready accesses and
unknown PID identities remain in diagnostics even with partial/unavailable
collectors; collector reasons, observation gaps, protection states and error/
notification histories are preserved. Normal refresh recovers coverage without
acknowledging unrelated manual errors.

Local strict Clippy, 167 tests, release build and metadata-only native CLI passed.
Win32 popup geometry, full EDIT wrapping and transition/error precedence passed.
Initial desktop crops of details/hidden icon were wallpaper/Explorer's chevron,
not valid visual proof. The corrected harness captures the real popup, asks
PrintWindow to render the owned diagnostic HWND, and rasterizes its genuine
HICON. These native component fixtures are not claimed as a live user-tray swap
or as physical capture enforcement; the user's clipboard is never replaced.

During the user's explicitly started Zoom microphone/camera session, the
candidate reports both accesses and the native C++ SDK probe independently
reports streaming=1, GetProcessId S_OK with Zoom's matching process creation, but
GetReportTime S_OK with FILETIME=0. This excludes a Rust binding conversion as
the cause of the zero; its provider/capture-path origin is not established.
Without guaranteed report freshness, no authoritative camera client/kill target
is inferred. Subsequent no-kill watch observed Ktalk microphone/camera STARTs
with a valid report timestamp and verified camera instance; no Zoom STOP was
observed by that later watcher. Intent remained microphone not requested and
camera Allow. No media, privacy mutation, application stop, implicit elevation
or installed UI replacement was performed.

The exact integrated source `233398024fa822b6ed99748971bd272d60e3d7d2` passed
[full native CI 38355075760](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38355075760):
Windows/Linux/macOS ARM/Intel, native desktop/package smokes, compact Windows
popup/details/Copy all on a disposable clipboard, zero-device owner/IPC checks,
and genuine MSI install/uninstall. No new tag/release or workstation swap was
performed; CI does not change attribution freshness or physical-enforcement limits.

## Coordinated public 0.17.2 and authorized workstation handoff (2026-10-13)

Stable/latest 0.17.2 uses immutable source
`a58c8b9f3a967589a576879d6d27bfdbc40f9dff` and annotated tag object
`02442ba59b0bc49e5c838e18266096c69b876cfa`.
[Exact pre-tag CI](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38361454701)
and [native publication](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38364052525)
passed four targets. Seven downloaded public assets match API digests; the six
payload/SBOM files also match exact named checksum entries and attestations
constrained to workflow/tag/source/signer digests. EXEs/MSI are NotSigned.

Genuine private Windows 0.17.1→0.17.2 updater and same-version no-op passed;
private native preferences/copied history and foreign user tray were preserved.
A mapped-old-CLI cleanup warning remains explicit.
[Unix native qualification](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38366922327)
passed nine managed installer upgrades across bash/zsh/fish and three targets,
plus public historical Mac bootstrap and production no-op; corrected-source
in-place fixtures are not historical-public-client self-update support.
[Arch qualification](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38362707189)
passed the reviewed immutable archive; AUR/Homebrew external publication remains
blocked without weakening ancestry, dependencies or maintainer authorization.

After explicit “Maintenant” consent, the workstation pair matches the public
0.17.2 ZIP. The new companion's real native menu is 319×262, with two Ktalk
captures and one distinct Edge Ready pipeline; full diagnostic text was read
without clipboard mutation. An owned popup PrintWindow render and a UIA-identified
real shell icon crop show version 0.17.2 and the red activity glyph. An initial
screen crop displayed foreground WPS, not the menu, and is excluded from proof.
Five collectors are healthy; the entire protection JSON is identical before/after.
No conference app was stopped and no SDK device/permission mutation was issued.

The updater's captured exit/stdout was unavailable after a tool timeout; the
update was not rerun. Source restart spawns the companion with inherited standard
streams; [INFERENCE] its live inherited pipe prevented captured EOF after updater
exit. This and the real shell tooltip's contradictory localized idle prefix
remain prioritized in ROADMAP, not declared fixed by the successful pair swap.
The current user capture is Ktalk with valid timestamps, not a newly reproduced
Zoom-zero or physical protection proof.

The static Pages export now describes published 0.17.2; genuine screenshots stay
historical 0.17.1 and labeled accordingly. Desktop/mobile/FAQ/HTTP/404 smokes and
real ASUS HTTPS latest172 install/native-version/owned-uninstall passed in a
private Linux HOME. ASUS HTML pins alone changed; root bytes/routing are unchanged.
The new Pages ZIP is ready for authorized upload, not deployed Cloudflare HTTPS.

## Static multilingual site and production repair (2026-10-14)

The Git-connected Pages project had root `site` with empty build/output fields,
publishing raw templates and omitting generated install.sh. After the user's
approved configuration correction, deployment f1344bf succeeded. Real HTTPS
has release values, and the exact reviewed script was used for native Linux
install/version172/owned-uninstall in a temporary HOME with no privileged actions.

The website now uses shared templates and seven complete 223-message catalogs.
Build rejects missing/extra/empty keys, changed technical HTML/code/tokens and
unbalanced markup; no runtime framework or translation service is introduced.
All seven locales passed actual desktop/mobile, keyboard, no-JS and localized
404 checks. Native denied Clipboard API feedback is localized; no system clipboard
write was performed. CJK/Russian typography and localized social artwork were
visually inspected, retaining unchanged historical Windows screenshot171.

Production origin is explicit in site/origin.json, overridable by MCW_SITE_URL.
CF_PAGES_URL was observed to be an ephemeral preview hostname and is no longer
used for canonical URLs. Fresh exports with that preview environment still
produce stable production canonical/hreflang/sitemap. Four Node regressions pass.

Replacing the existing primary Windows site-dist failed EPERM; it was preserved
without permission/AV bypass. Exact-source fresh exports passed and produced the
complete34-file490598-byte multilingual ZIP.
Public source `07eb1734dd177a5319969da5645983a6b94097d5` passed static-site
CI38530338888 and Cloudflare deployment4653ef80. Real HTTPS navigation verified
all seven locales, stable production canonical/hreflang, localized deep-path404,
loaded images, same-origin install command and exact51249-byte script/SHA.
Cloudflare's injected Web Analytics beacon was blocked by our CSP; no whitelist
or tracker was added. Removing the injection requires authorized project settings,
not a permissive CSP or a false claim of account access.

The newly reported grey MCW tray represented actual incomplete camera protection:
Block intent existed but elevated helper was inactive, while mic guard/mute were
active. After explicit user “Réactiver avec UAC” consent, camera block renewed its
owner; same native tray PID recovered without restart and mic remained protected.
No Allow/unmute was issued. Cause of the previous helper exit is not established.

## 0.18.0: scoped macOS inspection, menu and app

Desktop IPC moves to v2, with no compatibility shim: Rust and the embedded
AppKit helper are one versioned build. Frames remain bounded to 65,536 bytes,
text to 16,384 bytes, with at most 16 roots/20 total items and one profile
submenu containing the four known choices. Explicit policy paths override
saved profile preferences. Menu status uses the shared site mark as a template
image with separate state badges; Details precedes Exit.

`CameraInventoryIncomplete` distinguishes partial profile scope from a manual
control failure. `CameraInspection` records UTC observation time, state,
completeness, administrator requirement and explicit authorization outcome.
It is point-in-time evidence, not control intent, an ownership receipt or a
persistent permission. Cancelled/denied results cannot assert known/complete
inventory; granted results must establish complete inventory. Details are
bounded to 8,192 bytes. A single-flight worker keeps tray observation responsive
and never clears unrelated manual errors or applies diagnostic state to controls.

Passive inspection reads no receipt and writes no user state. Ordinary control
receipt reads require an owned regular file, no symlink and at most 16,384 bytes;
nonblocking open prevents FIFOs from stalling before validation. Each transient
native request has a private process group; timeout cleanup kills and reaps the
unreaped helper and terminates its nonprivileged utility descendants. Normal
profile queries use the system utility directly rather than spawning an
interpreter on every observation refresh.
A transient Swift helper watches its Rust parent's exit through a native process
dispatch source; an abandoned confirmation exits with its private request group
instead of surviving a closed frontend. The persistent desktop helper keeps its
existing authenticated lifecycle.

Only explicit inspection consent can reach macOS administrator authorization.
A branded confirmation describes the read-only operation. The authorization
command is immutable: clean environment, absolute system executables and a
fixed Perl supervisor invoking `/usr/bin/profiles show -type configuration
-output stdout-xml -all`. No caller command, path, identity or output destination
is accepted. The stock interpreter is checked, never installed automatically.
The supervisor limits capture before AppleScript materialization to 1 MiB and
15 seconds, kills/reaps its fixed utility on failure and emits only complete
successful output. AppleScript authorization allows 110 seconds; the native
request allows 120 seconds, plus the preceding passive query (up to 15 seconds).
These are per-operation limits, not a 120-second total inspection guarantee.
Global parsing receives no owner identity, so it cannot adopt another user's
profile or authorize removal. No TCC, device, profile or autostart mutation is
part of inspection. CoreMediaIO camera attribution/frame flow and public
screen-lock limitations remain unaffected by admin access.

The DMG contains an architecture-specific, LSUIElement app and Applications
link. A native C launcher execs bundled `mcw tray run`, preserving environment;
no shell, resident wrapper, Terminal or new runtime is installed. Build-only
AppKit artwork shares the authorized vector mark. Nested binary/app seals are
ad-hoc integrity, not Developer ID/notarization or Gatekeeper clearance.
The updater refuses any `.app` path before download/mutation, including a
symlink resolving into a bundle; whole-app replacement preserves bundle seals.
Existing CLI archives and public 0.17.2 recipes stay unchanged.

The prior [diagnostic CI 38613211447](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38613211447)
failed overall: an obsolete Linux wording/visual assertion, newly published
rustls advisories and an Intel candidate TUI failing to exit on a single Quit.
Apple Silicon native AppKit menu/details evidence passed and was visually read,
but does not make that CI green. The Linux incidental assertions were removed,
rustls updated to 0.23.46, and Unix crossterm selects its level-triggered tty
backend (`use-dev-tty`) with resize-then-Q regression. The observed Intel failure
is consistent with upstream Mio readiness loss [INFERENCE], not a traced event
diagnosis. Sampling missed its 50 ms interval (maximum gap 420.5 ms); its RSS
figures do not constitute a qualified resource comparison. No sampler or
candidate gate is relaxed.

New native proof separates parser boundaries, actual passive CLI, branded
preauthorization Cancel, and the fixed read-only root query using a disposable
runner's existing sudo authorization. This is not interactive OS administrator
approval/denial, TCC approval or hardware proof. DMG proof records actual
mount/copy/seal/icon/version/update refusal and Finder launch/readiness/duplicate
owner/quit. Native menu Exit clicking needs preexisting Accessibility; absent
that, authenticated IPC Quit is exercised and the native-click gap is recorded
as partial (exit 77), never full lifecycle PASS. No user authorization is granted
by the harness. Exact integrated CI results belong in ROADMAP after execution.

[Exact CI38716101572](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38716101572)
passed all four targets for source `40ed84d81f8cbcb978684b045385f68d7d8400da`.
Both Macs executed passive CLI (unknown/exit2, no state write), native consent
Cancel, owner-exit cleanup and the fixed preauthorized root query (complete
profile inventory, no adopted ownership). An inherited PATH remains tainted
under Perl `-T` even when supplied by `env -i`; assigning literal environment
values inside the program repaired actual root execution without weakening
taint mode. See [Perl's execution rule](https://perldoc.perl.org/perlsec#Cleaning-Up-Your-Path).
This root-query proof is not interactive OS credential approval/denial.

Real DMG mount/copy/seal/icon/version and Finder/native-menu Exit passed on both
architectures with preexisting runner Accessibility, not an exit77 substitute.
AppKit tracking, complete Details/Copy all, four direct profile choices,
explicit-policy precedence and partial recovery passed thirteen visual cases;
the seven language fixtures measured 399 pt with long diagnostics. Screen
captures and real alert contents were read; simulated capture data remains
labeled. Additional relocation/replacement/removal and keyboard qualification
are recorded separately rather than inferred from those successes.

Sampled candidate product-tree resources on that exact source are below.
MB are decimal; CPU is the harness's observed sustained delta over 20 seconds.
The sampler missed its <=50 ms requirement, so peaks are observed lower bounds,
not certified highwater measurements or a qualified sub-15 MB claim. Hosted
zero-device Aqua does not represent the user's hardware.

| macOS | Mode | Sustained RSS median MB | Observed concurrent peak MB | Observed CPU seconds / 20 s | Ready seconds |
| --- | --- | ---: | ---: | ---: | ---: |
| ARM | top idle | 6.52 | 18.56 | 0.015 | 0.093 |
| ARM | tray idle | 33.85 | 45.76 | 0.004 | 0.428 |
| Intel | top idle | 4.76 | 13.21 | 2.771 | 0.164 |
| Intel | tray idle | 23.08 | 30.24 | 0.884 | 1.263 |

Tray maximum sample gaps were 188.6 ms (ARM) and 345.0 ms (Intel). Functional
baseline/candidate comparisons completed, but the soft 15 MB target remains
unmet and timing/sample limitations are not waived. No sum of separate-process
peaks or separate profiles is presented as a concurrent total.

The complete app lifecycle additionally passed
[CI38859102456](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38859102456)
on source `b84976f739ad328f91cfa35a0e739668594b4735`: both native reports are
`passed`, not an exit77 authorization substitute. Real ordinary-user chmod
refusal/recovery, bundle relocation/reopen, whole-bundle replacements, exact
preferences/history bytes/mode/inode preservation, genuine enabled/dormant owned
LaunchAgent refresh/removal and exact fixture cleanup passed. Replacement uses
the same genuine build: this is the first public app, not evidence of an
invented older-app cross-version upgrade. App-local keyboard events selected
Meeting through real NSMenu tracking, with no global event permission grant.

Security follow-up found Foundation Process could put the ordinary profiles
utility outside its request group. It now uses literal-argument/environment
posix_spawn with inherited grouping and owned waitpid cleanup; the native fixture
checks the actual utility PGID. Rust observes helper exit with waitid WNOWAIT,
terminates residual group members while the helper identity is still reserved,
then reaps, including abnormal helper exits. ECHILD never permits a later signal
against a potentially reused identity. Static review found no further issue.
[CI38861126385](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38861126385)
passed all four platforms on source `85fc7c93f6ee1eb284b65190bbfed56c701adc2d`.
Both native Macs confirmed the actual ordinary utility inherits its request
PGID, the scope/ownership/refusal boundaries, passive unknown inspection,
native Cancel/owner-exit cleanup and the preauthorized read-only global query.
The harness-only SIGTERM-resistant cleanup fixture passed on Linux and both
Macs in CI38862636413: the owned fixture exited by SIGKILL (-9) and was reaped.
This is not a successful product Quit or a reclassification of a failed baseline.

### Public v0.18.0

The immutable annotated unsigned tag fixes
`a2b19b6226ded2f32debb3147d3a3e9ef99116a4`.
[Exact source CI38863239649](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38863239649)
and [release38865573731](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/38865573731)
passed Windows, Linux and native macOS ARM/Intel. Final native app reports are
`passed`, including enabled/dormant owned intent, exact state preservation and
cleanup; profile-group, cancellation, owner-exit and app-local keyboard proof
also passed. Read the real product menu separately from labeled long-text
fixtures; deliberately oversized fixture labels are not production translations.

Published 2026-10-16; public verification on 2026-10-17 confirmed stable/latest,
non-draft, exactly nine assets. All downloaded API SHA-256 digests and sizes,
all eight exact named manifest entries and all eight payload/SBOM attestations
matched this repository, release workflow, tag ref and full source digest, with
self-hosted runners denied. Both DMGs are covered. These checks do not establish
Developer ID, notarization, antivirus clearance or physical capture/enforcement.

Public installer/updater migrations are qualified separately. The first
disposable Windows run39024728463 stopped before replacement on an anonymous
GitHub API HTTP403 quota failure; its legacy updater does not consume GH_TOKEN.
The fixture now checks that network prerequisite before a single updater
attempt, with at most one bounded wait for the advertised reset. No API response
is mocked, no legacy binary is patched and no user-PC guard is stopped.

The genuine public cross-version qualification then passed:
[Unix39024728377](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39024728377)
on Linux and both native Macs, including the standalone macOS bootstrap/updater;
[Windows39025271101](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39025271101)
updated the verified public 0.17.2 pair to exact public 0.18.0 binary hashes and
then preserved both hashes on a no-op update. No tray was started or user PC
touched. The mapped old Windows CLI still retained a backup directory with
AccessDenied; this successful idle migration does not fix the separate active-tray
inherited-stdio handoff defect. The one-release manual proof workflow is removed
after this evidence, not retained as a misleading reusable migration service.

The seven production locale routes now serve the actual DMGs and 0.18.0 facts.
[Site CI39025249706](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39025249706)
passed for web source `f7dcdb13f95d2e84989d9875fe2ce58e612579da`.
Actual Chromium interaction selected the macOS tab in each locale at 1280 and
390 CSS pixels, confirmed both visible exact release links and canonical URLs,
and moved keyboard focus from Apple Silicon to Intel. French desktop/mobile
captures were reviewed. No global horizontal overflow or unresolved release
token was observed in these panels; this does not close the separately reported
Russian hero overlap/default-root-language work.

Arch39025249674 built and installed the pinned 0.18.0 package, then its smoke
rejected the installed version against an obsolete hardcoded 0.17.2 expectation.
The fixture now obtains its expected CLI/helper/pacman version from the readonly
recipe rather than maintaining a second release pin.
[Arch39025771494](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39025771494)
passed on `8782e5f4aedacfac919932629c069f0d2454faa4`: native locked source build
and .SRCINFO, C/Rust SPA roundtrip, private PipeWire/PTY, pacman install/reinstall,
real pkgrel upgrade and removal. The final report is `passed`, source_version
`0.18.0`; settings/history and external disabled autostart were preserved, with
no privileged bootstrap or hardware capture. The two package artifacts are CI
proof, not submitted AUR packages. Tap/AUR publication still requires its
separate external prerequisites.

Production `/install.sh` was also fetched over HTTPS as text/plain and matched
the unchanged installer SHA-256
`b7348c9a6f37a3d4f89faa2b767fd4880162d90c8f5d7c151185e0823384d1bb`.

## 0.18.1: ZIP dependency security maintenance

Post-publication CI39025249652 passed Linux and both macOS jobs, but Windows
stopped at dependency audit after its format/clippy/unit steps. RustSec issued
three ZIP advisories on 2026-10-17, after the 0.18.0 publication:
[0367](https://rustsec.org/advisories/RUSTSEC-2026-0367),
[0368](https://rustsec.org/advisories/RUSTSEC-2026-0368) and
[0369](https://rustsec.org/advisories/RUSTSEC-2026-0369). Its fresh database
reported ZIP8.6.0 affected, with ZIP>=9.0.0 patched. No audit ignore is added.

Source 0.18.1 upgrades self_update1.3.0→1.3.1, ZIP8.6.0→9.0.4 and the
associated zipsign-api0.2.1→0.2.2, including the Windows dev dependency.
The current client uses `Extract::extract_file` for two fixed Windows executable
names, not upstream full/stream Unix archive extraction. Its single-file path
rejects symlink entries and masks privileged Unix mode bits; no MCW exploit has
been demonstrated. This reachability boundary does not justify retaining an
affected dependency or pretending the audit succeeded.

Local audit scanned all 462 locked dependencies against 1,334 advisories and
reported no vulnerabilities. Format/clippy, 167 tests (two ignored), release
build and the actual `mcw 0.18.1` version command passed. A throwaway native
single-file extractor using self_update1.3.1/ZIP9.0.4 decoded the already verified
public 0.18.0 ZIP: both executable SHA-256 hashes matched the authentic members;
the extracted executables were not launched. Its source harness was removed.
[CI39027055886](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39027055886)
then passed all four platforms, including the Windows dependency audit.
The 0.18.0 tag and assets are not rewritten. No user-PC tray/guard or capture
application is stopped, and this maintenance does not add authentication,
automatic retries, privacy controls or broader administrative access.

### Public v0.18.1

The immutable annotated tag fixes
`034d2c1e5cd5a2f06bf40fc69d0b15bed83defcc`.
[Release39028452282](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39028452282)
passed Windows packaging and all three Unix/native app jobs; Windows remains
unsigned and macOS ad-hoc, without Developer ID/notarization. Stable/latest is
0.18.1, published 2026-10-17. All nine public assets were downloaded separately;
API sizes/digests, eight exact manifest entries and eight release attestations
matched this workflow/tag/full source with self-hosted runners denied.
The authenticated public SBOM declares self_update1.3.1, ZIP9.0.4 and
zipsign-api0.2.2. The immutable source archive is 1,191,879 bytes, SHA-256
`c2aa153f1424b96b04b662703a5d0c1141baea5e51dac1db3f5794d4747afb17`.
[Public Windows39029450035](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39029450035)
passed genuine 0.18.0→0.18.1 update, unchanged paired no-op and same-version
repair after deliberately removing the private runner companion. Every phase
matched both authenticated public executable hashes; the repair exercised the
published ZIP9 decoder. No tray or user-PC control was started. The old mapped
CLI still emitted the documented retained-backup warning; active-tray inherited
stdio is not fixed by this idle qualification.
[Public Unix39029450053](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39029450053)
passed all Linux/macOS ARM/Intel installer jobs with bash/zsh/fish and the genuine
0.18.0→0.18.1 managed upgrade. Both public native macOS standalone
bootstrap/updater jobs also passed. These are not whole-app cross-version
replacement or physical-capture proofs. Earlier release assets are not replaced.

[Site CI39029747260](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39029747260)
passed for metadata source `cc0d3bf60f69c15c6d62790d2bacb5abf5f09600`.
The live seven locale routes were exercised through their actual macOS tabs at
1280/390 CSS pixels: two visible 0.18.1 DMG links, the full 034d2c1 source,
canonical URLs, unresolved-token absence and keyboard ARM→Intel all passed.
French desktop/mobile screenshots were reviewed; the managed browser was closed.
Production installer bytes still match SHA-256 b7348c9a…3384d1bb. Prior screenshots,
Russian hero/root-language limitations and signing/notarization boundaries are
not relabeled or waived by this metadata update.

[Arch39029747230](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39029747230)
passed native source-package qualification for 0.18.1: .SRCINFO/locked build,
private PipeWire/PTY, genuine pacman install/reinstall/pkgrel upgrade/removal.
The report records source_version0.18.1 and statuspassed, preservation of user
fixtures/external disabled autostart, no hardware capture/privileged bootstrap
and publication=not_submitted. This is not an AUR submission or Homebrew tap
publication.

[Post-publication integration CI39029747275](https://github.com/Roman-Cuisset/miccamwatch/actions/runs/39029747275)
also passed Windows, Linux and macOS ARM/Intel on metadata source
`cc0d3bf60f69c15c6d62790d2bacb5abf5f09600`, including the unsuppressed
dependency audit, native UI/lifecycle, app and package checks. This closes the
coordinated corrective release qualification without moving either release tag.
The newly requested cross-platform direct profile menu is recorded separately
in ROADMAP P1-TRAY-PROFILES: macOS is delivered, Windows/Linux implementation
is not claimed by 0.18.1.

## 0.21 development: one desktop application, scoped native ownership

`mcw` remains the advanced CLI and Unix desktop host. Windows additionally ships
the console-free `mcw-tray.exe`; the MSI is their Windows Installer package, not
a third resident application. One MSI product owns one Start Menu shortcut,
official icons and the shared `MicCamWatch.MicCamWatch` application identity.

Explicit activation opens the retained native consultation; background startup
does not reveal it. Repeated launches authenticate the installed image and
operational namespace before reusing its owner. Closing the consultation hides
it rather than ending monitoring. Different installations or namespaces are not
silently adopted, merged or allowed to steal device-control ownership.

Linux's managed 0.21+ installer owns one application-menu entry and its icon,
separately from opt-in session startup. Both use Gio-compatible non-shell
activation and check the real executable. Receipts pin asset paths and digests;
refresh/removal refuse foreign or modified assets. The macOS Finder launcher is
ephemeral: one Rust frontend and its retained AppKit accessory helper own the
menu bar and consultation. Native-ready macOS opens use the serialized helper
input independently of observation polling; requests before readiness remain
queued and a closed transport cannot acknowledge a new open.

Update/removal follows the installation owner. Registered Windows installations
refuse portable binary self-update before network, staging or tray shutdown;
upgrade them with their owning MSI/package manager. Portable/Cargo Windows pairs
retain the verified transactional updater. Mac app bundles require whole-app
replacement; managed Unix layouts retain receipt-based updates. Restore owned
protections and quit normally before external package replacement: this is not
an enforcement hook in Windows Installer or permission to abandon restoration.

Current source commits, native integration receipts and outstanding physical,
session, accessibility and taskbar/Dock checks are recorded in the [technical roadmap archive](ROADMAP-HISTORY.md).

The Unix control endpoint remains `data_dir/tray-runtime/control.sock`, with a
native byte length below 104; overlong configured data locations are explicitly
refused, not silently redirected into another namespace. Publication prepares a
0600 nonblocking socket inside private 0700 staging, then exclusively renames it
to the discoverable endpoint. Consumers never accept bind's transient default
permissions. No process-global umask change or unsafe-socket retry is involved;
cleanup checks the owned inode instead of unlinking a replacement endpoint.

## Session d'observation avancée — décision de portée (2026-11-13)

O02/O05 ne sont pas implémentés. Le contrat retenu est borné pour éviter un
second collecteur et une autorité de fichier arbitraire :

- **Cadence** : seule la diffusion est réglable ; la collecte native du
  propriétaire reste inchangée (Unix 2 s, Windows 500 ms, caméra 5 s). Les
  valeurs native/demandée/effective doivent être exposées par Rust, jamais
  recopiées en dur dans Dart. Pas de parité `watch --interval`.
- **Journal** : un JSONL neuf par session, sous `settings::data_dir()/sessions`,
  créé exclusivement par Rust après consentement ; aucun chemin fourni par l'UI.
  Droits privés, refus des liens/reparse points, erreurs visibles, indépendance
  de `history_enabled`, survie à la fermeture de Flutter.
- **Transitions** : réutiliser les trackers natifs sur le snapshot complet, avant
  la projection bornée `DesktopSnapshot::from_snapshot` ; préserver les trous.

Détail et plan : [`HANDOFF_CODEX_2026-11-13.md`](HANDOFF_CODEX_2026-11-13.md).


### Cadence d’affichage et journal de session — protocole 10

Le moteur publie `cadence` avec `native_ms`, `camera_inventory_ms` (le cas
échéant), `requested_ms` et `presentation_ms`. Le dernier champ est le
maximum de l’intervalle demandé et de l’intervalle natif. Sans demande, les
deux intervalles coïncident. Au-delà du calendrier d’affichage périodique, une
ouverture ou une commande peut publier immédiatement l’état courant. Unix
collecte toutes les 2 s. Windows a un délai d’observation de 500 ms et un
intervalle d’inventaire caméra de 5 s. Ces durées sont les paramètres des boucles
natives. La CLI conserve son propre `watch --interval`.

Le propriétaire conserve l’état de la session et la dernière cadence demandée
jusqu’à sa sortie. `session_start` et `session_stop` préparent une action
valable 30 secondes. `session_confirm` consomme cette préparation, et
`session_status` relit le résultat natif. `session_cadence` modifie la
diffusion en mémoire. Les demandes d’enregistrement sont refusées en
développement. Le changement de cadence ne relance ni le collecteur ni le
journal.

Un enregistrement confirmé crée un fichier unique `session-<UTC>-<aléa>.jsonl`
dans `sessions` sous le répertoire de données de MicCamWatch. Le journal
contient un en-tête `session_start` (format 1, consentement, cadence initiale,
version du moteur, taille maximale), des `AccessEvent` schéma 3, puis un
`session_stop` (date, raison, compteur et position du pied). L’écriture
s’effectue sur un worker natif à file bornée. La limite de 32 Mio inclut le
pied. L’arrêt normal vide le fichier et vérifie son identité, sa taille et le
pied relu. Les erreurs d’écriture, de file d’attente et de taille sont exposées
dans l’état natif. L’historique et les notifications gardent leurs circuits
existants.

Le journal utilise les observations complètes. Lorsque la couverture d’une
ressource tombe, ses transitions sont suspendues. La première observation
complète au retour de la couverture sert de référence. Les autres ressources
continuent d’être suivies. Les deux côtés de l’IPC doivent parler le protocole
10.
