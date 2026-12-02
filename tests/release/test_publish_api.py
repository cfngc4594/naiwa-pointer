"""Check HTTP status handling and published/draft release discovery."""

import importlib.util
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('publish_api', ROOT / 'scripts/ci/publish_release.py')
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)


class PublishAPITests(unittest.TestCase):
    def response(self, status, data):
        return subprocess.CompletedProcess([], int(status >= 400),
                                           f'HTTP/2.0 {status} Response\nContent-Type: application/json\n\n' + json.dumps(data), '')

    def test_only_explicit_404_can_mean_missing(self):
        for status in (401, 403, 429, 500, 503):
            with self.subTest(status=status), patch.object(publisher.subprocess, 'run', return_value=self.response(status, {})):
                with self.assertRaisesRegex(SystemExit, str(status)):
                    publisher.api('owner/repo', 'releases/tags/v1.0.0', missing_ok=True)
        with patch.object(publisher.subprocess, 'run', return_value=self.response(404, {})):
            self.assertIsNone(publisher.api('owner/repo', 'releases/tags/v1.0.0', missing_ok=True))
            with self.assertRaisesRegex(SystemExit, '404'):
                publisher.api('owner/repo', 'releases/tags/v1.0.0')

    def test_missing_http_status_is_an_error_not_missing_release(self):
        with patch.object(publisher.subprocess, 'run', return_value=subprocess.CompletedProcess([], 1, '', 'connection failed')):
            with self.assertRaisesRegex(SystemExit, 'no HTTP status'):
                publisher.api('owner/repo', 'releases/tags/v1.0.0', missing_ok=True)

    def test_read_success_and_atomic_tag_creation_payload(self):
        with patch.object(publisher.subprocess, 'run', return_value=self.response(201, {'created': True})) as request:
            data = {'ref': 'refs/tags/v1.0.0', 'sha': 'a' * 40}
            self.assertEqual(publisher.api('owner/repo', 'git/refs', method='POST', body=data), {'created': True})
            self.assertEqual(json.loads(request.call_args.kwargs['input']), data)
            self.assertIn('--include', request.call_args.args[0])

    def test_api_timeout_does_not_trigger_write_retry(self):
        with patch.object(publisher.subprocess, 'run', side_effect=subprocess.TimeoutExpired(['gh'], 60)) as request:
            with self.assertRaisesRegex(SystemExit, 'no automatic write retry'):
                publisher.api('owner/repo', 'git/refs', method='POST', body={})
            self.assertEqual(request.call_count, 1)

    def test_lookup_finds_draft_with_pending_tag_on_later_page(self):
        draft = {'tag_name': 'v1.0.0', 'draft': True, 'body': 'owned draft', 'target_commitish': 'a' * 40, 'assets': []}
        with patch.object(publisher, 'api', side_effect=[None, [{'tag_name': 'other'}] * 100, [draft]]) as request:
            self.assertEqual(publisher.lookup_release('owner/repo', 'v1.0.0')['body'], 'owned draft')
            self.assertEqual(request.call_args.args[1], 'releases?per_page=100&page=2')

    def test_lookup_stops_on_permission_error_without_draft_fallback(self):
        with patch.object(publisher, 'api', side_effect=SystemExit('HTTP 403')) as request:
            with self.assertRaisesRegex(SystemExit, '403'):
                publisher.lookup_release('owner/repo', 'v1.0.0')
            self.assertEqual(request.call_count, 1)


if __name__ == '__main__':
    unittest.main()
