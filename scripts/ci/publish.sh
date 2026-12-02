#!/usr/bin/env bash
set -euo pipefail

: "${OUTPUT_DIR:?Set OUTPUT_DIR}"
: "${SOURCE_SHA:?Set SOURCE_SHA}"
: "${RELEASE_VERSION:?Set RELEASE_VERSION}"
: "${BUILD_NUMBER:?Set BUILD_NUMBER}"
: "${GITHUB_REPOSITORY:?Set GITHUB_REPOSITORY}"
: "${GITHUB_SHA:?Set GITHUB_SHA}"
: "${GH_TOKEN:?Set GH_TOKEN}"

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
python3 "$TOOLS_DIR/release.py" validate \
  --sha "$SOURCE_SHA" --version "$RELEASE_VERSION" --build "$BUILD_NUMBER"
python3 - "$OUTPUT_DIR" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import sys
output = Path(sys.argv[1])
name = 'NaiwaPointer-{}-arm64.dmg'.format(os.environ['RELEASE_VERSION'])
expected_files = {name, 'release.json', 'SHA256SUMS.txt'}
if {p.name for p in output.iterdir()} != expected_files or any(p.is_symlink() or not p.is_file() for p in output.iterdir()):
    raise SystemExit('Unexpected release files')
with open(output / 'release.json') as stream:
    manifest = json.load(stream)
expected = {
    'source_repository': 'massbug/naiwa-pointer', 'source_sha': os.environ['SOURCE_SHA'],
    'version': os.environ['RELEASE_VERSION'], 'build_number': os.environ['BUILD_NUMBER'],
    'architecture': 'arm64', 'dmg_filename': name, 'release_workflow_sha': os.environ['GITHUB_SHA'],
}
if not all(manifest.get(k) == v for k, v in expected.items()):
    raise SystemExit('Release metadata mismatch')
digest = hashlib.sha256((output / name).read_bytes()).hexdigest()
if manifest.get('dmg_sha256') != digest or (output / 'SHA256SUMS.txt').read_text() != '{}  {}\n'.format(digest, name):
    raise SystemExit('Release checksum mismatch')
PY

: "${GITHUB_RUN_ID:?Set GITHUB_RUN_ID}"
python3 "$TOOLS_DIR/publish_release.py"
