"""Run SDKROOT=/path/to/iPhoneOS9.3.sdk python3 build.py on Linux."""
import os
import plistlib
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ID = "io.github.mangapad.test"
NAME = "MangaPadTest"


def prepare(stage):
    app = stage / "Applications" / (NAME + ".app")
    deb = stage / "DEBIAN"
    app.mkdir(parents=True)
    deb.mkdir()
    info = dict(CFBundleIdentifier=ID, CFBundleName=NAME,
                CFBundleDisplayName="MangaPad Test", CFBundleExecutable=NAME,
                CFBundlePackageType="APPL", CFBundleVersion="1",
                CFBundleShortVersionString="2.0", MinimumOSVersion="9.0",
                UIDeviceFamily=[2], UIRequiredDeviceCapabilities=["armv7"],
                UISupportedInterfaceOrientations=["UIInterfaceOrientation" + x for x in
                    ("Portrait", "PortraitUpsideDown", "LandscapeLeft", "LandscapeRight")])
    (app / "Info.plist").write_bytes(plistlib.dumps(info))
    (deb / "control").write_text(f"""Package: {ID}
Name: MangaPad Test
Version: 2.0~stage1-1
Architecture: iphoneos-arm
Maintainer: MangaPad
Section: Applications
Depends: firmware (>= 9.0)
Description: MangaPad V2 launch test for iPad
""")
    for name in ("postinst", "postrm"):
        script = deb / name
        body = "#!/bin/sh\nset -e\n"
        if name == "postinst":
            body += """base=/var/mobile/Documents/MangaPadTest
mkdir -p "$base/Manga"
chown 501:501 "$base" "$base/Manga"
"""
        script.write_text(body + "su mobile -c uicache\n")
        script.chmod(0o755)
    return app / NAME


def build():
    sdk = Path(os.getenv("SDKROOT", "iPhoneOS9.3.sdk")).resolve()
    linker = os.getenv("LD_IOS", "arm-apple-darwin11-ld")
    missing = [x for x in ("clang", linker, "otool", "nm", "ldid", "dpkg-deb")
               if not shutil.which(x)]
    if not (sdk / "System/Library/Frameworks/UIKit.framework").is_dir():
        missing.append(str(sdk))
    if missing:
        raise SystemExit("Missing build requirements: " + ", ".join(missing))
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / "package"
        binary = prepare(stage)
        subprocess.check_call(["clang", "-target", "armv7-apple-ios9.0",
            "-isysroot", sdk, "-fuse-ld=" + shutil.which(linker),
            "-O2", "-fobjc-arc", "-fobjc-exceptions", "-Wshorten-64-to-32",
            "-Wformat", "-Wl,-dead_strip", "-Wl,-sdk_version,9.3", "-Wl,-pie",
            ROOT / "Sources/main.m", "-framework", "UIKit", "-framework",
            "Foundation", "-o", binary])
        ent = Path(tmp) / "entitlements.plist"
        ent.write_bytes(plistlib.dumps({"application-identifier": ID,
            "platform-application": True, "com.apple.private.security.no-container": True}))
        subprocess.check_call(["ldid", "-I" + ID, "-S" + str(ent), binary])
        binary.chmod(0o755)
        header = subprocess.check_output(["otool", "-hvl", binary], text=True)
        for pattern in (r"ARM\s+V7\b", r"\bPIE\b", r"LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version 9\.0\b\s+sdk 9\.3\b"):
            if not re.search(pattern, header, re.I):
                raise SystemExit("Unexpected Mach-O header: " + pattern)
        imports = subprocess.check_output(["nm", "-u", binary], text=True)
        if re.search(r"_(clock_gettime|getentropy|objc_alloc_init|objc_opt_class)\b", imports):
            raise SystemExit("Incompatible iOS imports")
        hashes = subprocess.check_output(["ldid", "-h", binary], text=True)
        if not re.search(r"sha1=[a-f0-9]{40}\b", hashes, re.I):
            raise SystemExit("Verify SHA-1 signature before packaging")
        subprocess.check_call(["dpkg-deb", "--root-owner-group", "--uniform-compression",
                               "-Zgzip", "-b", stage, ROOT / "MangaPadTest.deb"])


if __name__ == "__main__":
    build()
