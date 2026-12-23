import plistlib
import subprocess
import tarfile
import tempfile
import unittest
from pathlib import Path

import build


class StageOne(unittest.TestCase):
    def test_bundle(self):
        with tempfile.TemporaryDirectory() as tmp:
            stage = Path(tmp) / "stage"
            binary = build.prepare(stage)
            self.assertEqual(binary.relative_to(stage).as_posix(),
                             "Applications/MangaPadTest.app/MangaPadTest")
            info = plistlib.loads((binary.parent / "Info.plist").read_bytes())
            self.assertEqual(info["CFBundleIdentifier"], "io.github.mangapad.test")
            self.assertEqual(info["CFBundleExecutable"], binary.name)
            self.assertEqual(info["MinimumOSVersion"], "9.0")
            self.assertEqual(info["UIDeviceFamily"], [2])
            sizes = [int.from_bytes(p.read_bytes()[16:20], "big")
                     for p in binary.parent.glob("Icon-*.png")]
            self.assertEqual(sorted(sizes), [29, 40, 58, 76, 80, 152])
            for name in ("library","sources","files","updates","settings"):
                for tag in ("","@2x"):
                    self.assertTrue((binary.parent/(name+tag+".png")).is_file())
            self.assertIn("2.0~stage3-1", (stage/"DEBIAN/control").read_text())
            for name in ("postinst", "postrm"):
                script = stage / "DEBIAN" / name
                subprocess.check_call(["sh", "-n", script])
                self.assertNotIn("/Documents/MangaPad/", script.read_text())
                self.assertIn("su mobile -c uicache", script.read_text())
            self.assertIn("/Documents/MangaPadTest", (stage / "DEBIAN/postinst").read_text())
            # Exercise the archive format only. No executable or distributable output.
            archive = Path(tmp) / "metadata.deb"
            build.package(stage, archive)
            members = subprocess.check_output(["ar", "t", archive], text=True)
            self.assertEqual(members.splitlines(), ["debian-binary", "control.tar.gz", "data.tar.gz"])
            with (Path(tmp) / "data.tar.gz").open("wb") as out:
                subprocess.check_call(["ar", "p", archive, "data.tar.gz"], stdout=out)
            with tarfile.open(out.name) as data:
                for item in data:
                    self.assertEqual((item.uid, item.gid), (0, 0))

    def test_compatibility(self):
        header = "ARM V7 EXECUTE PIE\nLC_VERSION_MIN_IPHONEOS\ncmdsize 16\nversion 9.0\nsdk 9.3"
        signature = "CDHashFull type=sha1=" + "a" * 40
        build.validate(header, "_UIApplicationMain", signature)
        for value in ("V7", "PIE", "9.0", "9.3"):
            with self.assertRaises(ValueError):
                build.validate(header.replace(value, "other"), "", signature)
        for symbol in ("clock_gettime", "getentropy", "objc_alloc_init", "objc_opt_class",
                       "os_unfair_lock_lock"):
            with self.assertRaises(ValueError):
                build.validate(header, "_" + symbol, signature)
        with self.assertRaises(ValueError):
            build.validate(header, "", "sha256=" + "a" * 64)
