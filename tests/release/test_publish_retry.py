"""Keep publication retries scoped to the same run and identical artifacts."""

import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('publish_release', ROOT / 'scripts/ci/publish_release.py')
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)


class PublishRetryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.files = {'NaiwaPointer-1.0.0-universal.dmg': b'dmg', 'SHA256SUMS.txt': b'checksum', 'release.json': b'metadata'}
        for name, data in self.files.items():
            (self.root / name).write_bytes(data)
        self.environment = dict(OUTPUT_DIR=str(self.root), GITHUB_REPOSITORY='massbug/naiwa-pointer',
                                SOURCE_SHA='a' * 40, RELEASE_VERSION='1.0.0', GITHUB_RUN_ID='42',
                                GITHUB_STEP_SUMMARY=str(self.root / 'summary.md'), GITHUB_OUTPUT=str(self.root / 'outputs.txt'))
        self.release = dict(body='<!-- naiwarelease:massbug/naiwa-pointer:42:' + 'a' * 40 + ' -->',
                            isDraft=True, targetCommitish='a' * 40, assets=[])
        self.calls = []
        self.corrupt = False
        self.api_calls = []
        self.tag_sha = 'a' * 40
        self.latest = None
        self.lookup_error = False
        self.tag_objects = {}
        self.tag_reference = None
        self.change_tag_after_upload = False

    def gh(self, *arguments):
        self.calls.append(arguments)
        if arguments[:2] == ('release', 'upload') and self.change_tag_after_upload:
            self.tag_sha = 'b' * 40
        if arguments[:2] == ('release', 'download'):
            name = arguments[arguments.index('--pattern') + 1]
            directory = Path(arguments[arguments.index('--dir') + 1])
            (directory / name).write_bytes(b'changed' if self.corrupt else self.files[name])
        return ''

    def api(self, repository, endpoint, **kwargs):
        self.api_calls.append((endpoint, kwargs))
        if endpoint.startswith('releases/tags/'):
            if self.lookup_error:
                raise SystemExit('GitHub API failed (HTTP 403)')
            return dict(self.release, draft=self.release['isDraft'],
                        target_commitish=self.release['targetCommitish']) if self.release else None
        if endpoint.startswith('releases?'):
            return []
        if endpoint.startswith('git/ref/tags/'):
            return self.tag_reference or ({'object': {'type': 'commit', 'sha': self.tag_sha}} if self.tag_sha else None)
        if endpoint == 'git/refs':
            self.tag_sha = kwargs['body']['sha']
            return {'object': {'type': 'commit', 'sha': self.tag_sha}}
        if endpoint.startswith('git/tags/'):
            return self.tag_objects[endpoint.split('/')[-1]]
        if endpoint == 'releases/latest':
            return self.latest
        raise AssertionError(endpoint)

    def run_publisher(self):
        with patch.dict(os.environ, self.environment), \
                patch.object(publisher.subprocess, 'run', side_effect=AssertionError('Unexpected real CLI request')), \
                patch.object(publisher, 'api', side_effect=self.api), \
                patch.object(publisher, 'gh', side_effect=self.gh):
            publisher.publish()

    def test_rejects_tag_mismatch_before_any_upload(self):
        self.tag_sha = 'b' * 40
        with self.assertRaisesRegex(SystemExit, 'tag.*match'):
            self.run_publisher()
        self.assertEqual(self.calls, [])

    def test_older_version_never_overrides_latest(self):
        self.latest = {'tag_name': 'v2.0.0'}
        self.run_publisher()
        self.assertIn('--latest=false', self.calls[-1])

    def test_lookup_permission_error_never_creates_release(self):
        self.lookup_error = True
        with self.assertRaisesRegex(SystemExit, '403'):
            self.run_publisher()
        self.assertEqual(self.calls, [])

    def test_tag_change_during_upload_prevents_publication(self):
        self.change_tag_after_upload = True
        with self.assertRaisesRegex(SystemExit, 'tag.*match'):
            self.run_publisher()
        self.assertFalse(any(call[:2] == ('release', 'edit') for call in self.calls))

    def test_missing_tag_is_created_at_the_exact_source_commit(self):
        self.tag_sha = None
        self.run_publisher()
        writes = [options for endpoint, options in self.api_calls if endpoint == 'git/refs']
        self.assertEqual(writes, [{'method': 'POST', 'body': {'ref': 'refs/tags/v1.0.0', 'sha': 'a' * 40}}])

    def test_annotated_tag_is_resolved_to_its_commit(self):
        self.tag_reference = {'object': {'type': 'tag', 'sha': 'c' * 40}}
        self.tag_objects['c' * 40] = {'object': {'type': 'commit', 'sha': 'a' * 40}}
        self.run_publisher()
        self.assertEqual(self.calls[-1][:2], ('release', 'edit'))

    def test_unrecognized_latest_version_is_not_overridden(self):
        self.latest = {'tag_name': 'release-2026'}
        self.run_publisher()
        self.assertIn('--latest=false', self.calls[-1])

    def test_newer_version_can_become_latest(self):
        self.latest = {'tag_name': 'v0.9.9'}
        self.run_publisher()
        self.assertIn('--latest=true', self.calls[-1])

    def test_partial_draft_uploads_only_missing_assets_without_resigning(self):
        self.release['assets'] = [{'name': 'NaiwaPointer-1.0.0-universal.dmg'}]
        self.run_publisher()
        uploads = [call[-1] for call in self.calls if call[:2] == ('release', 'upload')]
        self.assertEqual([Path(path).name for path in uploads], ['SHA256SUMS.txt', 'release.json'])
        self.assertEqual(self.calls[-1][:2], ('release', 'edit'))

    def test_successful_publication_retry_verifies_assets_without_writing(self):
        self.release.update(isDraft=False, assets=[{'name': name} for name in self.files])
        self.run_publisher()
        self.assertTrue(all(call[:2] == ('release', 'download') for call in self.calls))

    def test_other_runs_draft_is_not_modified(self):
        self.release['body'] = self.release['body'].replace(':42:', ':41:')
        with self.assertRaisesRegex(SystemExit, 'does not belong'):
            self.run_publisher()
        self.assertEqual(self.calls, [])

    def test_different_source_commit_is_not_modified(self):
        self.release['targetCommitish'] = 'b' * 40
        with self.assertRaisesRegex(SystemExit, 'does not belong'):
            self.run_publisher()
        self.assertEqual(self.calls, [])

    def test_existing_changed_asset_is_not_overwritten(self):
        self.release['assets'] = [{'name': 'NaiwaPointer-1.0.0-universal.dmg'}]
        self.corrupt = True
        with self.assertRaisesRegex(SystemExit, 'refusing to overwrite'):
            self.run_publisher()
        self.assertEqual(len(self.calls), 1)
        self.assertEqual(self.calls[0][:2], ('release', 'download'))

    def test_incomplete_public_release_is_not_modified(self):
        self.release['isDraft'] = False
        with self.assertRaisesRegex(SystemExit, 'incomplete'):
            self.run_publisher()
        self.assertEqual(self.calls, [])


if __name__ == '__main__':
    unittest.main()
