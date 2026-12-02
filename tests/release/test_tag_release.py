"""Exercise release triggers using real Git commits and both Git tag formats."""

import contextlib
import importlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts/ci'))
resolver = importlib.import_module('resolve_latest')
sys.path.pop(0)


class TagReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / 'source'
        self.source.mkdir()
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.name', 'Test')
        self.git('config', 'user.email', 'test@example.invalid')
        (self.source / 'scripts').mkdir()
        self.script = self.source / 'scripts/build_app.sh'
        self.script.write_text('# Version is supplied by the release event, not stored here.\n')
        self.git('add', '.')
        self.git('commit', '-qm', 'fixture')
        self.sha = self.git('rev-parse', 'HEAD')
        self.tag = 'v1.2.3'
        self.event_file = self.root / 'event.json'
        self.output = self.root / 'outputs.txt'
        self.environment = dict(
            SOURCE_SHA=self.sha, GITHUB_REPOSITORY='owner/repo', GITHUB_EVENT_NAME='push',
            GITHUB_REF='refs/tags/' + self.tag, GITHUB_EVENT_PATH=str(self.event_file),
            GITHUB_OUTPUT=str(self.output), GITHUB_STEP_SUMMARY=str(self.root / 'summary.md'), REQUESTED_VERSION='1.2.3')
        self.payload = dict(ref=self.environment['GITHUB_REF'], created=True, deleted=False)
        self.published = False
        self.api_calls = []

    def git(self, *arguments):
        return subprocess.check_output(['git', '-C', str(self.source), *arguments], text=True,
                                       stderr=subprocess.PIPE).strip()

    def create_tag(self, annotated=False):
        self.git('tag', *(['-a', self.tag, '-m', 'release'] if annotated else [self.tag]))
        self.git('checkout', '--detach', self.tag)
        self.environment['SOURCE_SHA'] = self.git('rev-parse', self.tag)

    def api(self, repository, endpoint, **options):
        self.api_calls.append(endpoint)
        self.assertEqual(repository, 'owner/repo')
        self.assertEqual(options.get('method', 'GET'), 'GET', 'Preparation must not create or update refs')
        if endpoint.startswith('compare/'):
            sha = self.git('rev-parse', 'HEAD')
            main = self.git('rev-parse', 'main')
            base = self.git('merge-base', sha, main)
            status = 'identical' if sha == main else 'ahead' if base == sha else 'behind' if base == main else 'diverged'
            return dict(status=status, merge_base_commit={'sha': base})
        if endpoint.startswith('git/ref/tags/'):
            sha = self.git('rev-parse', endpoint.removeprefix('git/ref/tags/'))
            return {'object': {'type': self.git('cat-file', '-t', sha), 'sha': sha}}
        if endpoint.startswith('git/tags/'):
            sha = self.git('rev-parse', endpoint.removeprefix('git/tags/') + '^{}')
            return {'object': {'type': 'commit', 'sha': sha}}
        raise AssertionError(endpoint)

    def run_resolver(self):
        self.event_file.write_text(json.dumps(self.payload))
        argv = ['resolve_latest.py', '--source-dir', str(self.source)]
        with patch.dict(os.environ, self.environment), patch.object(sys, 'argv', argv), \
                patch.object(resolver.github, 'api', side_effect=self.api), \
                patch.object(resolver, 'github_exists', return_value=self.published), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            resolver.main()

    def assert_no_outputs(self):
        self.assertFalse(self.output.exists())

    def test_lightweight_tag_is_accepted_without_rejecting_its_existing_ref(self):
        self.create_tag()
        self.run_resolver()
        self.assertEqual(self.output.read_text(), f'source_sha={self.sha}\nversion=1.2.3\n')

    def test_annotated_tag_object_is_normalized_to_the_source_commit(self):
        self.create_tag(annotated=True)
        self.assertNotEqual(self.environment['SOURCE_SHA'], self.sha)
        self.run_resolver()
        self.assertIn('source_sha=' + self.sha, self.output.read_text())

    def test_annotated_tag_resolves_in_a_depth_one_checkout(self):
        self.create_tag(annotated=True)
        clone = self.root / 'shallow'
        remote = self.source.as_uri()
        clone.mkdir()
        subprocess.run(['git', '-C', str(clone), 'init', '-q'], check=True, capture_output=True)
        self.source = clone
        self.git('fetch', '--quiet', '--no-tags', '--depth', '1', remote, self.environment['SOURCE_SHA'])
        self.git('checkout', '--detach', 'FETCH_HEAD')
        self.assertTrue((clone / '.git/shallow').is_file())
        self.assertEqual(resolver.resolve_source(clone), self.sha)
        event_commit = self.git('rev-parse', self.environment['SOURCE_SHA'] + '^{commit}')
        self.assertEqual(event_commit, self.sha)

    def test_tag_commit_remains_valid_after_main_advances(self):
        self.create_tag()
        self.git('checkout', 'main')
        (self.source / 'next.txt').write_text('next commit')
        self.git('add', '.')
        self.git('commit', '-qm', 'next')
        self.git('checkout', '--detach', self.tag)
        self.run_resolver()

    def test_unmerged_tag_commit_is_rejected(self):
        self.git('checkout', '-b', 'feature')
        (self.source / 'feature.txt').write_text('unmerged')
        self.git('add', '.')
        self.git('commit', '-qm', 'feature')
        self.create_tag()
        with self.assertRaises(SystemExit):
            self.run_resolver()
        self.assert_no_outputs()

    def test_tag_is_the_only_version_source(self):
        self.tag = 'v2.4.6'
        self.environment['GITHUB_REF'] = 'refs/tags/' + self.tag
        self.environment['REQUESTED_VERSION'] = '9.9.9'
        self.payload['ref'] = self.environment['GITHUB_REF']
        self.create_tag()
        self.run_resolver()
        self.assertIn('version=2.4.6', self.output.read_text())

    def test_invalid_or_prerelease_tag_is_rejected(self):
        self.tag = 'v1.2.3-rc.1'
        self.environment['GITHUB_REF'] = 'refs/tags/' + self.tag
        self.payload['ref'] = self.environment['GITHUB_REF']
        self.create_tag()
        with self.assertRaises(SystemExit):
            self.run_resolver()
        self.assertEqual(self.api_calls, [])
        self.assert_no_outputs()

    def test_manual_version_is_required(self):
        self.environment.update(GITHUB_EVENT_NAME='workflow_dispatch', GITHUB_REF='refs/heads/main', REQUESTED_VERSION='')
        with self.assertRaises(SystemExit):
            self.run_resolver()
        self.assert_no_outputs()

    def test_existing_release_is_rejected(self):
        self.create_tag()
        self.published = True
        with self.assertRaises(SystemExit):
            self.run_resolver()
        self.assert_no_outputs()

    def test_tag_update_or_deletion_is_not_a_new_release(self):
        self.create_tag()
        for values in (dict(created=False, deleted=False), dict(created=False, deleted=True)):
            with self.subTest(values=values):
                self.payload.update(values)
                with self.assertRaises(SystemExit):
                    self.run_resolver()
                self.assert_no_outputs()
        self.assertEqual(self.api_calls, [])

    def test_moved_tag_is_rejected_against_the_fixed_event_commit(self):
        self.create_tag()
        self.git('checkout', 'main')
        (self.source / 'next.txt').write_text('new commit')
        self.git('add', '.')
        self.git('commit', '-qm', 'next')
        self.git('tag', '-f', self.tag)
        self.git('checkout', '--detach', self.sha)
        with self.assertRaises(SystemExit):
            self.run_resolver()
        self.assert_no_outputs()

    def test_manual_main_entry_remains_available(self):
        self.environment.update(GITHUB_EVENT_NAME='workflow_dispatch', GITHUB_REF='refs/heads/main', REQUESTED_VERSION='3.2.1')
        self.run_resolver()
        self.assertIn('version=3.2.1', self.output.read_text())
        self.assertEqual(self.api_calls, [])

    def test_manual_tag_or_feature_branch_is_rejected(self):
        self.environment['GITHUB_EVENT_NAME'] = 'workflow_dispatch'
        for ref in ('refs/tags/v1.2.3', 'refs/heads/feature'):
            with self.subTest(ref=ref):
                self.environment['GITHUB_REF'] = ref
                with self.assertRaises(SystemExit):
                    self.run_resolver()
                self.assert_no_outputs()


if __name__ == '__main__':
    unittest.main()
