"""Resume uploads only for a release created by this exact workflow run."""

import json
import os
import re
from pathlib import Path
import subprocess
import tempfile


def gh(*args):
    result = subprocess.run(['gh', *args], capture_output=True, text=True)
    if result.returncode:
        raise SystemExit('GitHub release operation failed: ' + ' '.join(args[:2]))
    return result.stdout


def api(repository, endpoint, *, method='GET', body=None, missing_ok=False):
    command = ['gh', 'api', f'repos/{repository}/{endpoint}', '--hostname', 'github.com',
               '--method', method, '--include']
    if body is not None:
        command.extend(['--input', '-'])
    try:
        result = subprocess.run(command, input=json.dumps(body) if body is not None else None,
                                capture_output=True, text=True, timeout=60)
    except subprocess.TimeoutExpired:
        raise SystemExit(f'GitHub API {method} {endpoint} timed out; no automatic write retry') from None
    headers, separator, payload = result.stdout.partition('\n\n')
    status = re.match(r'HTTP/\S+\s+(\d{3})\b', headers)
    if not separator or not status:
        raise SystemExit(f'GitHub API {method} {endpoint} returned no HTTP status; refusing to continue')
    status = int(status.group(1))
    if status == 404 and missing_ok:
        return None
    if result.returncode or not 200 <= status < 300:
        raise SystemExit(f'GitHub API {method} {endpoint} failed (HTTP {status}); refusing to continue')
    try:
        return json.loads(payload)
    except ValueError:
        raise SystemExit(f'GitHub API {method} {endpoint} returned invalid JSON') from None


def lookup_release(repository, tag):
    release = api(repository, f'releases/tags/{tag}', missing_ok=True)
    if release is None:
        # Drafts can have pending tags and are not reliably returned by releases/tags.
        for page in range(1, 101):
            releases = api(repository, f'releases?per_page=100&page={page}')
            if not isinstance(releases, list):
                raise SystemExit('Invalid GitHub release list')
            release = next((item for item in releases if item.get('tag_name') == tag), None)
            if release is not None or len(releases) < 100:
                break
        else:
            raise SystemExit('Release lookup exceeded pagination limit; refusing to create a duplicate')
    if release is None:
        return None
    if not isinstance(release, dict):
        raise SystemExit('Invalid GitHub release metadata')
    return dict(body=release.get('body', ''), isDraft=release.get('draft'),
                targetCommitish=release.get('target_commitish'), assets=release.get('assets', []))


def verify_tag(repository, tag, expected_sha, *, create=False):
    reference = api(repository, f'git/ref/tags/{tag}', missing_ok=True)
    if reference is None and create:
        # Create rather than update: a concurrent tag creation must fail, never be overwritten.
        api(repository, 'git/refs', method='POST', body={'ref': f'refs/tags/{tag}', 'sha': expected_sha})
        reference = api(repository, f'git/ref/tags/{tag}')
    if not isinstance(reference, dict):
        raise SystemExit('Release tag is missing; refusing to publish')
    target = reference.get('object', {})
    visited = set()
    for _ in range(16):
        kind, sha = target.get('type'), target.get('sha')
        if kind == 'commit':
            if sha != expected_sha:
                raise SystemExit('Release tag does not match the signed source commit')
            return
        if kind != 'tag' or not isinstance(sha, str) or not re.fullmatch(r'[0-9a-f]{40}', sha) or sha in visited:
            break
        visited.add(sha)
        target = api(repository, f'git/tags/{sha}').get('object', {})
    raise SystemExit('Release tag does not resolve to a supported commit')


def should_mark_latest(repository, version):
    latest = api(repository, 'releases/latest', missing_ok=True)
    if latest is None:
        return True
    match = re.fullmatch(r'v?(\d+)\.(\d+)\.(\d+)', latest.get('tag_name', ''))
    if not match:
        print('Keeping the existing Latest release: its version cannot be compared')
        return False
    return tuple(map(int, version.split('.'))) > tuple(map(int, match.groups()))


def publish():
    repository = os.environ['GITHUB_REPOSITORY']
    version = os.environ['RELEASE_VERSION']
    sha = os.environ['SOURCE_SHA']
    run_id = os.environ['GITHUB_RUN_ID']
    output = Path(os.environ['OUTPUT_DIR'])
    tag = 'v' + version
    marker = f'<!-- naiwarelease:{repository}:{run_id}:{sha} -->'
    dmg_name = f'NaiwaPointer-{version}-universal.dmg'
    names = [dmg_name, 'SHA256SUMS.txt', 'release.json']
    existing = lookup_release(repository, tag)
    if existing is not None:
        if marker not in existing.get('body', '') or existing.get('targetCommitish') != sha:
            raise SystemExit('Release already exists and does not belong to this workflow run; refusing to replace it')
    verify_tag(repository, tag, sha, create=True)

    with tempfile.TemporaryDirectory() as temporary:
        temporary = Path(temporary)
        uploaded = set()
        if existing is not None:
            for asset in existing.get('assets', []):
                name = asset.get('name')
                if name not in names or name in uploaded:
                    raise SystemExit('Unexpected or duplicate asset on existing release')
                gh('release', 'download', tag, '--repo', repository, '--pattern', name, '--dir', str(temporary))
                if (temporary / name).read_bytes() != (output / name).read_bytes():
                    raise SystemExit('Existing release asset differs; refusing to overwrite ' + name)
                uploaded.add(name)
            if not existing.get('isDraft'):
                if uploaded != set(names):
                    raise SystemExit('Published release is incomplete; manual review required')
                print('Release already published by this run and all assets match')
                return
        else:
            notes = temporary / 'notes.md'
            notes.write_text(
                '## 安装\n\n'
                '- 系统要求：macOS 14 及以上版本，支持 Apple Silicon（arm64）和 Intel（x86_64）。\n'
                f'- 下载 `{dmg_name}`，打开磁盘映像，将 `NaiwaPointer.app` 拖入“应用程序”文件夹。\n\n'
                '## 完整性校验\n\n'
                '将 DMG 和 `SHA256SUMS.txt` 下载到同一目录后执行：\n\n'
                '```bash\nshasum -a 256 -c SHA256SUMS.txt\n```\n\n'
                '## 签名与公证\n\n'
                '应用和 DMG 均使用 Developer ID Application 证书签名。'
                '最终 DMG 已通过 Apple 公证并附加公证票据。\n\n'
                '## 构建信息\n\n'
                f'- 版本：`{tag}`\n'
                f'- 源码：[{sha[:7]}](https://github.com/{repository}/commit/{sha})\n'
                f'- 构建记录：[GitHub Actions](https://github.com/{repository}/actions/runs/{run_id})\n'
                '- `release.json` 包含完整源码提交、构建编号、签名身份和 DMG 公证记录。\n\n'
                f'{marker}\n')
            gh('release', 'create', tag, '--repo', repository, '--target', sha,
               '--title', f'Naiwa Pointer {tag}', '--notes-file', str(notes), '--generate-notes', '--draft')
        for name in names:
            if name not in uploaded:
                gh('release', 'upload', tag, '--repo', repository, str(output / name))
        mark_latest = should_mark_latest(repository, version)
        verify_tag(repository, tag, sha)
        gh('release', 'edit', tag, '--repo', repository, '--draft=false',
           '--latest=true' if mark_latest else '--latest=false')
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a') as stream:
            stream.write(f'\n已发布：https://github.com/{repository}/releases/tag/{tag}\n')


if __name__ == '__main__':
    publish()
