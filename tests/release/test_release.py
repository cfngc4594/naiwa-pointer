import contextlib
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import tempfile
import unittest
import zipfile
from unittest.mock import patch

from macho_fixture import macho_slice, universal_macho

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('release', ROOT / 'scripts/ci/release.py')
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)
SHA = 'a' * 40


MOCK_GH = r'''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import shutil
import sys
args = sys.argv[1:]
with open(os.environ['CALL_LOG'], 'a') as stream:
    stream.write(' '.join(args) + '\n')
if args[0] == 'api':
    endpoint = args[1]
    method = args[args.index('--method') + 1]
    code, data = 200, {}
    tag_state = Path(os.environ['TAG_STATE'])
    if '/releases/tags/' in endpoint:
        if os.environ.get('MOCK_EXISTING_RELEASE'):
            data = {'body': 'foreign release', 'target_commitish': 'b' * 40, 'draft': False, 'assets': []}
        else:
            code = 404
    elif '/releases?' in endpoint:
        data = []
    elif '/git/ref/tags/' in endpoint:
        if tag_state.exists():
            data = json.loads(tag_state.read_text())
        else:
            code = 404
    elif endpoint.endswith('/git/refs') and method == 'POST':
        payload = json.load(sys.stdin)
        data = {'object': {'type': 'commit', 'sha': payload['sha']}}
        tag_state.write_text(json.dumps(data))
        code = 201
    elif endpoint.endswith('/releases/latest'):
        code = 404
    else:
        raise SystemExit('Unexpected mock API request: ' + endpoint)
    print(f'HTTP/2.0 {code} Response\nContent-Type: application/json\n\n' + json.dumps(data))
    raise SystemExit(1 if code >= 400 else 0)
if args[:2] == ['release', 'create']:
    shutil.copyfile(args[args.index('--notes-file') + 1], os.environ['NOTES_RECORD'])
if args[:2] == ['release', 'upload'] and os.environ.get('MOCK_FAIL_UPLOAD'):
    raise SystemExit(1)
'''


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def app(self):
        app = self.root / 'source/build/NaiwaPointer.app'
        (app / 'Contents/MacOS').mkdir(parents=True)
        (app / 'Contents/Resources/Cursors').mkdir(parents=True)
        (app / 'Contents/MacOS/NaiwaPointer').write_bytes(universal_macho())
        (app / 'Contents/Resources/AppIcon.icns').write_bytes(b'icon')
        (app / 'Contents/Resources/Cursors/arrow.png').write_bytes(b'cursor')
        info = {'CFBundleIdentifier': 'com.naiwa.pointer', 'CFBundleExecutable': 'NaiwaPointer',
                'CFBundlePackageType': 'APPL', 'LSMinimumSystemVersion': '14.0',
                'CFBundleShortVersionString': '1.2.0', 'CFBundleVersion': '7'}
        with open(app / 'Contents/Info.plist', 'wb') as stream:
            plistlib.dump(info, stream)
        return app

    def archive(self, entries):
        path = self.root / 'malicious.zip'
        with zipfile.ZipFile(path, 'w') as package:
            for name, content in entries:
                package.writestr(name, content)
        return path

    def reject_archive(self, path, digest=None):
        with self.assertRaises(ValueError):
            release.unpack(path, self.root / 'unpacked', digest or release.sha256(path), '1.2.0', '7')
        self.assertFalse((self.root / 'unpacked').exists())

    def test_valid_inputs(self):
        release.validate_inputs(SHA, '1.2.0', '7')

    def test_invalid_inputs_cannot_be_shell_expressions_or_refs(self):
        for sha, version, build in [
            ('main', '1.0.0', '1'), (SHA + '\n', '1.0.0', '1'),
            (SHA, '$(id)', '1'), (SHA, '1.2.3; id', '1'),
            (SHA, 'v1.2.3', '1'), (SHA, '01.2.3', '1'),
            (SHA, '1.2.3-beta', '1'), (SHA, '1.2.3', '0'),
        ]:
            with self.subTest(sha=sha, version=version, build=build), self.assertRaises(ValueError):
                release.validate_inputs(sha, version, build)

    def test_prepare_unpack_roundtrip_preserves_executable_and_metadata(self):
        self.app()
        with contextlib.redirect_stdout(io.StringIO()):
            release.prepare(self.root / 'source', self.root / 'out', SHA, '1.2.0', '7')
        archive = self.root / 'out/unsigned.zip'
        release.unpack(archive, self.root / 'unpacked', release.sha256(archive), '1.2.0', '7')
        app = self.root / 'unpacked/NaiwaPointer.app'
        binary = app / 'Contents/MacOS/NaiwaPointer'
        self.assertTrue(os.access(binary, os.X_OK))
        self.assertEqual(binary.read_bytes(), universal_macho())
        with open(app / 'Contents/Info.plist', 'rb') as stream:
            info = plistlib.load(stream)
        self.assertEqual(info['CFBundleVersion'], '7')
        self.assertEqual(info['CFBundleShortVersionString'], '1.2.0')
        metadata = json.loads((self.root / 'out/build.json').read_text())
        self.assertEqual(metadata['source_sha'], SHA)
        self.assertEqual(metadata['architecture'], 'universal')

    def test_bundle_accepts_fat64_with_arm64_first(self):
        app = self.app()
        (app / 'Contents/MacOS/NaiwaPointer').write_bytes(universal_macho(('arm64', 'x86_64'), fat64=True))
        release.validate_tree(app, '1.2.0', '7')

    def test_bundle_requires_both_generic_architectures(self):
        app = self.app()
        binary = app / 'Contents/MacOS/NaiwaPointer'
        for name, data in {
            'thin arm64': macho_slice('arm64'),
            'thin x86_64': macho_slice('x86_64'),
            'one fat slice': universal_macho(('arm64',)),
            'duplicate arm64': universal_macho(('arm64', 'arm64')),
            'x86_64h instead of x86_64': universal_macho(('x86_64h', 'arm64')),
        }.items():
            with self.subTest(name=name):
                binary.write_bytes(data)
                with self.assertRaisesRegex(ValueError, 'arm64 and x86_64'):
                    release.validate_tree(app, '1.2.0', '7')

    def test_bundle_rejects_falsely_labeled_and_truncated_slices(self):
        app = self.app()
        binary = app / 'Contents/MacOS/NaiwaPointer'
        data = universal_macho()
        binary.write_bytes(data[:-len(macho_slice('arm64'))] + macho_slice('x86_64'))
        with self.assertRaisesRegex(ValueError, 'slice header'):
            release.validate_tree(app, '1.2.0', '7')
        binary.write_bytes(data[:-1])
        with self.assertRaisesRegex(ValueError, 'slice extent'):
            release.validate_tree(app, '1.2.0', '7')

    def test_prepare_rejects_wrong_version_without_rewriting_the_bundle(self):
        app = self.app()
        plist = app / 'Contents/Info.plist'
        original = plist.read_bytes()
        with self.assertRaisesRegex(ValueError, 'bundle metadata'):
            release.prepare(self.root / 'source', self.root / 'out', SHA, '2.0.0', '7')
        self.assertEqual(plist.read_bytes(), original)
        self.assertFalse((self.root / 'out').exists())

    def test_bundle_rejects_extra_executable_and_symlink(self):
        app = self.app()
        extra = app / 'Contents/MacOS/helper'
        extra.write_text('malicious helper')
        with self.assertRaises(ValueError):
            release.prepare(self.root / 'source', self.root / 'out', SHA, '1.2.0', '7')
        extra.unlink()
        extra.symlink_to('/etc/passwd')
        with self.assertRaises(ValueError):
            release.prepare(self.root / 'source', self.root / 'out', SHA, '1.2.0', '7')

    def test_archive_rejects_path_traversal_absolute_and_normalized_paths(self):
        for name in ['../outside', '/tmp/owned', 'NaiwaPointer.app/Contents/Resources/Cursors/../owned.png',
                     'NaiwaPointer.app//Contents/Info.plist', 'NaiwaPointer.app/Contents/Resources/Cursors/a\\b.png']:
            with self.subTest(name=name):
                self.reject_archive(self.archive([(name, b'bad')]))

    def test_archive_rejects_symlinks(self):
        item = zipfile.ZipInfo('NaiwaPointer.app/Contents/Info.plist')
        item.create_system = 3
        item.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.reject_archive(self.archive([(item, b'/etc/passwd')]))

    def test_archive_rejects_duplicate_entries(self):
        import warnings
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            path = self.archive([('NaiwaPointer.app/Contents/Info.plist', b'a')] * 2)
        self.reject_archive(path)

    def test_archive_rejects_wrong_digest(self):
        self.reject_archive(self.archive([('NaiwaPointer.app/Contents/Info.plist', b'a')]), '0' * 64)

    def test_archive_rejects_expansion_limit_before_extraction(self):
        path = self.archive([('NaiwaPointer.app/Contents/Info.plist', b'oversized')])
        with patch.object(release, 'MAX_SIZE', 1):
            self.reject_archive(path)

    def publication(self):
        output = self.root / 'signed'
        output.mkdir()
        name = 'NaiwaPointer-1.2.0-universal.dmg'
        (output / name).write_bytes(b'signed-dmg-fixture')
        digest = hashlib.sha256((output / name).read_bytes()).hexdigest()
        manifest = {
            'source_repository': release.SOURCE, 'source_sha': SHA,
            'version': '1.2.0', 'build_number': '7', 'architecture': 'universal',
            'dmg_filename': name, 'dmg_sha256': digest, 'release_workflow_sha': SHA,
        }
        (output / 'release.json').write_text(json.dumps(manifest))
        (output / 'SHA256SUMS.txt').write_text(f'{digest}  {name}\n')
        tools = self.root / 'bin'
        tools.mkdir()
        gh = tools / 'gh'
        gh.write_text(MOCK_GH)
        gh.chmod(0o755)
        env = dict(os.environ, PATH=str(tools) + os.pathsep + os.environ['PATH'],
                   OUTPUT_DIR=str(output), SOURCE_SHA=SHA, RELEASE_VERSION='1.2.0', BUILD_NUMBER='7',
                   GITHUB_STEP_SUMMARY=str(self.root / 'summary.md'), GITHUB_OUTPUT=str(self.root / 'outputs.txt'),
                   GITHUB_REPOSITORY='example/release', GITHUB_SHA=SHA, GITHUB_RUN_ID='42', GH_TOKEN='test-token',
                   CALL_LOG=str(self.root / 'gh-calls'), NOTES_RECORD=str(self.root / 'notes.md'), TAG_STATE=str(self.root / 'tag.json'))
        return output, env

    def run_publisher(self, env):
        return subprocess.run(['bash', str(ROOT / 'scripts/ci/publish.sh')], env=env, capture_output=True, text=True)

    def test_publish_uses_draft_upload_then_publish(self):
        _, env = self.publication()
        result = self.run_publisher(env)
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = [line for line in (self.root / 'gh-calls').read_text().splitlines() if line.startswith('release ')]
        self.assertEqual([line.split()[1] for line in calls], ['create', 'upload', 'upload', 'upload', 'edit'])
        self.assertIn('--draft', calls[0])
        self.assertIn('--generate-notes', calls[0])
        self.assertIn('--title Naiwa Pointer v1.2.0', calls[0])
        self.assertIn('--draft=false', calls[-1])
        self.assertNotIn('--clobber', '\n'.join(calls))
        self.assertIn('--repo example/release', calls[0])
        self.assertIn('--target ' + SHA, calls[0])

    def test_release_notes_identify_the_stapled_container_and_build_source(self):
        _, env = self.publication()
        result = self.run_publisher(env)
        self.assertEqual(result.returncode, 0, result.stderr)
        notes = Path(env['NOTES_RECORD']).read_text()
        self.assertIn('NaiwaPointer-1.2.0-universal.dmg', notes)
        self.assertIn('Apple Silicon（arm64）和 Intel（x86_64）', notes)
        self.assertIn('最终 DMG 已通过 Apple 公证并附加公证票据', notes)
        self.assertNotIn('应用和 DMG 均已使用 Developer ID 签名、通过 Apple 公证并附加票据', notes)
        self.assertIn('shasum -a 256 -c SHA256SUMS.txt', notes)
        self.assertIn('https://github.com/example/release/commit/' + SHA, notes)
        self.assertIn('/actions/runs/42', notes)

    def test_local_publication_uses_workflow_commit_and_original_assets(self):
        output, env = self.publication()
        before = (output / 'NaiwaPointer-1.2.0-universal.dmg').read_bytes()
        result = self.run_publisher(env)
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = [line for line in (self.root / 'gh-calls').read_text().splitlines() if line.startswith('release ')]
        self.assertIn('--repo example/release', calls[0])
        self.assertIn('--target ' + SHA, calls[0])
        self.assertEqual((output / 'NaiwaPointer-1.2.0-universal.dmg').read_bytes(), before)

    def test_annotated_event_object_does_not_replace_source_commit_in_metadata(self):
        _, env = self.publication()
        env['GITHUB_SHA'] = 'c' * 40
        result = self.run_publisher(env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('--target ' + SHA, (self.root / 'gh-calls').read_text())

    def test_publish_rejects_foreign_source_repository(self):
        output, env = self.publication()
        manifest = output / 'release.json'
        metadata = json.loads(manifest.read_text())
        metadata['source_repository'] = 'another/repository'
        manifest.write_text(json.dumps(metadata))
        self.assertNotEqual(self.run_publisher(env).returncode, 0)
        self.assertFalse((self.root / 'gh-calls').exists())

    def test_publish_rejects_tampered_dmg_before_any_api_call(self):
        output, env = self.publication()
        (output / 'NaiwaPointer-1.2.0-universal.dmg').write_bytes(b'tampered')
        self.assertNotEqual(self.run_publisher(env).returncode, 0)
        self.assertFalse((self.root / 'gh-calls').exists())

    def test_publish_rejects_thin_architecture_metadata(self):
        output, env = self.publication()
        manifest = output / 'release.json'
        metadata = json.loads(manifest.read_text())
        metadata['architecture'] = 'arm64'
        manifest.write_text(json.dumps(metadata))
        result = self.run_publisher(env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Release metadata mismatch', result.stderr)
        self.assertFalse((self.root / 'gh-calls').exists())

    def test_publish_rejects_wrong_source_before_any_api_call(self):
        output, env = self.publication()
        path = output / 'release.json'
        metadata = json.loads(path.read_text())
        metadata['source_sha'] = 'c' * 40
        path.write_text(json.dumps(metadata))
        self.assertNotEqual(self.run_publisher(env).returncode, 0)
        self.assertFalse((self.root / 'gh-calls').exists())

    def test_publish_refuses_existing_release(self):
        _, env = self.publication()
        env['MOCK_EXISTING_RELEASE'] = '1'
        self.assertNotEqual(self.run_publisher(env).returncode, 0)
        self.assertEqual(len((self.root / 'gh-calls').read_text().splitlines()), 1)

    def test_publish_does_not_publish_after_failed_upload(self):
        _, env = self.publication()
        env['MOCK_FAIL_UPLOAD'] = '1'
        self.assertNotEqual(self.run_publisher(env).returncode, 0)
        self.assertNotIn('release edit', (self.root / 'gh-calls').read_text())


if __name__ == '__main__':
    unittest.main()
