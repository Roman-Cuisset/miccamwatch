#!/usr/bin/env python3
"""Exercise a normal signed hybrid app at its installed path in a hosted Mac."""
import argparse
from contextlib import contextmanager
import ctypes
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shutil
import subprocess
import tempfile
import time

STABLE_VERSION = "0.22.2"
STABLE = {
    "aarch64": "7d60717e10a8de35b4a917f6cb9fe51ccedf95b54f7986b09679bd52e09072da",
    "x86_64": "c43d7ccfa7b65d55ac537473806b67bddb34dddbaa9abec287010fd7f43fe272",
}
APP = "MicCamWatch.app"


def require(test, message):
    if not test:
        raise RuntimeError(message)


def command(*args, **options):
    return subprocess.run([str(value) for value in args], check=True, timeout=120, **options)


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


@contextmanager
def attached(dmg, mount):
    mount.mkdir()
    command("/usr/bin/hdiutil", "attach", dmg, "-readonly", "-nobrowse", "-mountpoint", mount)
    try:
        yield mount / APP
    finally:
        command("/usr/bin/hdiutil", "detach", mount)


def version(app):
    command("/usr/bin/codesign", "--verify", "--deep", "--strict", app)
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "com.roman-cuisset.miccamwatch", "app identity mismatch")
    executable = app / "Contents/MacOS/mcw"
    result = command(executable, "--version", capture_output=True, text=True)
    expected = info["CFBundleShortVersionString"]
    require(result.stdout.strip() == f"mcw {expected}", "app and engine version mismatch")
    return expected


def inspect_embedded_helper(app, direct):
    engine = app / "Contents/MacOS/mcw"
    parts = ("Info.plist", "MacOS/MicCamWatchHelper", "_CodeSignature/CodeResources")
    helper = app / "Contents/Helpers/MicCamWatchHelper.app"
    chunks = [(helper / "Contents" / part).read_bytes() for part in parts]
    for binary_image in (engine, direct):
        image = binary_image.read_bytes()
        require(all(chunk and chunk in image for chunk in chunks),
                f"installed notification helper differs from the signed helper in {binary_image}")
    binary = helper / "Contents/MacOS/MicCamWatchHelper"
    plist = plistlib.loads((helper / "Contents/Info.plist").read_bytes())
    identity = "com.roman-cuisset.miccamwatch.helper"
    require(plist["CFBundleIdentifier"] == identity and plist["CFBundlePackageType"] == "APPL"
            and plist["CFBundleExecutable"] == binary.name
            and all(plist.get(key) for key in ("NSCameraUsageDescription", "NSMicrophoneUsageDescription")),
            "Swift helper bundle identity or capture usage descriptions differ")
    command("/usr/bin/codesign", "--verify", "--deep", "--strict", helper)
    signature = command("/usr/bin/codesign", "-d", "--verbose=4", helper, capture_output=True, text=True)
    require(f"Identifier={identity}" in signature.stderr.splitlines(), "Swift helper signing identifier differs")
    entitlement = command("/usr/bin/codesign", "-d", "--entitlements", "-", helper, capture_output=True)
    require(not entitlement.stdout or not plistlib.loads(entitlement.stdout),
            "Unexpected entitlement in the native notification/capture helper")
    frameworks = ("CoreAudio", "CoreMediaIO", "AVFoundation", "UserNotifications")
    linkage = command("/usr/bin/otool", "-L", binary, capture_output=True, text=True)
    require(all(f"/{name}.framework/" in linkage.stdout for name in frameworks),
            "Missing native capture or user notification framework")
    return {"bundle_id": identity, "signature_verified": True, "entitlements": {},
            "frameworks": frameworks, "engine_sha256": digest(engine), "helper_sha256": digest(binary),
            "installed_bundle": str(helper), "matches_embedded_bytes": True}


def inspect_collectors(engine, env):
    probe = subprocess.run([engine, "status", "--json"], env=env, capture_output=True, timeout=60)
    require(probe.returncode in (0, 1, 2), "native status process failed")
    status = json.loads(probe.stdout)
    collectors = {item["collector"]: item for item in status["collectors"]}
    for name in ("coreaudio_input", "coremediaio_video"):
        item = collectors.get(name, {})
        require(item.get("state") in {"healthy", "degraded", "unavailable"}
                and not item.get("detail", "").startswith("macOS capture helper unavailable"),
                f"{name} did not produce a native response")
        require(item["state"] == "healthy" or item.get("detail"), f"{name} lacks a native diagnostic")
    for access in status["accesses"]:
        if access["resource"] == "camera":
            require(access["application"] == "Unknown application" and access.get("pid") is None,
                    "reported camera application without native attribution")
    return {name: item["state"] for name, item in collectors.items()}


def inspect_notification_settings(engine, env):
    output = subprocess.check_output(
        [engine, "notifications", "native-status"], env=env, text=True, timeout=45
    )
    rows = dict(line.split("=", 1) for line in output.splitlines())
    require(rows.get("macos_authorization") in {
        "not_determined", "denied", "authorized", "authorized_without_alerts", "provisional", "unknown"
    }, "Missing native notification authorization state")
    require(rows.get("banner_delivery") == "unverified", "Banner delivery was not observed")
    return rows


def exchange(left, right):
    # macOS renamex_np(RENAME_SWAP); refuse rather than copying part of an app.
    api = ctypes.CDLL(None, use_errno=True).renamex_np
    api.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    api.restype = ctypes.c_int
    if api(os.fsencode(left), os.fsencode(right), 2):
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error))


def processes():
    libproc = ctypes.CDLL("/usr/lib/libproc.dylib")
    libproc.proc_pidpath.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32]
    libproc.proc_pidpath.restype = ctypes.c_int
    listing = command("/bin/ps", "-axo", "pid=,ppid=", capture_output=True, text=True)
    for line in listing.stdout.splitlines():
        pid, parent = map(int, line.split())
        path = ctypes.create_string_buffer(4096)
        if libproc.proc_pidpath(pid, path, len(path)) > 0:
            yield pid, parent, Path(os.fsdecode(path.value))


def until(probe, explanation):
    end = time.monotonic() + 35
    while time.monotonic() < end:
        result = probe()
        if result:
            return result
        time.sleep(.2)
    raise RuntimeError(explanation)


def run_app(app, env, proof, route="direct", probe=None):
    engine = app / "Contents/MacOS/mcw"
    launcher = app / "Contents/MacOS/MicCamWatch"
    flutter = app / "Contents/Helpers/MicCamWatch.app/Contents/MacOS/MicCamWatch"
    with proof.open("xb") as log:
        def ready():
            current = list(processes())
            owners = [pid for pid, _, path in current if path == engine]
            if len(owners) != 1:
                return False
            children = [pid for pid, parent, path in current if parent == owners[0] and path == flutter]
            if len(children) != 1:
                return False
            if route != "finder" and not re.search(
                rf"desktop event=ready endpoint=parent_received pid={children[0]} ",
                proof.read_text(errors="replace"),
            ):
                return False
            if probe is not None:
                window = subprocess.run([probe, "window", str(children[0]), flutter],
                                        capture_output=True, text=True, timeout=5)
                if window.returncode != 0:
                    return False
                evidence = json.loads(window.stdout)
                require(evidence["pid"] == children[0] and evidence["on_screen"], "Wrong visible owner")
            return owners[0], children[0]

        menu_owner = None
        try:
            if route == "finder":
                variables = ["HOME", "LANG", "LC_ALL", "XDG_RUNTIME_DIR",
                             "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME"]
                options = [part for key in variables for part in ("--env", f"{key}={env[key]}")]
                command("/usr/bin/open", "-n", *options, app, env=env)
            elif route == "menu":
                menu_owner = subprocess.Popen([engine, "tray", "run"], env=env,
                                              stdout=log, stderr=subprocess.STDOUT)
                until(lambda: "statusItem registered visible=true" in proof.read_text(errors="replace"),
                      "AppKit menu did not register")
                embedded = app / "Contents/Helpers/MicCamWatchHelper.app/Contents/MacOS/MicCamWatchHelper"
                def menu_helper():
                    children = [(pid, path) for pid, parent, path in processes() if parent == menu_owner.pid]
                    require(not any(path == flutter for _, path in children), "Background tray already opened Flutter")
                    helpers = []
                    for pid, path in children:
                        if path.name != "MicCamWatchHelper":
                            continue
                        args = subprocess.run(
                            ["/bin/ps", "-ww", "-p", str(pid), "-o", "command="],
                            capture_output=True, text=True, timeout=5,
                        )
                        line = args.stdout.strip()
                        if (args.returncode == 0 and line.endswith(" desktop")
                                and Path(line[:-len(" desktop")]).resolve() == path.resolve()):
                            helpers.append((pid, path))
                    return helpers[0] if len(helpers) == 1 else None
                helper_pid, helper_path = until(menu_helper, "No unique owned AppKit menu host")
                require(digest(helper_path) == digest(embedded), "Owned AppKit host bytes differ")
                command(probe, "menu", helper_pid, helper_path)
            else:
                command(launcher, env=env, stdout=log, stderr=subprocess.STDOUT)
            owner, child = until(ready, "installed app did not establish authenticated Flutter readiness")
            if route == "finder":
                # LaunchServices gets no redirected stderr. The same visible
                # child must survive the Rust supervisor's 15-second ready gate.
                time.sleep(16)
                require(ready() == (owner, child), "Finder child did not survive the readiness deadline")
            if menu_owner is not None:
                require(owner == menu_owner.pid, "menu changed the native owner")
            command(engine, "tray", "status", env=env)
        finally:
            if any(path == engine for _, _, path in processes()):
                command(engine, "tray", "stop", env=env)
                until(lambda: not any(path.is_relative_to(app) for _, _, path in processes()),
                      "installed app left owned bundle processes")
            if menu_owner is not None:
                menu_owner.wait(timeout=5)
        return {"route": route, "owner": owner, "flutter": child,
                "rust_acknowledged_ready": None if route == "finder" else True,
                "on_screen": True if probe is not None else None,
                "survived_readiness_gate": True if route == "finder" else None,
                "owner_quit": "cooperative CLI", "processes_released": True}

def isolated_profile(work):
    profile = work / "home"
    profile.mkdir(mode=0o700)
    env = dict(os.environ, HOME=str(profile), LANG="en_US.UTF-8", LC_ALL="en_US.UTF-8")
    for kind in ("CONFIG", "DATA", "STATE", "CACHE"):
        env[f"XDG_{kind}_HOME"] = str(profile / kind.lower())
    env["XDG_RUNTIME_DIR"] = str(profile / "run")
    Path(env["XDG_RUNTIME_DIR"]).mkdir(mode=0o700)
    return env


def system_open_smoke(candidate, applications, work, proof, source, probe):
    metadata = applications.lstat()
    require(not applications.is_symlink() and metadata.st_uid == 0 and metadata.st_gid == 80
            and metadata.st_mode & 0o022 == 0o020, "system Applications fixture lacks root:admin group write")
    # A unique sibling puts the app below the real system directory without
    # replacing any installed copy or changing system modes and ACLs.
    with tempfile.TemporaryDirectory(prefix="MCW-Flutter-Smoke-", suffix=".app", dir=applications) as path:
        installed = Path(path)
        with attached(candidate, work / "candidate-mount") as app:
            command("/usr/bin/ditto", app, installed)
        installed_version = version(installed)
        manifest = json.loads((installed / "Contents/Resources/miccamwatch-bundle.json").read_bytes())
        require((manifest["revision"], manifest["version"], manifest["ipc"]) == (source, installed_version, 10),
                "unexpected package revision, version or IPC")
        env = isolated_profile(work)
        config = Path(env["XDG_CONFIG_HOME"]) / "MicCamWatch"
        config.mkdir(parents=True, mode=0o700)
        (config / "settings.toml").write_text(
            "notifications_enabled = false\nsound_enabled = false\nhistory_enabled = false\nmute_on_lock = false\n")
        Path(env["XDG_DATA_HOME"]).mkdir(mode=0o700)
        finder = run_app(installed, env, proof / "installed-finder.log", route="finder", probe=probe)
        (proof / "finder-result.json").write_text(json.dumps(finder, indent=2) + "\n")
        menu = run_app(installed, env, proof / "installed-menu.log", route="menu", probe=probe)
        return [finder, menu]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dmg", type=Path)
    parser.add_argument("--direct-engine", type=Path)
    parser.add_argument("--proof", type=Path, required=True)
    parser.add_argument("--source")
    parser.add_argument("--system-open-only", action="store_true")
    parser.add_argument("--window-probe", type=Path)
    args = parser.parse_args()
    if not args.system_open_only and not args.direct_engine:
        parser.error("--direct-engine is required for the full installed lifecycle")
    if args.system_open_only and not args.window_probe:
        parser.error("--window-probe is required for the system Applications smoke")
    require(os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted"
            and platform.system() == "Darwin" and os.getuid() != 0, "disposable Mac required")
    arch = "aarch64" if platform.machine() == "arm64" else platform.machine()
    proof = args.proof.resolve()
    proof.mkdir()
    work = Path(tempfile.mkdtemp(prefix="mcw-hybrid-", dir=Path.home())).resolve()
    stable = work / "stable.dmg"
    candidate = args.dmg.resolve(strict=True)
    source = args.source or os.environ["GITHUB_SHA"]
    require(re.fullmatch(r"[a-f0-9]{40}", source), "expected complete package source revision")
    cargo = Path(__file__).resolve().parents[2] / "Cargo.toml"
    candidate_version = re.search(r'^version = "([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)"$', cargo.read_text(), re.M)[1]
    report = {"status": "failed", "source": source, "target": arch}
    try:
        applications = Path("/Applications")
        metadata = applications.lstat()
        report["system_applications"] = {"uid": metadata.st_uid, "gid": metadata.st_gid,
                                         "mode": f"{metadata.st_mode & 0o7777:04o}",
                                         "symlink": applications.is_symlink()}
        with (proof / "system-applications-acl.log").open("xb") as log:
            command("/bin/ls", "-ldeO", applications, stdout=log)
        if args.system_open_only:
            report.update(candidate_sha256=digest(candidate),
                          opened=system_open_smoke(candidate, applications, work, proof, source,
                                                   args.window_probe.resolve(strict=True)))
            report.update(status="passed", scenario="system-applications-finder-and-menu")
            return
        command("/usr/bin/curl", "--fail", "--location", "--silent", "--show-error", "--output", stable,
                f"https://github.com/Roman-Cuisset/miccamwatch/releases/download/v{STABLE_VERSION}/miccamwatch-hybrid-macos-{arch}.dmg")
        require(digest(stable) == STABLE[arch], "public stable disk image checksum mismatch")
        report.update(baseline_sha256=STABLE[arch], candidate_sha256=digest(candidate))
        installed = work / "Applications" / APP
        staged = work / "staged" / APP
        for path in (installed, staged):
            path.parent.mkdir()
        with attached(stable, work / "stable-mount") as app:
            command("/usr/bin/ditto", app, installed)
        with attached(candidate, work / "candidate-mount") as app:
            command("/usr/bin/ditto", app, staged)
        require(version(installed) == STABLE_VERSION and version(staged) == candidate_version, "wrong upgrade fixtures")
        altered = work / "altered" / APP
        altered.parent.mkdir()
        command("/usr/bin/ditto", staged, altered)
        (altered / "Contents/Resources/LICENSE").write_text("deliberately altered in fixture")
        bad_seal = subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(altered)],
                                  capture_output=True, timeout=30)
        require(bad_seal.returncode != 0 and version(installed) == STABLE_VERSION,
                "altered app was admitted before the update")
        report["altered_seal_refused"] = True
        metadata = json.loads((staged / "Contents/Resources/miccamwatch-bundle.json").read_bytes())
        require((metadata["revision"], metadata["version"], metadata["ipc"]) == (source, candidate_version, 10),
                "unexpected package revision, version or IPC")
        env = isolated_profile(work)
        profile = work / "home"
        config = profile / "config/MicCamWatch/settings.toml"
        history = profile / "data/MicCamWatch/history.jsonl"
        for file in (config, history):
            file.parent.mkdir(parents=True, mode=0o700)
        config.write_text("notifications_enabled = false\nhistory_enabled = false\nmute_on_lock = false\n")
        history.write_text('{"fixture":"persistent history"}\n')
        data = {file: digest(file) for file in (config, history)}
        # Exercise live replacement while an older resident engine is still running.
        old_engine = installed / "Contents/MacOS/mcw"
        with (proof / "replaced-old-engine.log").open("xb") as old_log:
            old_proc = subprocess.Popen([old_engine, "tray", "run"], env=env,
                                        stdout=old_log, stderr=subprocess.STDOUT)
            try:
                until(lambda: "statusItem registered visible=true" in (proof / "replaced-old-engine.log").read_text(errors="replace"),
                      "baseline resident engine did not register before live replacement")
                exchange(installed, staged)
                require(version(installed) == candidate_version and version(staged) == STABLE_VERSION, "whole-app update failed")
                perf_env = dict(env, MCW_PERF_DIAG="1")
                first = run_app(installed, perf_env, proof / "installed-first.log")
                require(old_proc.wait(timeout=15) == 0, "replaced old resident engine did not exit cleanly")
                require(first["owner"] != old_proc.pid, "candidate launch kept the old resident engine PID")
            finally:
                if old_proc.poll() is None:
                    old_proc.terminate()
                    old_proc.wait(timeout=5)
        report["live_engine_replacement"] = True
        report["notification_capture_helper"] = inspect_embedded_helper(installed, args.direct_engine)
        report["direct_collectors"] = inspect_collectors(args.direct_engine.resolve(strict=True), env)
        report["installed_collectors"] = inspect_collectors(installed / "Contents/MacOS/mcw", env)
        report["installed_notification_settings"] = inspect_notification_settings(
            installed / "Contents/MacOS/mcw", env
        )
        report["native_notification_delivery"] = "not exercised"
        exchange(installed, staged)
        require(version(installed) == STABLE_VERSION, "whole-app rollback lost the stable app")
        exchange(installed, staged)
        require(version(installed) == candidate_version, "whole-app opt-in reinstall failed")
        second = run_app(installed, env, proof / "installed-reopen.log")
        require(first["owner"] != second["owner"] and first["flutter"] != second["flutter"],
                "new launch did not establish a new owned engine and Flutter child")
        shutil.rmtree(installed)
        require(not installed.exists() and not any(path.is_relative_to(installed) for _, _, path in processes()),
                "app removal retained an installed payload or process")
        require(all(digest(file) == expected for file, expected in data.items()), "user state changed")
        report.update(status="passed", installed=[first, second], whole_app_upgrade=True,
                      whole_app_rollback=True, whole_app_removal=True, user_data_preserved=True,
                      ad_hoc=True, developer_id=False, notarized=False, tcc_changes=False)
    except Exception as error:
        report["error"] = str(error)
        raise
    finally:
        (proof / "result.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
