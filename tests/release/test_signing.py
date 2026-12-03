"""Exercise signing failure boundaries with fake Apple tools, never real credentials."""

import base64
import json
import os
from pathlib import Path
import hashlib
import ssl
import subprocess
import sys
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[2]

MOCK = r'''import json
import os
from pathlib import Path
import shutil
import sys
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if tool == 'python3' and Path(args[0]).name != 'dmg_layout.py':
    os.execv(sys.executable, [sys.executable, *args])
with open(os.environ['CALL_LOG'], 'a') as log:
    # Deliberately do not record credential arguments.
    action = ' '.join(args[:2]) if tool == 'xcrun' else (args[0] if args else '')
    if tool == 'python3':
        action = 'dmg_layout.py'
    if tool == 'hdiutil' and '-force' in args:
        action += ' -force'
    log.write(tool + ' ' + action + '\n')
if tool == 'security':
    if args[0] == 'create-keychain':
        Path(args[-1]).touch()
    elif args[0] == 'delete-keychain':
        Path(args[-1]).unlink(missing_ok=True)
    elif args[0] == 'list-keychains':
        if '-s' in args:
            Path(os.environ['KEYCHAIN_REGISTRATION']).write_text(json.dumps(args[args.index('-s') + 1:]))
        else:
            print('"/tmp/fixture login.keychain-db"')
    elif args[0] == 'find-certificate':
        if os.environ.get('MOCK_IDENTITY_MODE') != 'missing-certificate':
            print('SHA-1 hash: ' + 'A' * 40)
    elif args[0] == 'find-identity':
        mode = os.environ.get('MOCK_IDENTITY_MODE', 'valid')
        if mode not in ('missing-certificate', 'missing-key') and ('-v' not in args or mode != 'untrusted'):
            print('1) ' + 'A' * 40 + ' "Developer ID Application: Test (ABCDEFGHIJ)"')
    elif args[0] == 'set-key-partition-list' and os.environ.get('MOCK_FAIL_KEY_ACCESS'):
        print('error: The specified item could not be found in the keychain.', file=sys.stderr)
        raise SystemExit(1)
elif tool == 'codesign':
    if '--sign' in args and os.environ.get('MOCK_REQUIRE_SEARCH_LIST'):
        state = Path(os.environ['KEYCHAIN_REGISTRATION'])
        registered = json.loads(state.read_text()) if state.exists() else []
        if args[args.index('--keychain') + 1] not in registered:
            print('error: The specified item could not be found in the keychain.', file=sys.stderr)
            raise SystemExit(1)
    if '--display' in args:
        arch = args[args.index('--architecture') + 1]
        with open(os.environ['CALL_LOG'], 'a') as log:
            log.write('signature ' + arch + '\n')
        team = 'WRONGTEAM1' if arch == os.environ.get('MOCK_BAD_ARCH') else os.environ.get('MOCK_TEAM', 'ABCDEFGHIJ')
        print('TeamIdentifier=' + team)
        print('Authority=Developer ID Application: Test (ABCDEFGHIJ)')
        print('CodeDirectory v=20500 flags=0x10000(runtime)')
    if '--verify' in args and args[-1].endswith('.app') and '--all-architectures' not in args:
        raise SystemExit('App verification must cover both architectures')
elif tool == 'xcrun':
    if args[:2] == ['notarytool', 'submit']:
        if os.environ.get('MOCK_NOTARY_EMPTY'):
            print('Apple request failed', file=sys.stderr)
            raise SystemExit(1)
        artifact = args[2]
        invalid = os.environ.get('MOCK_NOTARY_FAILURE', '')
        status = 'Invalid' if invalid == 'dmg' else 'Accepted'
        Path(os.environ['NOTARY_ARTIFACT']).write_text(artifact)
        Path(os.environ['NOTARY_STATE']).write_text(status)
        print(json.dumps({'id': 'test-submission', 'status': status}))
    elif args[:2] == ['notarytool', 'info']:
        status = 'In Progress' if os.environ.get('MOCK_NOTARY_TIMEOUT') else Path(os.environ['NOTARY_STATE']).read_text()
        progress = Path(os.environ['NOTARY_STATE'] + '.polled')
        if os.environ.get('MOCK_NOTARY_PENDING_ONCE') and not progress.exists():
            status = 'In Progress'
            progress.touch()
        print(json.dumps({'id': 'test-submission', 'status': status}))
    elif args[:2] == ['stapler', 'staple'] and args[-1].endswith('.app'):
        raise SystemExit('Only the distributed DMG is stapled')
    elif args[:2] == ['notarytool', 'log']:
        print(json.dumps({'status': 'Invalid', 'issues': [{'message': 'Fixture rejection'}]}))
elif tool == 'ditto':
    src, dest = Path(args[-2]), Path(args[-1])
    if '-c' in args:
        dest.write_bytes(b'fake-zip')
    else:
        shutil.copytree(src, dest)
elif tool == 'swift':
    source = sys.stdin.read()
    assert '.suitableForBookmarkFile' in source and 'workspace.setIcon' in source
    Path(args[-1]).write_bytes(b'fixture Finder alias with custom icon')
elif tool == 'chflags':
    assert args[0] == 'hidden'
    assert [Path(path).name for path in args[1:]] == ['.background', '.VolumeIcon.icns']
    assert all(Path(path).exists() for path in args[1:])
elif tool == 'SetFile':
    assert args[:2] in (['-a', 'V'], ['-a', 'C'])
    assert all(Path(path).exists() for path in args[2:])
elif tool == 'python3':
    if os.environ.get('MOCK_LAYOUT_FAILURE'):
        raise SystemExit('Fixture layout failure')
    mount = Path(args[1])
    assert (mount / '.background/background.png').is_file()
    (mount / '.DS_Store').write_bytes(b'fixture generated layout')
elif tool == 'hdiutil':
    volume = Path(os.environ['DMG_VOLUME'])
    mount_state = Path(os.environ['MOUNT_STATE'])
    if args[0] == 'create':
        assert args[args.index('-format') + 1] == 'UDRW'
        assert args[args.index('-volname') + 1] == 'Naiwa Pointer'
        assert args[args.index('-fs') + 1] == 'HFS+'
        staging = Path(args[args.index('-srcfolder') + 1])
        assert set(path.name for path in staging.iterdir()) == {
            'NaiwaPointer.app', 'Applications', '.background', '.VolumeIcon.icns',
        }
        assert (staging / 'Applications').read_bytes() == b'fixture Finder alias with custom icon'
        assert (staging / '.VolumeIcon.icns').read_bytes() == b'fixture app icon'
        shutil.copytree(staging, volume)
        Path(args[-1]).write_bytes(b'fake-writable-dmg')
    elif args[0] == 'attach':
        mount = Path(args[args.index('-mountpoint') + 1])
        assert not mount_state.exists()
        assert '-nobrowse' in args
        if '-readwrite' in args:
            assert '-noverify' in args
            assert Path(args[1]).read_bytes() == b'fake-writable-dmg'
        else:
            assert '-readonly' in args
            assert Path(args[1]).read_bytes() == b'fake-signed-dmg'
        shutil.copytree(volume, mount, dirs_exist_ok=True)
        mount_state.write_text(str(mount))
    elif args[0] == 'detach':
        mount = Path(args[1])
        assert mount_state.read_text() == str(mount)
        if os.environ.get('MOCK_BUSY_DMG') and '-force' not in args:
            raise SystemExit('Fixture mount is busy')
        if (mount / '.DS_Store').exists():
            shutil.copyfile(mount / '.DS_Store', volume / '.DS_Store')
        shutil.rmtree(mount)
        mount_state.unlink()
    elif args[0] == 'convert':
        assert not mount_state.exists()
        assert Path(args[1]).read_bytes() == b'fake-writable-dmg'
        assert (volume / '.DS_Store').read_bytes() == b'fixture generated layout'
        assert args[args.index('-format') + 1] == 'UDZO'
        assert args[args.index('-imagekey') + 1] == 'zlib-level=9'
        Path(args[args.index('-o') + 1]).write_bytes(b'fake-signed-dmg')
'''


class SigningTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        tools = self.root / 'bin'
        tools.mkdir()
        for tool in ('security', 'codesign', 'xcrun', 'ditto', 'hdiutil', 'spctl', 'swift', 'chflags', 'SetFile', 'python3'):
            path = tools / tool
            path.write_text(f'#!{sys.executable}\n' + textwrap.dedent(MOCK))
            path.chmod(0o755)
        app = self.root / 'NaiwaPointer.app'
        resources = app / 'Contents/Resources'
        resources.mkdir(parents=True)
        (resources / 'AppIcon.icns').write_bytes(b'fixture app icon')
        runner = self.root / 'runner'
        runner.mkdir()
        self.env = dict(
            os.environ, PATH=str(tools) + os.pathsep + os.environ['PATH'],
            RUNNER_TEMP=str(runner), APP_PATH=str(app), OUTPUT_DIR=str(self.root / 'out'),
            GITHUB_STEP_SUMMARY=str(self.root / 'summary.md'), GITHUB_OUTPUT=str(self.root / 'outputs.txt'),
            SOURCE_SHA='a' * 40, RELEASE_VERSION='1.0.0', BUILD_NUMBER='1',
            APPLE_CERTIFICATE_P12_BASE64=base64.b64encode(b'fake-private-key').decode(),
            APPLE_CERTIFICATE_PASSWORD='test-password-never-log',
            APPLE_API_PRIVATE_KEY='-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----\n',
            APPLE_TEAM_ID='ABCDEFGHIJ', APPLE_SIGNING_IDENTITY='a' * 40,
            APPLE_API_KEY_ID='1234567890', APPLE_API_ISSUER_ID='11111111-2222-3333-4444-555555555555',
            CALL_LOG=str(self.root / 'calls'), DMG_VOLUME=str(self.root / 'volume'),
            MOUNT_STATE=str(self.root / 'mount-state'),
            KEYCHAIN_REGISTRATION=str(self.root / 'keychain-registration'),
            NOTARY_STATE=str(self.root / 'notary-state'), NOTARY_ARTIFACT=str(self.root / 'notary-artifact'),
        )

    def run_signer(self):
        result = subprocess.run(['bash', str(ROOT / 'scripts/ci/sign.sh')], env=self.env, capture_output=True, text=True)
        remaining = list((self.root / 'runner').iterdir())
        self.assertTrue(all(path.name == 'notarization' for path in remaining),
                        'Temporary signing or DMG files survived cleanup')
        self.assertFalse((self.root / 'mount-state').exists(), 'A DMG mount survived cleanup')
        for directory in remaining:
            for receipt in directory.iterdir():
                self.assertEqual(receipt.suffix, '.json')
                self.assertNotIn(self.env['APPLE_API_PRIVATE_KEY'], receipt.read_text())
        self.assertNotIn(self.env['APPLE_CERTIFICATE_PASSWORD'], result.stdout + result.stderr)
        self.assertNotIn(self.env['APPLE_API_PRIVATE_KEY'], result.stdout + result.stderr)
        registration = self.root / 'keychain-registration'
        if registration.exists():
            self.assertEqual(json.loads(registration.read_text()), ['/tmp/fixture login.keychain-db'])
        return result

    def test_success_notarizes_only_final_dmg_and_cleans_keys(self):
        result = self.run_signer()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = (self.root / 'calls').read_text()
        self.assertEqual(calls.count('xcrun notarytool submit'), 1)
        self.assertEqual(calls.count('xcrun stapler staple'), 1)
        self.assertEqual(calls.count('xcrun stapler validate'), 1)
        self.assertTrue((self.root / 'notary-artifact').read_text().endswith('.dmg'))
        self.assertIn('hdiutil attach', calls)
        self.assertIn('hdiutil detach', calls)
        self.assertEqual([line for line in calls.splitlines() if line.startswith((
            'hdiutil ', 'chflags ', 'SetFile ', 'python3 dmg_layout', 'xcrun notarytool submit',
        ))], [
            'hdiutil create', 'hdiutil attach', 'chflags hidden', 'SetFile -a', 'SetFile -a',
            'python3 dmg_layout.py', 'hdiutil detach', 'hdiutil convert', 'xcrun notarytool submit',
            'hdiutil attach', 'hdiutil detach',
        ])
        self.assertIn('signature arm64\n', calls)
        self.assertIn('signature x86_64\n', calls)
        output = self.root / 'out'
        self.assertEqual({p.name for p in output.iterdir()},
                         {'NaiwaPointer-1.0.0-universal.dmg', 'release.json', 'SHA256SUMS.txt'})
        manifest = json.loads((output / 'release.json').read_text())
        self.assertEqual(manifest['team_id'], 'ABCDEFGHIJ')
        self.assertEqual(manifest['architecture'], 'universal')
        self.assertEqual(manifest['dmg_filename'], 'NaiwaPointer-1.0.0-universal.dmg')
        self.assertEqual(manifest['release_workflow_sha'], self.env['SOURCE_SHA'])
        self.assertEqual(manifest['dmg_notarization_id'], 'test-submission')
        self.assertNotIn('app_notarization_id', manifest)

    def test_signing_registers_keychain_and_restores_search_list(self):
        self.env['MOCK_REQUIRE_SEARCH_LIST'] = '1'
        result = self.run_signer()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(json.loads((self.root / 'keychain-registration').read_text()),
                         ['/tmp/fixture login.keychain-db'])

    def test_wrong_p12_certificate_is_reported_before_signing(self):
        self.env['MOCK_IDENTITY_MODE'] = 'missing-certificate'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('P12 does not contain APPLE_SIGNING_IDENTITY', result.stderr)
        self.assertNotIn('codesign', (self.root / 'calls').read_text())

    def test_p12_without_private_key_is_reported_before_signing(self):
        self.env['MOCK_IDENTITY_MODE'] = 'missing-key'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('no matching private key', result.stderr)
        self.assertNotIn('codesign', (self.root / 'calls').read_text())

    def test_untrusted_identity_is_reported_separately(self):
        self.env['MOCK_IDENTITY_MODE'] = 'untrusted'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('signing identity is not valid', result.stderr)
        self.assertNotIn('codesign', (self.root / 'calls').read_text())

    def test_key_access_error_reports_stage_without_secret(self):
        self.env['MOCK_FAIL_KEY_ACCESS'] = '1'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Configuring private key access for codesign', result.stdout)
        self.assertNotIn('==> Signing application', result.stdout)

    def test_bundled_intermediate_matches_apple_public_certificate(self):
        pem = (ROOT / 'certificates/developer-id-g2.pem').read_text()
        der = ssl.PEM_cert_to_DER_cert(pem)
        self.assertEqual(hashlib.sha256(der).hexdigest(),
                         'f16cd3c54c7f83cea4bf1a3e6a0819c8aaa8e4a1528fd144715f350643d2df3a')

    def test_wrong_team_stops_before_notarization(self):
        self.env['MOCK_TEAM'] = 'WRONGTEAM1'
        self.assertNotEqual(self.run_signer().returncode, 0)
        self.assertNotIn('xcrun notarytool', (self.root / 'calls').read_text())
        self.assertFalse((self.root / 'out').exists())

    def test_wrong_team_in_intel_slice_stops_before_notarization(self):
        self.env['MOCK_BAD_ARCH'] = 'x86_64'
        self.assertNotEqual(self.run_signer().returncode, 0)
        calls = (self.root / 'calls').read_text()
        self.assertIn('signature arm64\n', calls)
        self.assertIn('signature x86_64\n', calls)
        self.assertNotIn('xcrun notarytool', calls)

    def test_rejected_dmg_retains_diagnostic_without_release_manifest(self):
        self.env['MOCK_NOTARY_FAILURE'] = 'dmg'
        self.assertNotEqual(self.run_signer().returncode, 0)
        self.assertEqual((self.root / 'calls').read_text().count('hdiutil attach\n'), 1)
        receipt = json.loads((self.root / 'runner/notarization/dmg-notary.json').read_text())
        self.assertEqual(receipt['status'], 'Invalid')
        self.assertEqual(receipt['id'], 'test-submission')
        diagnostic = json.loads((self.root / 'runner/notarization/dmg-notary-log.json').read_text())
        self.assertEqual(diagnostic['issues'][0]['message'], 'Fixture rejection')
        self.assertFalse((self.root / 'out/release.json').exists())

    def test_notary_timeout_preserves_submission_id_without_json_traceback(self):
        self.env.update(MOCK_NOTARY_TIMEOUT='1', NOTARY_TIMEOUT_SECONDS='0.05', NOTARY_POLL_SECONDS='0.01')
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('test-submission', result.stdout + result.stderr)
        self.assertIn('In Progress', result.stdout + result.stderr)
        self.assertNotIn('JSONDecodeError', result.stdout + result.stderr)
        self.assertNotIn('Traceback', result.stdout + result.stderr)
        self.assertEqual((self.root / 'calls').read_text().count('hdiutil attach\n'), 1)
        receipt = json.loads((self.root / 'runner/notarization/dmg-notary.json').read_text())
        self.assertEqual(receipt['status'], 'In Progress')
        self.assertEqual(receipt['id'], 'test-submission')

    def test_layout_failure_detaches_and_stops_before_conversion_or_notarization(self):
        self.env['MOCK_LAYOUT_FAILURE'] = '1'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Fixture layout failure', result.stderr)
        calls = (self.root / 'calls').read_text()
        self.assertIn('python3 dmg_layout.py\nhdiutil detach\n', calls)
        self.assertNotIn('hdiutil convert', calls)
        self.assertNotIn('xcrun notarytool', calls)

    def test_busy_read_write_mount_is_forcibly_detached_on_failure(self):
        self.env['MOCK_BUSY_DMG'] = '1'
        self.assertNotEqual(self.run_signer().returncode, 0)
        calls = (self.root / 'calls').read_text()
        self.assertIn('hdiutil detach -force\n', calls)
        self.assertNotIn('hdiutil convert', calls)

    def test_notary_polling_continues_to_acceptance(self):
        self.env.update(MOCK_NOTARY_PENDING_ONCE='1', NOTARY_POLL_SECONDS='0.01')
        result = self.run_signer()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('In Progress', result.stdout)
        self.assertIn('Accepted', result.stdout)
        receipt = json.loads((self.root / 'runner/notarization/dmg-notary.json').read_text())
        self.assertEqual(receipt['status'], 'Accepted')

    def test_notary_empty_output_reports_error_without_traceback(self):
        self.env['MOCK_NOTARY_EMPTY'] = '1'
        result = self.run_signer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('returned no valid JSON', result.stderr)
        self.assertNotIn('Traceback', result.stderr)
        self.assertEqual((self.root / 'calls').read_text().count('hdiutil attach\n'), 1)

    def test_rejected_dmg_never_writes_release_manifest(self):
        self.env['MOCK_NOTARY_FAILURE'] = 'dmg'
        self.assertNotEqual(self.run_signer().returncode, 0)
        self.assertFalse((self.root / 'out/release.json').exists())
        self.assertEqual((self.root / 'calls').read_text().count('hdiutil attach\n'), 1)


if __name__ == '__main__':
    unittest.main()
