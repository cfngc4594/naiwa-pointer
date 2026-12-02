import contextlib
import importlib
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, patch
from urllib.error import HTTPError

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/ci'))
resolve = importlib.import_module('resolve_latest')
sys.path.pop(0)


class ResolveLatestTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / 'source'
        self.source.mkdir()

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.source), *args], text=True, stderr=subprocess.PIPE).strip()

    def repository(self, version='1.2.3', extra=''):
        self.git('init', '-q', '-b', 'main')
        scripts = self.source / 'scripts'
        scripts.mkdir()
        self.script = scripts / 'build_app.sh'
        self.script.write_text(
            '#!/bin/sh\ntouch "{}"\n<key>CFBundleShortVersionString</key>\n<string>{}</string>\n{}'.format(
                self.root / 'must-not-execute', version, extra))
        self.git('add', 'scripts/build_app.sh')
        self.git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', 'commit', '-qm', 'fixture')
        sha = self.git('rev-parse', 'HEAD')
        self.git('update-ref', 'refs/remotes/origin/main', sha)
        return sha

    def test_reads_source_sha_without_running_shell(self):
        sha = self.repository()
        self.assertEqual(resolve.resolve_source(self.source), sha)
        self.assertFalse((self.root / 'must-not-execute').exists())

    def test_source_sha_is_fixed_even_if_working_tree_changes(self):
        sha = self.repository()
        self.script.write_text('<key>CFBundleShortVersionString</key><string>9.9.9</string>')
        self.assertEqual(resolve.resolve_source(self.source), sha)

    def test_keeps_fixed_commit_when_main_advances(self):
        sha = self.repository()
        self.script.write_text('<key>CFBundleShortVersionString</key><string>2.0.0</string>')
        self.git('add', 'scripts/build_app.sh')
        self.git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', 'commit', '-qm', 'next version')
        self.git('update-ref', 'refs/remotes/origin/main', self.git('rev-parse', 'HEAD'))
        self.git('checkout', '--detach', sha)
        self.assertEqual(resolve.resolve_source(self.source), sha)

    def test_resolves_commit_without_remote_tracking_history(self):
        sha = self.repository()
        self.git('update-ref', '-d', 'refs/remotes/origin/main')
        self.assertEqual(resolve.resolve_source(self.source), sha)

    def test_cli_rejects_checkout_different_from_workflow_commit(self):
        sha = self.repository()
        argv = ['resolve_latest.py', '--source-dir', str(self.source)]
        with patch.object(sys, 'argv', argv), patch.dict(os.environ, SOURCE_SHA='0' * 40, GITHUB_REPOSITORY='owner/repo',
                           GITHUB_EVENT_NAME='workflow_dispatch', GITHUB_REF='refs/heads/main', REQUESTED_VERSION='1.2.3'), \
                patch.object(resolve, 'github_exists') as lookup, \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                resolve.main()
        self.assertNotEqual(sha, '0' * 40)
        lookup.assert_not_called()

    def test_tag_version_is_independent_of_manual_input(self):
        self.assertEqual(resolve.resolve_version('push', 'refs/tags/v2.4.6', '9.9.9'), '2.4.6')

    def test_manual_version_has_no_v_prefix(self):
        self.assertEqual(resolve.resolve_version('workflow_dispatch', 'refs/heads/main', '1.2.3'), '1.2.3')
        for version in ('', 'v1.2.3', '01.2.3', '1.2.3-rc.1', '$(id)'):
            with self.subTest(version=version), self.assertRaises(ValueError):
                resolve.resolve_version('workflow_dispatch', 'refs/heads/main', version)

    def test_unsupported_tag_formats_are_rejected(self):
        for ref in ('refs/heads/main', 'refs/tags/1.2.3', 'refs/tags/v1.2.3-rc.1', 'refs/tags/v$(id)'):
            with self.subTest(ref=ref), self.assertRaises(ValueError):
                resolve.resolve_version('push', ref)

    def test_existing_release_stops_without_increment(self):
        with patch.object(resolve, 'github_exists', return_value=True) as lookup:
            with self.assertRaisesRegex(ValueError, 'v1.2.3 already exists'):
                resolve.ensure_unpublished('owner/repo', '1.2.3')
        lookup.assert_called_once_with('repos/owner/repo/releases/tags/v1.2.3')

    def test_existing_tag_without_release_also_stops(self):
        with patch.object(resolve, 'github_exists', side_effect=[False, True]):
            with self.assertRaisesRegex(ValueError, 'already exists'):
                resolve.ensure_unpublished('owner/repo', '1.2.3')

    def test_new_version_checks_release_and_tag(self):
        with patch.object(resolve, 'github_exists', return_value=False) as lookup:
            resolve.ensure_unpublished('owner/repo', '1.2.3')
        self.assertEqual(lookup.call_count, 2)

    def test_only_404_is_treated_as_missing(self):
        for code in (401, 403, 429, 500):
            error = HTTPError('https://api.github.com/test', code, 'failure', {}, None)
            with self.subTest(code=code), patch.object(resolve, 'urlopen', side_effect=error):
                with self.assertRaisesRegex(ValueError, 'refusing to continue'):
                    resolve.github_exists('repos/owner/repo/releases/tags/v1.2.3')
        error = HTTPError('https://api.github.com/test', 404, 'missing', {}, None)
        with patch.object(resolve, 'urlopen', side_effect=error):
            self.assertFalse(resolve.github_exists('repos/owner/repo/releases/tags/v1.2.3'))

    def test_successful_lookup_uses_token_without_logging_it(self):
        with patch.dict(os.environ, GH_TOKEN='test-token'), patch.object(resolve, 'urlopen', return_value=MagicMock()) as lookup:
            self.assertTrue(resolve.github_exists('repos/owner/repo/releases/tags/v1.2.3'))
        self.assertEqual(lookup.call_args.args[0].get_header('Authorization'), 'Bearer test-token')

    def test_duplicate_version_emits_no_outputs_for_downstream_jobs(self):
        sha = self.repository()
        output = self.root / 'outputs'
        output.touch()
        argv = ['resolve_latest.py', '--source-dir', str(self.source)]
        with patch.object(sys, 'argv', argv), patch.dict(os.environ, GITHUB_OUTPUT=str(output), SOURCE_SHA=sha, GITHUB_REPOSITORY='owner/repo',
                           GITHUB_EVENT_NAME='workflow_dispatch', GITHUB_REF='refs/heads/main', REQUESTED_VERSION='1.2.3'), \
                patch.object(resolve, 'github_exists', return_value=True), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                resolve.main()
        self.assertEqual(output.read_text(), '')


if __name__ == '__main__':
    unittest.main()
