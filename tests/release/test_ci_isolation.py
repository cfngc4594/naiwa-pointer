"""Mocked release operations must not write to the enclosing CI step's files."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class CIIsolationTests(unittest.TestCase):
    def test_mock_operations_preserve_enclosing_github_summary_and_outputs(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            summary = root / 'summary.md'
            output = root / 'outputs.txt'
            summary.write_text('Enclosing CI summary\n')
            output.write_text('enclosing_output=unchanged\n')
            environment = dict(os.environ, GITHUB_STEP_SUMMARY=str(summary), GITHUB_OUTPUT=str(output))
            result = subprocess.run(
                [sys.executable, '-m', 'unittest',
                 'test_signing.SigningTests.test_success_notarizes_only_final_dmg_and_cleans_keys',
                 'test_release.ReleaseTests.test_publish_uses_draft_upload_then_publish',
                 'test_publish_retry.PublishRetryTests.test_partial_draft_uploads_only_missing_assets_without_resigning'],
                cwd=Path(__file__).resolve().parent, env=environment,
                text=True, capture_output=True, timeout=60,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(summary.read_text(), 'Enclosing CI summary\n')
            self.assertEqual(output.read_text(), 'enclosing_output=unchanged\n')


if __name__ == '__main__':
    unittest.main()
