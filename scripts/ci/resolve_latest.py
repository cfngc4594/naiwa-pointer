#!/usr/bin/env python3
"""Resolve the fixed source commit and the release version supplied by its trigger."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from release import validate_inputs
import publish_release as github


def resolve_source(source_dir):
    sha = subprocess.check_output(['git', '-C', str(source_dir), 'rev-parse', 'HEAD'], text=True).strip()
    validate_inputs(sha, '0.0.0', '1')
    return sha


def resolve_version(event, ref, requested_version=''):
    if event == 'push':
        if not ref.startswith('refs/tags/v'):
            raise ValueError('Automatic releases require a vX.Y.Z tag')
        version = ref.removeprefix('refs/tags/v')
    elif event == 'workflow_dispatch':
        version = requested_version
        if not version:
            raise ValueError('Enter the release version for a manual run, for example 1.2.3')
    else:
        raise ValueError('Unsupported release event')
    validate_inputs('0' * 40, version, '1')
    return version


def github_exists(path):
    headers = {'Accept': 'application/vnd.github+json', 'User-Agent': 'naiwa-pointer-release'}
    token = os.environ.get('GH_TOKEN')
    if token:
        headers['Authorization'] = 'Bearer ' + token
    request = Request('https://api.github.com/' + path, headers=headers)
    try:
        with urlopen(request, timeout=30):
            return True
    except HTTPError as error:
        if error.code == 404:
            return False
        raise ValueError('GitHub version lookup failed (HTTP {}); refusing to continue'.format(error.code)) from error


def ensure_unpublished(repository, version, tag_sha=None):
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repository):
        raise ValueError('Invalid release repository')
    validate_inputs('0' * 40, version, '1')
    tag = 'v' + version
    if github_exists('repos/' + repository + '/releases/tags/' + tag):
        raise ValueError(tag + ' already exists as a Release; existing assets will not be replaced')
    if tag_sha is not None:
        github.verify_tag(repository, tag, tag_sha)
    elif github_exists('repos/' + repository + '/git/ref/tags/' + tag):
        raise ValueError(tag + ' already exists as a tag; use its original run or update the app version')


def validate_trigger(source_dir, repository, sha, version):
    event = os.environ['GITHUB_EVENT_NAME']
    ref = os.environ['GITHUB_REF']
    if event == 'workflow_dispatch':
        if ref != 'refs/heads/main':
            raise ValueError('Manual releases must run from main')
        tag_sha = None
    elif event == 'push':
        with open(os.environ['GITHUB_EVENT_PATH']) as stream:
            payload = json.load(stream)
        if (not isinstance(payload, dict) or payload.get('created') is not True or
                payload.get('deleted') is not False or payload.get('ref') != ref):
            raise ValueError('Automatic releases require a newly created version tag')
        if ref != 'refs/tags/v' + version:
            raise ValueError('Tag does not match the resolved release version')
        tag_sha = sha
    else:
        raise ValueError('Unsupported release event')
    event_sha = os.environ['SOURCE_SHA']
    validate_inputs(event_sha, version, '1')
    commit = subprocess.check_output(
        ['git', '-C', str(source_dir), 'rev-parse', event_sha + '^{commit}'],
        text=True, stderr=subprocess.PIPE).strip()
    if commit != sha:
        raise ValueError('Source checkout does not match the workflow commit')
    if tag_sha is not None:
        comparison = github.api(repository, f'compare/{sha}...main?per_page=1')
        if (comparison.get('status') not in ('ahead', 'identical') or
                comparison.get('merge_base_commit', {}).get('sha') != sha):
            raise ValueError('Version tag must point to a commit in main history')
    ensure_unpublished(repository, version, tag_sha=tag_sha)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-dir', type=Path, required=True)
    args = parser.parse_args()
    try:
        sha = resolve_source(args.source_dir)
        version = resolve_version(os.environ['GITHUB_EVENT_NAME'], os.environ['GITHUB_REF'],
                                  os.environ.get('REQUESTED_VERSION', ''))
        validate_trigger(args.source_dir, os.environ['GITHUB_REPOSITORY'], sha, version)
        print('Source SHA:', sha)
        print('Release version:', version)
        if os.environ.get('GITHUB_OUTPUT'):
            with open(os.environ['GITHUB_OUTPUT'], 'a') as stream:
                stream.write('source_sha={}\nversion={}\n'.format(sha, version))
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as stream:
                stream.write(
                    '## 发布参数\n\n'
                    '- 触发引用：`{}`\n'
                    '- 源码：https://github.com/massbug/naiwa-pointer/commit/{}\n'
                    '- 发布版本：`{}`\n'
                    '- 同版本 Release 检查：不存在\n'.format(os.environ['GITHUB_REF'], sha, version))
    except (KeyError, ValueError, OSError, subprocess.CalledProcessError, URLError) as error:
        parser.exit(1, str(error) + '\n')


if __name__ == '__main__':
    main()
