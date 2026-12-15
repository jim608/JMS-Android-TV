import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import prepare_jms_android_tv as tv


class TelevisionPreparation(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        source = self.root / 'LICENSE'
        source.write_text('synthetic source', encoding='utf-8')
        git = ['git', '-C', str(self.root)]
        subprocess.run([*git, 'init', '-q'], check=True)
        subprocess.run([*git, 'add', 'LICENSE'], check=True)
        subprocess.run([*git, '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid',
                        '-c', 'commit.gpgsign=false',
                        'commit', '-qm', 'synthetic source'], check=True)
        self.commit = subprocess.check_output([*git, 'rev-parse', 'HEAD'], text=True).strip()
        self.record = {
            'version': '1.2.3', 'versionCode': 100078, 'baseVersionCode': 78, 'mode': 'release',
            'platform': 'android-tv', 'abis': list(tv.ABIS), 'buildId': 'JMS-1.2.3-12345678abcd',
            'sourceCommit': self.commit, 'workspaceCommit': self.commit, 'gitSourceVerified': True,
            'publicationSnapshot': True, 'inputs': [{'path': 'LICENSE', 'sha256': tv.sha256(source)}],
        }
        self.record_path = self.root / 'build.json'
        tv.save_json(self.record_path, self.record)
        self.apk = self.root / 'built.apk'
        self.out = self.root / 'candidate'
        self.badging = (
            "package: name='com.jim608.jms' versionCode='100078' versionName='1.2.3'\n"
            "sdkVersion:'24'\n" + tv.TV_MARKER + "\nleanback-launchable-activity: name='TV'\n"
            "  uses-feature: name='android.software.leanback'\n"
            "native-code: 'armeabi-v7a' 'arm64-v8a'"
        )
        self.signature = ('Verified using v2 scheme (APK Signature Scheme v2): true\n'
                          'Signer #1 certificate SHA-256 digest: ' + tv.SIGNER)
        root_patch = patch.object(tv, 'ROOT', self.root)
        root_patch.start()
        self.addCleanup(root_patch.stop)
        registrant = patch.object(tv, 'require_tv_plugin_registrant')
        self.registrant = registrant.start()
        self.addCleanup(registrant.stop)

    def write_apk(self, bad_abi=None):
        with zipfile.ZipFile(self.apk, 'w') as apk:
            apk.writestr('classes.dex', b'synthetic')
            for abi, (elf_class, machine) in tv.ABIS.items():
                header = b'\x7fELF' + bytes([elf_class, 1]) + b'\0' * 12 + machine.to_bytes(2, 'little')
                for lib in ('libapp.so', 'libflutter.so', 'libmpv.so'):
                    content = header + self.record['buildId'].encode()
                    if abi != bad_abi:
                        content += self.commit.encode()
                    apk.writestr(f'lib/{abi}/{lib}', content)

    def prepare(self, policy=None):
        with patch('prepare_jms_release.run', side_effect=[self.badging, self.signature]):
            tv.prepare(self.apk, self.record_path, self.out, self.root, policy)

    def test_local_candidate_includes_verifiable_source_and_cannot_replace_a_release(self):
        self.write_apk()
        self.prepare()
        manifest = tv.read_json(self.out / 'update.json')
        self.assertEqual(manifest['platform'], 'android-tv')
        self.assertEqual(manifest['abis'], ['armeabi-v7a', 'arm64-v8a'])
        self.assertEqual(manifest['versionCode'], 100078)
        self.assertEqual(tv.read_json(self.out / 'publication-status.json')['nativeSourceAudit'], 'PENDING')
        self.registrant.assert_called_once()
        staged_apk, sdk = self.registrant.call_args.args
        self.assertEqual(staged_apk.name, manifest['apk']['name'])
        self.assertEqual(sdk, self.root)
        for key, name in [('apk', 'JMS-Android-TV-1.2.3-universal.apk'),
                          ('source', 'JMS-Android-TV-1.2.3-source.zip')]:
            self.assertEqual(manifest[key], tv.artifact(self.out / name))
        with zipfile.ZipFile(self.out / manifest['source']['name']) as source:
            self.assertEqual(json.loads(source.read('JMS/build-inputs.json')), self.record)
        with self.assertRaises(FileExistsError):
            self.prepare()

    def test_32_bit_aot_must_belong_to_the_same_source(self):
        self.write_apk(bad_abi='armeabi-v7a')
        with self.assertRaisesRegex(ValueError, 'armeabi-v7a AOT'):
            self.prepare()
        self.assertFalse(self.out.exists())

    def test_missing_dex_plugin_definition_stops_packaging(self):
        self.write_apk()
        self.registrant.side_effect = ValueError('missing registerWith')
        with self.assertRaisesRegex(ValueError, 'registerWith'):
            self.prepare()
        self.assertFalse(self.out.exists())

    def test_refuses_wrong_family_split_or_signer(self):
        self.write_apk()
        original = self.badging
        for needle, replacement, message in (
            (tv.TV_MARKER, '', 'channel marker'),
            ("'armeabi-v7a' ", '', 'Android TV APK'),
            ("versionName='1.2.3'", "versionName='1.2.3' split='config.arm64_v8a'", 'Android TV APK'),
            ('100078', '2078', 'APK version'),
        ):
            with self.subTest(needle=needle), self.assertRaisesRegex(ValueError, message):
                self.badging = original.replace(needle, replacement)
                self.prepare()
            self.assertFalse(self.out.exists())
        self.badging = original
        self.signature = self.signature.replace(tv.SIGNER, 'a' * 64)
        with self.assertRaisesRegex(ValueError, 'established JMS APK signer'):
            self.prepare()

    def test_signed_source_identity_survives_only_review_and_packaging_changes(self):
        source = '1' * 40
        head = '2' * 40
        with patch.object(tv, 'check_jms_lineage', return_value=(tv.REPOSITORY, source)) as lineage, \
                patch.object(tv, 'git') as git:
            tv.verify_review_history(source)
            lineage.assert_called_once_with('jim608/JMS-Android-TV', online=True)
            git.assert_not_called()

        review = 'config/jms_public_privacy_reviews.json'
        with patch.object(tv, 'check_jms_lineage', return_value=(tv.REPOSITORY, head)), \
                patch.object(tv, 'git', side_effect=['', review]) as git:
            tv.verify_review_history(source)
            git.assert_any_call('--no-replace-objects', 'merge-base', '--is-ancestor', source, head)
            git.assert_any_call('--no-replace-objects', 'diff', '--name-only', '--no-renames', source, head, '--')

        for changed in ('lib/main.dart', 'pubspec.lock', 'android/app/build.gradle', 'scripts/build_jms_android.ps1',
                        'scripts/check_jms_git_privacy.py', 'config/jms_android_tv_updates.json'):
            with self.subTest(path=changed), patch.object(tv, 'check_jms_lineage', return_value=(tv.REPOSITORY, head)), \
                    patch.object(tv, 'git', side_effect=['', review + '\n' + changed]):
                with self.assertRaisesRegex(ValueError, 'outside APK review'):
                    tv.verify_review_history(source)

    def test_phone_publication_evidence_does_not_authorize_tv_release(self):
        self.write_apk()
        policy = self.root / 'policy.json'
        tv.save_json(policy, {'schemaVersion': 1, 'repository': 'jim608/JMS-Android'})
        with self.assertRaisesRegex(ValueError, 'jim608/JMS-Android-TV'):
            self.prepare(policy)
        self.assertFalse(self.out.exists())


if __name__ == '__main__':
    unittest.main()
