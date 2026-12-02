"""Retry read-only failures without submitting the same artifact twice."""

import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('notarize', ROOT / 'scripts/ci/notarize.py')
notary = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notary)


class NotaryRetryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.args = SimpleNamespace(artifact='fixture.dmg', receipt=self.root / 'receipt.json', key='fixture.p8',
                                    key_id='key-id', issuer='issuer-id', timeout=1, poll_interval=0.01)
        self.commands = []
        self.failures = []
        self.status = 'Accepted'
        self.submit_error = None
        self.log_error = False

    def request(self, arguments, **_):
        command = arguments[2]
        self.commands.append(command)
        if command == 'submit':
            if self.submit_error:
                raise self.submit_error
            return subprocess.CompletedProcess(arguments, 0, json.dumps({'id': 'submission-id'}), '')
        if command == 'info':
            if self.failures:
                failure = self.failures.pop(0)
                if isinstance(failure, Exception):
                    raise failure
                return subprocess.CompletedProcess(arguments, 1, '', f'Error: HTTP status code: {failure}')
            return subprocess.CompletedProcess(arguments, 0, json.dumps({'id': 'submission-id', 'status': self.status}), '')
        if command == 'log':
            if self.log_error:
                return subprocess.CompletedProcess(arguments, 1, '', 'HTTP 503')
            return subprocess.CompletedProcess(arguments, 0, json.dumps({'issues': []}), '')
        raise AssertionError(command)

    def run_notary(self):
        with patch.object(notary.subprocess, 'run', side_effect=self.request), patch.object(notary.time, 'sleep'), \
                patch.dict(os.environ, GITHUB_STEP_SUMMARY=str(self.root / 'summary.md')), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            notary.run(self.args)

    def test_temporary_info_failure_recovers_without_resubmission(self):
        self.failures = [503, 429]
        self.run_notary()
        self.assertEqual(self.commands, ['submit', 'info', 'info', 'info'])
        self.assertEqual(json.loads(self.args.receipt.read_text())['status'], 'Accepted')

    def test_read_request_timeout_is_retried(self):
        self.failures = [subprocess.TimeoutExpired(['notarytool', 'info'], 60)]
        self.run_notary()
        self.assertEqual(self.commands, ['submit', 'info', 'info'])

    def test_auth_failure_is_not_retried(self):
        self.failures = [401]
        with self.assertRaisesRegex(SystemExit, '401'):
            self.run_notary()
        self.assertEqual(self.commands, ['submit', 'info'])

    def test_persistent_failure_stops_after_three_reads_and_keeps_id(self):
        self.failures = [503] * 4
        with self.assertRaisesRegex(SystemExit, '503'):
            self.run_notary()
        self.assertEqual(self.commands, ['submit', 'info', 'info', 'info'])
        self.assertEqual(json.loads(self.args.receipt.read_text())['id'], 'submission-id')

    def test_submit_timeout_is_never_automatically_retried(self):
        self.submit_error = subprocess.TimeoutExpired(['notarytool', 'submit'], 300)
        with self.assertRaisesRegex(SystemExit, 'submission was not retried'):
            self.run_notary()
        self.assertEqual(self.commands, ['submit'])

    def test_log_failure_does_not_hide_invalid_status(self):
        self.status, self.log_error = 'Invalid', True
        with self.assertRaisesRegex(SystemExit, 'Notarization Invalid: submission-id'):
            self.run_notary()
        self.assertEqual(self.commands, ['submit', 'info', 'log', 'log', 'log'])
        self.assertEqual(json.loads(self.args.receipt.read_text())['status'], 'Invalid')


if __name__ == '__main__':
    unittest.main()
