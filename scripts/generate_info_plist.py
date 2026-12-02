"""Generate application metadata from the resolved release version and build number."""

import argparse
from pathlib import Path
import plistlib
import re


def generate(output, version, build):
    if not re.fullmatch(r'(?:0|[1-9][0-9]{0,3})\.(?:0|[1-9][0-9]{0,3})\.(?:0|[1-9][0-9]{0,3})', version):
        raise ValueError('Version must contain three numeric components without a v prefix')
    if not re.fullmatch(r'[1-9][0-9]{0,17}', build):
        raise ValueError('Build number must be a positive integer')
    metadata = {
        'CFBundleDevelopmentRegion': 'zh_CN',
        'CFBundleDisplayName': '奶蛙光标',
        'CFBundleExecutable': 'NaiwaPointer',
        'CFBundleIconFile': 'AppIcon',
        'CFBundleIdentifier': 'com.naiwa.pointer',
        'CFBundleInfoDictionaryVersion': '6.0',
        'CFBundleName': 'NaiwaPointer',
        'CFBundlePackageType': 'APPL',
        'CFBundleShortVersionString': version,
        'CFBundleVersion': build,
        'LSMinimumSystemVersion': '14.0',
        'NSHighResolutionCapable': True,
        'NSSupportsAutomaticGraphicsSwitching': True,
    }
    with output.open('wb') as stream:
        plistlib.dump(metadata, stream)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--version', required=True)
    parser.add_argument('--build', required=True)
    args = parser.parse_args()
    try:
        generate(args.output, args.version, args.build)
    except (ValueError, OSError) as error:
        parser.exit(1, str(error) + '\n')


if __name__ == '__main__':
    main()
