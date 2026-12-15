"""Prepare a local signed Android TV update and its exact application source."""
import argparse
from pathlib import Path
import re
import shutil
import tempfile
import zipfile

from jms_android_plugin_registrant import require_tv_plugin_registrant
from jms_git_release import check_jms_lineage, git, verify_build_record
from jms_publication import ROOT, SIGNER, evidence_file, publication_gates, read_json, save_json, sha256
from package_jms_sources import committed_archive
from prepare_jms_release import apk_info
from publish_jms_release import release_files, verify_asset_privacy, verify_package


REPOSITORY = 'jim608/JMS-Android-TV'
ABIS = {'armeabi-v7a': (1, 40), 'arm64-v8a': (2, 183)}  # ELF class and machine
TV_MARKER = "meta-data: name='com.jim608.jms.UPDATE_PLATFORM' value='android-tv'"
MAX_APK = 300 * 1024 * 1024


def artifact(path):
    return {'name': path.name, 'size': path.stat().st_size, 'sha256': sha256(path)}


def verify_tv_apk(apk, sdk, record):
    info, signer, _, badging, signature = apk_info(apk, sdk, television=True)
    if signer != SIGNER or not re.search(r'^Verified using v[23](?:\.\d+)? scheme .*: true$', signature, re.M):
        raise ValueError('TV updates require the established JMS APK signer and v2 or newer signing')
    if (TV_MARKER not in badging.splitlines() or not re.search(r'^leanback-launchable-activity:', badging, re.M)
            or not re.search(r"^\s*uses-feature: name='android\.software\.leanback'", badging, re.M)):
        raise ValueError('APK lacks Android TV channel marker, Leanback feature or launcher')
    if info['versionName'] != record['version'] or info['versionCode'] != record['versionCode']:
        raise ValueError('APK version differs from its TV build record')
    if (type(record['baseVersionCode']) is not int or record['baseVersionCode'] <= 0
            or info['versionCode'] != 100000 + record['baseVersionCode'] or not 24 <= info['minSdk'] <= 100):
        raise ValueError('APK does not match TV versionCode or minSdk requirements')
    with zipfile.ZipFile(apk) as archive:
        for abi, (elf_class, machine) in ABIS.items():
            for library in ('libapp.so', 'libflutter.so', 'libmpv.so'):
                with archive.open(f'lib/{abi}/{library}') as stream:
                    header = stream.read(20)
                    if header[:6] != b'\x7fELF' + bytes([elf_class, 1]) or int.from_bytes(header[18:20], 'little') != machine:
                        raise ValueError(f'{abi}/{library} has the wrong ELF architecture')
                    if library == 'libapp.so':
                        aot = stream.read()
                        if not all(record[key].encode() in aot for key in ('buildId', 'sourceCommit')):
                            raise ValueError(f'{abi} AOT lacks the recorded build or source identity')
    return info, badging, signature


def verify_review_history(source_commit):
    """Allow post-build APK review evidence without rebinding the signed app."""
    _, head = check_jms_lineage(REPOSITORY, online=True)
    if source_commit == head:
        return
    # New ELF reviews include the final APK digest and cannot predate the APK.
    # Check the exact original build inputs separately in committed_archive.
    git('--no-replace-objects', 'merge-base', '--is-ancestor', source_commit, head)
    changed = git('--no-replace-objects', 'diff', '--name-only', '--no-renames', source_commit, head, '--')
    allowed = {
        'config/jms_public_privacy_reviews.json',
        'scripts/prepare_jms_android_tv.py',
        'scripts/test_jms_android_tv_release.py',
    }
    if set(changed.splitlines()) - allowed:
        raise ValueError('The TV publication branch contains changes outside APK review and packaging tools')


def prepare(apk, record_path, output, sdk, policy_path=None):
    record = read_json(record_path)
    version = record['version']
    commit = record['sourceCommit']
    verify_build_record(record, commit)
    if (record.get('mode') != 'release' or record.get('platform') != 'android-tv'
            or record.get('publicationSnapshot') is not True or not record.get('inputs')
            or sorted(record.get('abis', [])) != sorted(ABIS)
            or not re.fullmatch(r'[0-9A-Za-z][0-9A-Za-z._+-]*', version)
            or not re.fullmatch(r'JMS-' + re.escape(version) + r'-[0-9a-f]{12}', record['buildId'])
            or not re.fullmatch(r'[0-9a-f]{40}', commit)):
        raise ValueError('A verified committed release build for both TV architectures is required')
    if output.exists():
        raise FileExistsError(f'Refusing to replace {output}')
    if not 0 < apk.stat().st_size <= MAX_APK:
        raise ValueError('APK size is outside update client limits')
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as scratch:
        stage = Path(scratch) / 'candidate'
        stage.mkdir()
        staged_apk = stage / f'JMS-Android-TV-{version}-universal.apk'
        shutil.copyfile(apk, staged_apk)
        info, badging, signature = verify_tv_apk(staged_apk, sdk, record)
        require_tv_plugin_registrant(staged_apk, sdk)
        source = stage / f'JMS-Android-TV-{version}-source.zip'
        committed_archive(commit, source, ROOT, record)
        save_json(stage / 'update.json', {
            'schemaVersion': 1, 'platform': 'android-tv', **info,
            'sourceCommit': commit, 'buildId': record['buildId'],
            'apk': artifact(staged_apk), 'source': artifact(source),
        })
        verify_package(stage, record, staged_apk)
        (stage / 'apk-badging.txt').write_text(badging + '\n', encoding='utf-8')
        (stage / 'apk-signature.txt').write_text(signature + '\n', encoding='utf-8')
        status = {'repository': REPOSITORY, 'sourceCommit': commit, 'signerSha256': SIGNER, 'status': 'LOCAL_ONLY',
                  'nativeSourceAudit': 'PENDING', 'signingCustodyAudit': 'PENDING'}
        if policy_path is not None:
            policy = read_json(policy_path)
            failures = publication_gates(policy, staged_apk, SIGNER, repository=REPOSITORY)
            if failures:
                raise ValueError('; '.join(failures))
            verify_review_history(commit)
            status.update(status='RELEASE_CHECKS_PASSED', nativeSourceAudit='PASS', signingCustodyAudit='PASS')
        save_json(stage / 'publication-status.json', status)
        if policy_path is not None:
            files = release_files(stage, read_json(evidence_file(policy['nativeEvidence'])))
            verify_asset_privacy(files)
        stage.rename(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', required=True, type=Path)
    parser.add_argument('--build-record', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--build-tools', type=Path, default=ROOT / '.jms-tools/android-sdk/build-tools/35.0.0')
    parser.add_argument('--publication-policy', type=Path,
                        help='Verify TV signer custody, both-ABI native evidence, materials and asset privacy')
    args = parser.parse_args()
    prepare(args.apk, args.build_record, args.output, args.build_tools, args.publication_policy)
    print(f'Local candidate: {args.output}')
    if args.publication_policy is None:
        print('Native corresponding-source and publication checks pending; use --publication-policy before distribution.')


if __name__ == '__main__':
    main()
