"""Hosted-only runtime replay of immutable, individually pinned B5 products.
Product and harness provenance stay separate; both Mac pins retain the verified Skia configuration.
No product build, installation, re-signing, permission grant or fallback download.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import posixpath
import re
import shutil
import subprocess
import tarfile
import zipfile

REPOSITORY = 'Roman-Cuisset/miccamwatch'
PINS = {
    ('macos', 'arm64'): dict(run=41471689681,
        source='01aae74e4430faed0564372c23819af0e2c858f6', artifact=13156323629,
        zip_sha256='97f10902532ade49a0118a79831f9f4963089b55a0ecf08ac346d6ebba97aba0',
        native_sha256='dcfd3b27f428e7d4c45029a4253ee74a657dc008ef8c77ab96331c1c8394d4e4'),
    ('macos', 'x86_64'): dict(run=41476279179,
        source='c75fbd870212a387aac3fd49957ce2f1f8bf20aa', artifact=13158772655,
        zip_sha256='6cda83b9946e99d8f954c5623743c05b4f9d3dd258af7b8c76de96f8391fbdc0',
        native_sha256='6863268305246ce9f79e16653451cbedea2af765842193c2215484c42b283cf3'),
    ('linux', 'x86_64'): dict(run=41422733643,
        source='90d69b4738f76485e40f1002125de1d46c6254c3', artifact=13130543571,
        zip_sha256='eadf89691b1c4a6992014d8e383b59026bcd9ec3626a708e46e01201237edffc',
        native_sha256='67a6f101708bbe49e5ece263bb02ed97b83ce6b9ad31e1a288c3516f4f5e1444'),
}
LINUX_RENDERER_PIN = dict(
    run=45434036191, source='199436c5ccc33a67b787f2d7875bbfdd5fc809f3', artifact=14941581338,
    zip_sha256='cc7b4e82664df9aff1a818cc1dd108052d9a8788f44b090987396eace146b970',
    native_sha256='bb125370391cbc90782d73a25f8db11a2f73bd849d54522ebd5574885bbe4fea',
)


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    result = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024*1024), b''):
            result.update(block)
    return result.hexdigest()


def api(route):
    result = subprocess.run(['gh', 'api', 'repos/'+REPOSITORY+'/'+route],
                            capture_output=True, text=True, check=True, timeout=60)
    return json.loads(result.stdout)


def named_linux_build(run):
    build = api(f'actions/runs/{run}')
    require(build['status'] == 'completed' and build['head_branch'] == os.environ['GITHUB_REF_NAME'],
            'Named build must be completed on this development branch')
    source = build['head_sha']
    require(re.fullmatch('[a-f0-9]{40}', source) is not None, 'Malformed native build SHA')
    jobs = api(f'actions/runs/{run}/jobs?per_page=100')['jobs']
    require(any(job['name'].endswith('Ubuntu 22.04 x64 Mint-baseline development bundle')
                and any(step['name'] == 'Build package and audit actual Ubuntu 22.04 symbol floors'
                        and step['conclusion'] == 'success' for step in job['steps']) for job in jobs),
            'Named Linux product has no successful build and ABI audit')
    name = 'flutter-linux-x64-ubuntu2204-baseline-' + source
    matches = [artifact for artifact in api(f'actions/runs/{run}/artifacts?per_page=100')['artifacts']
               if artifact['name'] == name and not artifact['expired']]
    require(len(matches) == 1, 'Named Linux bundle must have one available evidence archive')
    artifact, = matches
    digest = artifact.get('digest', '')
    require(re.fullmatch('sha256:[a-f0-9]{64}', digest) is not None, 'Missing artifact SHA-256')
    return dict(run=run, source=source, artifact=artifact['id'],
                zip_sha256=digest.removeprefix('sha256:'), native_sha256=None)


def validate_prefix(prefix, target, mode, source):
    manifest = json.loads((prefix/'qualification-manifest.json').read_text())
    require(manifest['feature'] == 'flutter-desktop', 'Wrong frozen feature')
    actual = {path.relative_to(prefix).as_posix(): path for path in prefix.rglob('*')
              if (path.is_file() or path.is_symlink()) and path != prefix/'qualification-manifest.json'}
    if target == 'macos':
        require(manifest['architecture'] == platform.machine()
                and manifest['mode'] == mode, 'Wrong frozen Mac mode/architecture')
        expected = {row['path']: row for row in manifest['files']}
        require(len(expected) == len(manifest['files']), 'Duplicate frozen Mac paths')
        require(set(actual) == set(expected), 'Missing/extra frozen Mac payload')
        for name, row in expected.items():
            path = actual[name]
            if 'symlink' in row:
                require(path.is_symlink() and os.readlink(path) == row['symlink']
                        and path.resolve().is_relative_to(prefix), 'Changed/escaping frozen symlink')
            else:
                require(not path.is_symlink() and path.stat().st_size == row['bytes']
                        and sha(path) == row['sha256'], 'Changed frozen Mac bytes: '+name)
    else:
        require(manifest['source_revision'] == source and manifest['mode'] == mode,
                'Wrong frozen Linux source/mode')
        actual.pop('SHA256SUMS', None)
        require(set(actual) == set(manifest['files']), 'Missing/extra frozen Linux payload')
        for name, digest in manifest['files'].items():
            require(not actual[name].is_symlink() and sha(actual[name]) == digest,
                    'Changed frozen Linux bytes: '+name)
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', choices=['macos', 'linux'], required=True)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--linux-renderer-probe', action='store_true')
    parser.add_argument('--linux-build-run', type=int)
    args = parser.parse_args()
    require(os.environ.get('RUNNER_ENVIRONMENT') == 'github-hosted' and os.geteuid() != 0,
            'Disposable non-root GitHub-hosted replay only')
    require(platform.system() == ('Darwin' if args.platform == 'macos' else 'Linux'), 'Wrong native host')
    require(os.environ['GITHUB_REPOSITORY'] == REPOSITORY, 'Wrong repository')
    root = args.root.resolve()
    allowed = Path(os.environ['RUNNER_TEMP']).resolve() if args.platform == 'macos' else Path.home()/'mcw-qualification'
    require(root.is_relative_to(allowed), 'Replay output outside qualification scope')
    if not root.exists():
        root.mkdir(mode=0o700)
    replay = root/'replay'
    replay.mkdir(mode=0o700)
    architecture = platform.machine()
    if args.linux_renderer_probe:
        require(args.platform == 'linux' and architecture == 'x86_64',
                'Renderer comparison requires the pinned Linux x64 product')
    require((args.platform, architecture) in PINS, 'No audited B5 replay artifact for this platform/architecture')
    if args.linux_build_run is not None:
        require(args.linux_build_run > 0 and args.platform == 'linux' and not args.linux_renderer_probe,
                'Named construction replay is for Linux x64 only')
        pin = named_linux_build(args.linux_build_run)
    else:
        pin = LINUX_RENDERER_PIN if args.linux_renderer_probe else PINS[(args.platform, architecture)]
    product_source, run, artifact_id = pin['source'], pin['run'], pin['artifact']
    zip_digest, native_digest = pin['zip_sha256'], pin['native_sha256']
    expected_name = ('flutter-macos-'+architecture if args.platform == 'macos'
                     else 'flutter-linux-x64-ubuntu2204-baseline')+'-'+product_source
    metadata = api('actions/artifacts/'+str(artifact_id))
    require(metadata['name'] == expected_name and not metadata['expired']
            and metadata['workflow_run']['id'] == run
            and metadata['workflow_run']['head_sha'] == product_source
            and metadata['digest'] == 'sha256:'+zip_digest, 'Artifact provenance mismatch')
    comparison = api('compare/'+product_source+'...'+os.environ['GITHUB_SHA'])
    require(comparison['merge_base_commit']['sha'] == product_source and len(comparison['files']) < 300,
            'Replay source ancestry/diff is incomplete')
    allowed_exact = {'.github/workflows/ci.yml', '.github/workflows/flutter-qualification.yml',
                     '.github/workflows/flutter-windows-qualification.yml',
                     'installer/tests/native_macos_menu.py'}
    if args.platform == 'linux':
        # This Apple-only plist cannot affect the frozen Linux native/Dart payload.
        # Do not exempt it for a Mac replay: the renderer is product configuration.
        allowed_exact.add('desktop/flutter/macos/Runner/Info.plist')
    if args.linux_build_run is not None:
        # Packaging/fixtures can change while replaying the original, hashed Linux package.
        allowed_exact.update({'installer/hybrid_payload.py', 'installer/tests/macos-hybrid-installed.py'})
    changed = [row['filename'] for row in comparison['files']]
    # The renderer probe repeats a measurement from the exact archived source.
    # Its results describe that product alone, even when the harness is newer.
    if not args.linux_renderer_probe:
        require(all(name in allowed_exact or name.startswith(('desktop/qualification/', 'docs/'))
                    for name in changed), 'Product source changed since frozen build; rebuild required')
    (replay/'artifact.json').write_text(json.dumps(metadata, indent=2))
    archive = replay/'original-artifact.zip'
    with archive.open('xb') as output:
        subprocess.run(['gh', 'api', 'repos/'+REPOSITORY+'/actions/artifacts/'+str(artifact_id)+'/zip'],
                       stdout=output, check=True, timeout=180)
    require(sha(archive) == zip_digest, 'Artifact ZIP SHA256 mismatch')
    native = replay/'original-native.tar.gz'
    with zipfile.ZipFile(archive) as package:
        basename = 'evidence-native.tar.gz' if args.platform == 'macos' else 'miccamwatch-b3-linux-x64-qualification.tar.gz'
        matches = [item for item in package.infolist() if PurePosixPath(item.filename).name == basename]
        require(len(matches) == 1, 'Missing/duplicate native archive')
        with package.open(matches[0]) as source, native.open('xb') as output:
            shutil.copyfileobj(source, output, 1024*1024)
        if args.linux_build_run is not None:
            checksums = [item for item in package.infolist()
                         if PurePosixPath(item.filename).name == 'archive.SHA256SUMS']
            require(len(checksums) == 1 and checksums[0].file_size <= 4096, 'Missing native TAR receipt')
            expected = re.fullmatch(r'([a-f0-9]{64})  [^\r\n]*/' + re.escape(basename) + r'\n?',
                                    package.read(checksums[0]).decode('utf-8'))
            require(expected is not None, 'Malformed native TAR receipt')
            native_digest = expected[1]
        if args.platform == 'linux':
            helpers = [item for item in package.infolist() if PurePosixPath(item.filename).name == 'linux_xwindow']
            require(len(helpers) == 1, 'Missing/duplicate owned-window helper')
            helper = root/'linux_xwindow'
            with package.open(helpers[0]) as source, helper.open('xb') as output:
                shutil.copyfileobj(source, output)
            require(args.linux_build_run is not None or
                    sha(helper) == '55ce40fa80ade032c9b6557fe9bf47597d93c73c957f76e305183ffdf8a590ac',
                    'Owned-window helper SHA256 mismatch')
            helper.chmod(0o700)  # only this verified new fixture; ZIP loses executable modes
    require(sha(native) == native_digest, 'Native TAR SHA256 mismatch')
    top = 'evidence' if args.platform == 'macos' else 'bundle'
    with tarfile.open(native) as package:
        for member in package.getmembers():
            parts = PurePosixPath(member.name)
            require(not parts.is_absolute() and '..' not in parts.parts
                    and parts.parts and parts.parts[0] == top, 'Escaping TAR member')
            require(member.isfile() or member.isdir() or member.issym() or member.islnk(),
                    'Unexpected native TAR object')
            if member.issym() or member.islnk():
                target = posixpath.normpath(posixpath.join(str(parts.parent), member.linkname)
                                            if member.issym() else member.linkname)
                require(target.startswith(top+'/'), 'Escaping TAR link')
    destination = replay/'frozen' if args.platform == 'macos' else root
    if args.platform == 'macos':
        destination.mkdir(mode=0o700)
    subprocess.run(['/usr/bin/tar', '-xzf', str(native), '-C', str(destination)], check=True, timeout=120)
    environment = {}
    if args.platform == 'macos':
        evidence = destination/'evidence'
        for variant in ('release', 'instrumented'):
            mode = 'settings_development' if variant == 'instrumented' else 'read_only_development'
            validate_prefix(evidence/(variant+'-prefix'), 'macos', mode, product_source)
        target = Path(__file__).resolve().parents[2]/'target/release/mcw'
        target.parent.mkdir(parents=True, exist_ok=True)
        require(not target.exists(), 'Unexpected release binary: no overwrite permitted')
        shutil.copy2(evidence/'release-prefix/mcw', target)
        environment = {'MCW_FROZEN_RELEASE_APP': str(evidence/'release-prefix/desktop/MicCamWatch.app'),
                       'MCW_FROZEN_INSTRUMENTED_APP': str(evidence/'instrumented-prefix/desktop/MicCamWatch.app')}
    else:
        validate_prefix(root/'bundle', 'linux', 'settings_development', product_source)
        if args.linux_build_run is not None:
            environment = {'MCW_FROZEN_LINUX_SOURCE': product_source}
    with open(os.environ['GITHUB_ENV'], 'a') as output:
        for key, value in environment.items():
            require('\n' not in value and '\r' not in value, 'Invalid environment path')
            output.write(key+'='+value+'\n')
    receipt = dict(status='restored-and-pinned', product_source=product_source,
                   harness_source=os.environ['GITHUB_SHA'], original_run=run,
                   artifact_id=artifact_id, zip_sha256=zip_digest, native_tar_sha256=native_digest,
                   changed_controller_paths=changed,
                   purpose='pinned renderer comparison' if args.linux_renderer_probe else 'runtime qualification',
                   builds_and_unit_suites='NOT rerun in replay; source run retains original results',
                   runtime='Not established by restoration; subsequent owned tests must pass')
    (root/'replay-products.json').write_text(json.dumps(receipt, indent=2))
    print(json.dumps(receipt))


if __name__ == '__main__':
    main()
