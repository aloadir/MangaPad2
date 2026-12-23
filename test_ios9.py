import tempfile
import unittest
from pathlib import Path

from build_ios9 import prepare_sdk


class SDKTests(unittest.TestCase):
    def test_device_stubs(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / 'original'
            dest = Path(tmp) / 'copy'
            lib = source / 'usr/lib'
            (lib / 'system').mkdir(parents=True)
            original = """---
archs: [ armv7, arm64, i386, x86_64 ]
platform: ios
install-name: /usr/lib/libSystem.B.dylib
exports:
  - archs: [ armv7, arm64, i386, x86_64 ]
    re-exports: [ /usr/lib/system/liblaunch.dylib, /usr/lib/system/libcache.dylib ]
    symbols: [ _keep, _memcmp ]
  - archs: [ i386, x86_64 ]
    symbols: [ _sim ]
  - archs: [ armv7 ]
    symbols: [ _device ]
...
"""
            (lib / 'libSystem.B.tbd').write_text(original)
            (lib / 'libSystem.tbd').symlink_to('libSystem.B.tbd')
            (lib / 'system/libcache.tbd').write_text('existing')
            prepare_sdk(source, dest)
            self.assertEqual((lib / 'libSystem.tbd').read_text(), original)
            self.assertFalse((lib / 'system/liblaunch.tbd').exists())
            copy = dest / 'usr/lib'
            result = (copy / 'libSystem.tbd').read_text()
            for token in ('i386', 'x86_64', '_sim'):
                self.assertNotIn(token, result)
            for token in ('_keep', '_memcmp', '_memcpy', '_device'):
                self.assertEqual(result.count(token), 1)
            self.assertIn('/usr/lib/system/liblaunch.dylib',
                          (copy / 'system/liblaunch.tbd').read_text())
            self.assertEqual((copy / 'system/libcache.tbd').read_text(), 'existing')
