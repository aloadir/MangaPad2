import ctypes as c
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parent


class Spread(c.Structure):
    _fields_ = [(k, c.c_int) for k in ('first', 'second', 'count')]


class Core(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.root = Path(tmp.name)
        cls.flags = ['cc', '-std=c11', '-Wall', '-Wextra', '-Werror', '-ISources']
        cls.compile('core', 'Tests/core.c')
        cls.compile('lib.so', '-fPIC', '-shared')
        cls.compile('zip', 'Sources/MRZip.c', 'Tests/zip.c', '-lz')

    @classmethod
    def compile(cls, name, *args):
        subprocess.run(cls.flags + ['Sources/MRCore.c', *args, '-o', cls.root/name],
                       cwd=ROOT, check=True)

    def test_invariants(self):
        subprocess.run([self.root/'core'], check=True)

    def test_pairing(self):
        pair = c.CDLL(str(self.root/'lib.so')).MRPair
        for n, wide, blank, expected in [
            (6, -1, -1, [[0],[1,2],[3,4],[5]]),
            (6, 3, -1, [[0],[1,2],[3],[4,5]]),
            (6, -1, 3, [[0],[1,2],[-4,3],[4,5]]),
            (6, -1, 2, [[0],[1,-3],[2,3],[4,5]]),
            (5, 2, 2, [[0],[1,-3],[2],[3,4]]),
            (4, 1, 1, [[0],[1],[2,3]]),
            (4, -1, 0, [[-1,0],[1,2],[3]])]:
            flags = bytes((i == wide) + 2*(i == blank) for i in range(n))
            out = (Spread*n)()
            k = pair(n, flags, 1, out)
            self.assertEqual([[p.first,p.second][:p.count] for p in out[:k]], expected)

    def read(self, path, expected=None, exe='zip'):
        p = subprocess.run([self.root/exe, path], capture_output=True)
        self.assertEqual(p.returncode, int(expected is None), p.stderr)
        if expected is not None:
            self.assertEqual(p.stdout, expected)

    def archives(self, exe):
        path = self.root/'sample.cbz'
        for method in [zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED]:
            with zipfile.ZipFile(path, 'w', method) as z:
                for name in ['../bad.png', '/abs.png', '.a.png', '__MACOSX/x.jpg',
                             'a/../bad.jpg', 'a.txt', 'C:/bad.png', 'a\\bad.png']:
                    z.writestr(name, b'ignore')
                z.writestr('São/1.jpg', b'page')
            raw = path.read_bytes()
            data = 'São/1.jpg:page'.encode()
            path.write_bytes(b'prefix'+raw)
            self.read(path, data, exe)
            for damaged in [raw[:-5], b'', raw.replace(b'PK\x01\x02', b'none', 1)]:
                path.write_bytes(damaged)
                self.read(path, exe=exe)
            for pos, value in [(8,1), (24,104857601), (16,0)]:
                buf = bytearray(raw)
                index = raw.rindex(b'PK\x01\x02')+pos
                buf[index:index+4] = value.to_bytes(4,'little')
                path.write_bytes(buf)
                self.read(path, exe=exe)
        with path.open('wb') as file:
            file.seek(2**32+123)
            with zipfile.ZipFile(file,'w') as z:
                z.writestr('2.png', b'ok')
        self.read(path, b'2.png:ok', exe)
        path.unlink()
        self.read(path, exe=exe)

    def test_archives(self):
        self.archives('zip')

    @unittest.skipUnless(os.environ.get('MR_TEST32') == '1', 'set MR_TEST32=1 with 32-bit libc and zlib')
    def test_32bit(self):
        self.compile('core32','-m32','Tests/core.c')
        self.compile('zip32','-m32','Sources/MRZip.c','Tests/zip.c','-lz')
        subprocess.run([self.root/'core32'],check=True)
        self.archives('zip32')
