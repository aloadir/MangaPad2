"""Run SDKROOT=/path/to/iPhoneOS9.3.sdk python3 build.py on Linux."""
import icons
import os
import plistlib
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
    icons.tabs(app)
    info = dict(CFBundleIdentifier=ID, CFBundleName=NAME,
                CFBundleDisplayName="MangaPad Test", CFBundleExecutable=NAME,
                CFBundlePackageType="APPL", CFBundleVersion="3",
                CFBundleShortVersionString="2.0", MinimumOSVersion="9.0",
                UIDeviceFamily=[2], UIRequiredDeviceCapabilities=["armv7"],
                UISupportedInterfaceOrientations=["UIInterfaceOrientation" + x for x in
                    ("Portrait", "PortraitUpsideDown", "LandscapeLeft", "LandscapeRight")])
    info["UIViewControllerBasedStatusBarAppearance"] = True
    info["CFBundleIcons~ipad"] = {"CFBundlePrimaryIcon": {
        "CFBundleIconFiles": icons.generate(app)}}
    (app / "Info.plist").write_bytes(plistlib.dumps(info))
    (deb / "control").write_text(f"""Package: {ID}
Name: MangaPad Test
Version: 2.0~stage3-1
Architecture: iphoneos-arm
Maintainer: MangaPad
Section: Applications
Depends: firmware (>= 9.0)
Description: MangaPad V2 catalog test for iPad
""")
    for name in ("postinst", "postrm"):
        script = deb / name
        body = "#!/bin/sh\nset -e\n"
        if name == "postinst":
            body += f"""base=/var/mobile/Documents/{NAME}
mkdir -p "$base/Manga"
chown 501:501 "$base" "$base/Manga"
"""
        script.write_text(body + "su mobile -c uicache\n")
        script.chmod(0o755)
    return app / NAME


def build():
    sdk = Path(os.getenv("SDKROOT", "iPhoneOS9.3.sdk")).resolve()
    linker = os.getenv("LD_IOS", "arm-apple-darwin11-ld")
    def cross(tool):
        prefixed = "arm-apple-darwin11-" + tool
        return prefixed if shutil.which(prefixed) else tool

    otool, nm = cross("otool"), cross("nm")
    missing = [x for x in ("clang", linker, otool, nm, "ldid", "dpkg-deb")
               if not shutil.which(x)]
    if not (sdk / "System/Library/Frameworks/UIKit.framework").is_dir():
        missing.append(str(sdk))
    if missing:
        raise SystemExit("Missing build requirements: " + ", ".join(missing))
    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / "package"
        binary = prepare(stage)
        transport = []
        if os.getenv("MR_NETWORK"):
            prefix = Path(os.environ["MR_NETWORK"]).resolve()
            shutil.copyfile(prefix/"cacert.pem", binary.parent/"cacert.pem")
            transport = ["-DMR_CURL", "-I"+str(prefix/"include"), ROOT/"Sources/MRClock.c",
                         *(prefix/"lib"/("lib"+lib+".a") for lib in ("curl","mbedtls","mbedx509","mbedcrypto","z")),
                         "-framework", "Security", "-framework", "SystemConfiguration"]
        else:
            print("Using iOS system HTTPS. Set MR_NETWORK for curl and mbedTLS.")
        subprocess.check_call(["clang", "-target", "armv7-apple-ios9.0",
            "-isysroot", sdk, "-fuse-ld=" + shutil.which(linker),
            "-O2", "-fobjc-arc", "-fobjc-exceptions", "-Wshorten-64-to-32",
            "-Wformat", "-Wl,-dead_strip", "-Wl,-sdk_version,9.3", "-Wl,-pie",
            ROOT / "Sources/main.m", ROOT / "Sources/MRModels.m",
            ROOT / "Sources/MRStore.m", ROOT / "Sources/MRCore.c",
            ROOT / "Sources/MRBrowser.m", ROOT / "Sources/MRCatalog.m",
            ROOT / "Sources/MRHTTP.m", ROOT / "Sources/MRTransfer.m",
            "-I"+str(sdk/"usr/include/libxml2"), "-lxml2", *transport, "-framework", "UIKit", "-framework",
            "Foundation", "-framework", "CFNetwork", "-o", binary])
        ent = Path(tmp) / "entitlements.plist"
        ent.write_bytes(plistlib.dumps({"application-identifier": ID,
            "platform-application": True, "com.apple.private.security.no-container": True}))
        subprocess.check_call(["ldid", "-I" + ID, "-S" + str(ent), binary])
        binary.chmod(0o755)
        header = subprocess.check_output([otool, "-hvl", binary], text=True)
        imports = subprocess.check_output([nm, "-u", binary], text=True)
        hashes = subprocess.check_output(["ldid", "-h", binary], text=True)
        validate(header, imports, hashes)
        package(stage, ROOT / "MangaPadTest.deb")


def package(stage, output):
    subprocess.check_call(["dpkg-deb", "--root-owner-group", "--uniform-compression",
                           "-Zgzip", "-b", stage, output], env=dict(os.environ, TMPDIR=str(stage.parent)))


def validate(header, imports, hashes):
    import re
    for pattern in (r"\bARM\s+V7\b", r"\bPIE\b",
                    r"LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version 9\.0(?:\.0)?\s+sdk 9\.3(?:\.0)?(?=\s|$)"):
        if not re.search(pattern, header, re.I):
            raise ValueError("Unexpected Mach-O header: " + pattern)
    if re.search(r"_(clock_gettime|getentropy|objc_alloc_init|objc_opt_class|os_unfair_lock\w*)\b", imports):
        raise ValueError("Incompatible iOS imports")
    if not re.search(r"sha1=[a-f0-9]{40}\b", hashes, re.I):
        raise ValueError("Missing SHA-1 signature")


if __name__ == "__main__":
    build()

