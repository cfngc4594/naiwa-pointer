"""Submit once, report progress, and retain public notarization diagnostics."""

import argparse
import json
import os
import re
import sys
from pathlib import Path
import subprocess
import time


def positive_seconds(value):
    result = float(value)
    if not 0 < result <= 86400:
        raise argparse.ArgumentTypeError('Expected seconds between 0 and 86400')
    return result


def run(args):
    credentials = ['--key', args.key, '--key-id', args.key_id, '--issuer', args.issuer]

    def request(command, *arguments):
        attempts = 1 if command == 'submit' else 3
        for attempt in range(attempts):
            try:
                result = subprocess.run(
                    ['xcrun', 'notarytool', command, *arguments, *credentials, '--output-format', 'json'],
                    capture_output=True, text=True, timeout=300 if command == 'submit' else 60,
                )
            except subprocess.TimeoutExpired:
                error = f'notarytool {command} request timed out'
                retryable = True
            else:
                try:
                    response = json.loads(result.stdout)
                    if not isinstance(response, dict):
                        response = None
                except ValueError:
                    response = None
                if result.returncode == 0 and response is not None:
                    return response
                diagnostic = result.stdout + '\n' + result.stderr
                status = re.search(r'\bHTTP(?:\s+status)?(?:\s+code)?\s*:?\s*([45]\d{2})\b',
                                   diagnostic, re.IGNORECASE)
                http_status = int(status.group(1)) if status else None
                if http_status is not None:
                    error = f'notarytool {command} failed (HTTP {http_status})'
                elif response is not None:
                    error = f'notarytool {command} failed: {response.get("message", "request failed")}'
                else:
                    error = f'notarytool {command} returned no valid JSON (exit {result.returncode})'
                network_failure = any(word in diagnostic.lower() for word in (
                    'timed out', 'timeout', 'network', 'connection', 'temporarily', 'offline', 'could not resolve'))
                retryable = (http_status in (408, 429, 500, 502, 503, 504) if http_status else
                             network_failure or result.returncode == 0)
            if attempt + 1 < attempts and retryable:
                print(f'{error}; retrying read request ({attempt + 2}/{attempts})', flush=True)
                time.sleep(2 ** (attempt + 1))
                continue
            if command == 'submit':
                error += '; submission was not retried; inspect Apple history before submitting again'
            raise SystemExit(error)

    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    print(f'==> Submitting {Path(args.artifact).name} for notarization', flush=True)
    submission = request('submit', args.artifact)
    submission_id = submission.get('id')
    if not isinstance(submission_id, str) or not submission_id:
        raise SystemExit('Apple did not return a notarization submission ID')
    args.receipt.write_text(json.dumps(submission, indent=2) + '\n')
    print(f'Notarization submission: {submission_id}', flush=True)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a') as stream:
            stream.write(f'\nNotarization `{Path(args.artifact).name}`: `{submission_id}`\n')

    started = time.monotonic()
    while True:
        receipt = request('info', submission_id)
        if receipt.get('id') != submission_id:
            raise SystemExit('Apple returned a different notarization submission ID')
        args.receipt.write_text(json.dumps(receipt, indent=2) + '\n')
        status = receipt.get('status')
        elapsed = time.monotonic() - started
        print(f'Notarization: {submission_id} — {status} ({int(elapsed)}s elapsed)', flush=True)
        if status == 'Accepted':
            return
        if status != 'In Progress':
            try:
                diagnostic = request('log', submission_id)
            except SystemExit as error:
                print(f'Apple diagnostic log unavailable: {error}', file=sys.stderr)
                raise SystemExit(f'Notarization {status}: {submission_id}; status receipt was retained') from None
            args.receipt.with_name(args.receipt.stem + '-log.json').write_text(
                json.dumps(diagnostic, indent=2) + '\n')
            print(json.dumps(diagnostic, indent=2), flush=True)
            raise SystemExit(f'Notarization {status}: {submission_id}; see Apple diagnostic log')
        if elapsed >= args.timeout:
            raise SystemExit(f'Notarization wait timed out: {submission_id} is still In Progress. '
                             'Apple continues processing; query this ID before submitting again.')
        time.sleep(min(args.poll_interval, args.timeout - elapsed))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--artifact', required=True)
    parser.add_argument('--receipt', type=Path, required=True)
    parser.add_argument('--key', required=True)
    parser.add_argument('--key-id', required=True)
    parser.add_argument('--issuer', required=True)
    parser.add_argument('--timeout', type=positive_seconds, default=3600)
    parser.add_argument('--poll-interval', type=positive_seconds, default=60)
    run(parser.parse_args())


if __name__ == '__main__':
    main()
