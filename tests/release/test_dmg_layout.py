"""Verify Finder's on-disk records without third-party Python packages."""

import io
import os
from pathlib import Path
import plistlib
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[2]
HELPER = ROOT / 'scripts/ci/dmg_layout.py'
sys.path.insert(0, str(HELPER.parent))
import dmg_layout


class LayoutTests(unittest.TestCase):
    def parse_store(self, raw):
        reader = io.BytesIO(raw)

        def number():
            return int.from_bytes(reader.read(4), 'big')

        self.assertEqual(number(), 1)
        self.assertEqual(reader.read(4), b'Bud1')
        root, size, root_copy = number(), number(), number()
        self.assertEqual(root, root_copy)
        self.assertLessEqual(root + 4 + size, len(raw))
        reader.seek(root + 4)
        blocks = number()
        self.assertEqual(number(), 0)
        addresses = [number() for _ in range(blocks)]

        def block(address):
            return address & ~31, 1 << (address & 31)

        self.assertEqual(block(addresses[0]), (root, size))
        reader.seek(root + 4 + 8 + ((blocks + 255) // 256) * 1024)
        self.assertEqual(number(), 1)
        self.assertEqual(reader.read(5), b'\x04DSDB')
        master_id = number()
        free = [(number(), 1 << width) for width in range(32) for _ in range(number())]
        # The header, allocations, and free blocks must cover the buddy region exactly.
        allocated = [block(address) for address in addresses]
        self.assertEqual(max(start + length for start, length in allocated) + 4, len(raw))
        end = 0
        for start, length in sorted([(0, 32), *allocated, *free]):
            self.assertEqual(start, end)
            self.assertEqual(start % length, 0)
            end = start + length
        self.assertEqual(end, 1 << 31)

        reader.seek(allocated[master_id][0] + 4)
        leaf, levels, count, nodes, page_size = (number() for _ in range(5))
        self.assertEqual((levels, nodes, page_size), (0, 1, 4096))
        leaf_start, leaf_size = allocated[leaf]
        self.assertEqual(leaf_size, page_size)
        reader.seek(leaf_start + 4)
        self.assertEqual((number(), number()), (0, count))
        records = {}
        for _ in range(count):
            name = reader.read(number() * 2).decode('utf-16be')
            key = (name, reader.read(4))
            kind = reader.read(4)
            self.assertIn(kind, (b'blob', b'long', b'type'))
            self.assertNotIn(key, records)
            records[key] = (kind, reader.read(number() if kind == b'blob' else 4))
        self.assertEqual(list(records), sorted(records, key=lambda key: (key[0].lower(), key[1])))
        self.assertLessEqual(reader.tell(), leaf_start + 4 + leaf_size)
        return records

    def check_alias(self, alias, volume, volume_birth, parent_cnid, file_cnid, file_birth):
        volume_date = volume_birth + 2082844800
        file_date = file_birth + 2082844800
        self.assertEqual(struct.unpack_from('>4s3H', alias), (b'\0' * 4, len(alias), 2, 0))
        self.assertEqual(struct.unpack_from('>28pI2sHI', alias, 10),
                         (volume.encode('mac_roman'), volume_date, b'H+', 5, parent_cnid))
        self.assertEqual(struct.unpack_from('>64pII', alias, 50), (b'background.png', file_cnid, file_date))
        offset = 150
        tags = {}
        while offset < len(alias):
            tag, length = struct.unpack_from('>hH', alias, offset)
            offset += 4
            if tag == -1:
                self.assertEqual(length, 0)
                break
            self.assertNotIn(tag, tags)
            tags[tag] = alias[offset:offset + length]
            if length % 2:
                self.assertEqual(alias[offset + length], 0)
            offset += length + length % 2
        self.assertEqual((tag, offset), (-1, len(alias)))
        self.assertEqual(tags, {
            0: b'.background',
            1: parent_cnid.to_bytes(4, 'big'),
            2: (volume + ':.background:\0background.png').encode(),
            14: b'\x00\x0e' + 'background.png'.encode('utf-16be'),
            15: len(volume).to_bytes(2, 'big') + volume.encode('utf-16be'),
            16: (volume_date << 16).to_bytes(8, 'big'),
            17: (file_date << 16).to_bytes(8, 'big'),
            18: b'/.background/background.png',
            19: ('/Volumes/' + volume).encode(),
        })

    def check_layout(self, raw):
        records = self.parse_store(raw)
        self.assertEqual(records.pop(('.', b'icvl')), (b'type', b'icnv'))
        self.assertEqual(records.pop(('.', b'vSrn')), (b'long', b'\0\0\0\x01'))
        kind, window = records.pop(('.', b'bwsp'))
        self.assertEqual(kind, b'blob')
        self.assertTrue(window.startswith(b'bplist00'))
        self.assertEqual(plistlib.loads(window), {
            'WindowBounds': '{{200, 120}, {600, 380}}', 'ShowToolbar': False,
            'ShowSidebar': False, 'ContainerShowSidebar': False, 'ShowStatusBar': False,
            'ShowPathbar': False, 'ShowTabView': False,
        })
        kind, icon_view = records.pop(('.', b'icvp'))
        self.assertEqual(kind, b'blob')
        self.assertTrue(icon_view.startswith(b'bplist00'))
        options = plistlib.loads(icon_view)
        self.assertEqual(options['backgroundType'], 2)
        self.assertEqual(options['iconSize'], 84)
        self.assertEqual(options['arrangeBy'], 'none')
        self.assertIs(options['showIconPreview'], False)

        positions = {}
        for (name, code), (kind, record) in records.items():
            self.assertEqual((code, kind, len(record)), (b'Iloc', b'blob', 16))
            x, y, reserved1, reserved2 = struct.unpack('>4I', record)
            self.assertEqual((reserved1, reserved2), (0xFFFFFFFF, 0xFFFF0000))
            positions[name] = (x, y)
        self.assertEqual(positions, {
            'NaiwaPointer.app': (120, 198), 'Applications': (480, 198),
            '.background': (1000, 1000), '.DS_Store': (1000, 1000), '.VolumeIcon.icns': (1000, 1000),
            '.fseventsd': (1000, 1000), '.Trashes': (1000, 1000),
        })
        return options['backgroundImageAlias']

    def test_store_uses_metadata_from_each_mounted_image(self):
        for volume, birth, parent_id, file_id in (
            ('Naiwa Pointer', 1796222700, 48, 57),
            ('Naiwa Pointer Copy', 1796222740, 104, 372),
        ):
            with self.subTest(volume=volume), tempfile.TemporaryDirectory() as directory:
                mount = Path(directory)
                file_birth = birth + 7
                background = mount / '.background/background.png'
                background.parent.mkdir()
                background.touch()

                def volume_attributes(path, attributes, buffer, size, options):
                    self.assertEqual(path, os.fsencode(mount))
                    self.assertEqual(struct.unpack_from('=HH5I', attributes), (5, 0, 0x200, 0x80002002, 0, 0, 0))
                    name = volume.encode() + b'\0'
                    header = struct.pack('=Iqq4s iI', 32 + len(name), birth, 0, b'+H\0\0', 8, len(name))
                    buffer[:len(header + name)] = header + name
                    return 0

                device = mount.stat().st_dev
                parent = SimpleNamespace(st_mode=stat.S_IFDIR, st_dev=device, st_ino=parent_id)
                picture = SimpleNamespace(st_mode=stat.S_IFREG, st_dev=device, st_ino=file_id, st_birthtime=file_birth)
                with mock.patch.object(Path, 'is_mount', return_value=True), \
                        mock.patch.object(Path, 'lstat', side_effect=[parent, picture]), \
                        mock.patch.object(dmg_layout.ctypes, 'CDLL') as library:
                    library.return_value.getattrlist.side_effect = volume_attributes
                    dmg_layout.write_layout(mount)

                store = mount / '.DS_Store'
                self.assertEqual(stat.S_IMODE(store.stat().st_mode), 0o644)
                self.assertEqual([path.name for path in mount.glob('.DS_Store.*')], [])
                alias = self.check_layout(store.read_bytes())
                self.check_alias(alias, volume, birth, parent_id, file_id, file_birth)

    def test_refuses_to_write_to_an_unmounted_staging_directory(self):
        with tempfile.TemporaryDirectory() as directory:
            mount = Path(directory)
            with self.assertRaisesRegex(ValueError, 'Expected a mounted volume'):
                dmg_layout.write_layout(mount)
            self.assertFalse((mount / '.DS_Store').exists())

    @unittest.skipUnless(sys.platform == 'darwin', 'requires macOS hdiutil')
    def test_alias_identifies_real_hfs_file_after_conversion_and_remount(self):
        with tempfile.TemporaryDirectory(prefix='naiwa-dmg-test-') as directory:
            root = Path(directory).resolve()
            stage, writable_mount, final_mount = (root / name for name in ('stage', 'write', 'read'))
            writable_dmg, final_dmg = root / 'layout.dmg', root / 'final.dmg'
            (stage / '.background').mkdir(parents=True)
            shutil.copyfile(ROOT / 'scripts/dmg_background.png', stage / '.background/background.png')
            result = subprocess.run([
                'hdiutil', 'create', '-verbose', '-volname', 'Naiwa Pointer', '-srcfolder', stage,
                '-format', 'UDRW', '-fs', 'HFS+', '-ov', writable_dmg,
            ], capture_output=True, text=True, timeout=60)
            if result.returncode and 'Cannot start hdiejectd because app is sandboxed' in result.stderr + result.stdout:
                self.skipTest('The macOS command sandbox blocks the disk-image service')
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            def run(*args):
                subprocess.run(args, check=True, timeout=60)

            def attach(image, mount, mode):
                mount.mkdir()
                run('hdiutil', 'attach', image, mode, '-noverify', '-nobrowse', '-noautoopen', '-mountpoint', mount)

            try:
                attach(writable_dmg, writable_mount, '-readwrite')
                run(sys.executable, HELPER, writable_mount)
                original = (writable_mount / '.DS_Store').read_bytes()
                run('hdiutil', 'detach', writable_mount, '-quiet')
                run('hdiutil', 'convert', writable_dmg, '-format', 'UDZO', '-imagekey', 'zlib-level=9', '-o', final_dmg)
                attach(final_dmg, final_mount, '-readonly')
                store = (final_mount / '.DS_Store').read_bytes()
                self.assertEqual(store, original)
                alias = self.check_layout(store)
                file = final_mount / '.background/background.png'
                self.check_alias(alias, 'Naiwa Pointer', int(final_mount.stat().st_birthtime),
                                 file.parent.stat().st_ino, file.stat().st_ino, int(file.stat().st_birthtime))
            finally:
                for mount in (writable_mount, final_mount):
                    if mount.is_mount():
                        detach = subprocess.run(['hdiutil', 'detach', mount, '-quiet'], timeout=60)
                        if detach.returncode:
                            run('hdiutil', 'detach', mount, '-quiet', '-force')


if __name__ == '__main__':
    unittest.main()
