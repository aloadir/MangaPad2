"""One-time build for the optional pinned iOS 9.3 networking libraries."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from build_ios9 import prepare_sdk

pins = {
    "madler/zlib": "51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf",
    "Mbed-TLS/mbedtls": "82e69999f91126589a28b70dd75b69fbcabe2711",
    "curl/curl": "e84766b621302deca6061aa5687a24e73bfaabbe",
}


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


def build():
    root = Path(os.environ.get("MR_NETWORK", Path.home()/"Development/MangaPadNetwork")).resolve()
    root.mkdir(exist_ok=True, parents=True)
    tools = ["clang", "llvm-ar", "llvm-ranlib", "cmake", "git", "curl", "ninja"]
    ld = os.getenv("LD_IOS", "arm-apple-darwin11-ld")
    for tool in tools+[ld]:
        if not shutil.which(tool):
            raise SystemExit("Missing "+tool)
    with tempfile.TemporaryDirectory() as tmp:
        sdk = Path(tmp)/"iPhoneOS9.3.sdk"
        prepare_sdk(Path(os.environ["SDKROOT"]),sdk)
        os.environ["SDKROOT"]=str(sdk)
        flags = f"-target armv7-apple-ios9.0 -isysroot {sdk} -fuse-ld={shutil.which(ld)} -Wno-unused-command-line-argument"
        options = ["-G","Ninja","-DCMAKE_SYSTEM_NAME=Generic","-DCMAKE_SYSTEM_PROCESSOR=arm",
            "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_C_COMPILER="+shutil.which("clang"),
            "-DCMAKE_AR="+shutil.which("llvm-ar"), "-DCMAKE_RANLIB="+shutil.which("llvm-ranlib"),
            "-DCMAKE_C_FLAGS="+flags,"-DCMAKE_INSTALL_PREFIX="+str(root),
            "-DCMAKE_INSTALL_LIBDIR=lib",f"-DCMAKE_FIND_ROOT_PATH={root};{sdk}",
            "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY","-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY",
            "-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY","-DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER",
            "-DBUILD_SHARED_LIBS=OFF","-DBUILD_TESTING=OFF"]
        for repo,sha in pins.items():
            name=repo.split("/")[-1]
            source=Path(tmp)/name
            run("git","init","-q",source)
            run("git","remote","add","origin","https://github.com/"+repo+".git",cwd=source)
            run("git","fetch","--depth=1","origin",sha,cwd=source)
            run("git","checkout","--detach",sha,cwd=source)
            if name=="mbedtls":
                run("git","submodule","update","--init","--recursive","--depth=1",cwd=source)
                config=source/"include/mbedtls/mbedtls_config.h"
                with config.open("a") as out:
                    for key in ("NET_C","SELF_TEST","TIMING_C","HAVEGE_C"):
                        out.write("\n#undef MBEDTLS_"+key+"\n")
                    for key in ("THREADING_C","THREADING_PTHREAD","PLATFORM_MS_TIME_ALT","SSL_PROTO_TLS1_3"):
                        out.write(f"#ifndef MBEDTLS_{key}\n#define MBEDTLS_{key}\n#endif\n")
                extra=["-DENABLE_TESTING=OFF","-DENABLE_PROGRAMS=OFF","-DMBEDTLS_FATAL_WARNINGS=OFF"]
            elif name=="curl":
                extra=["-DBUILD_CURL_EXE=OFF","-DCURL_USE_MBEDTLS=ON","-DCURL_USE_OPENSSL=OFF",
                       "-DCURL_USE_LIBPSL=OFF","-DCURL_ZLIB=ON","-DZLIB_LIBRARY="+str(root/"lib/libz.a"),
                       "-DZLIB_INCLUDE_DIR="+str(root/"include"),"-DCURL_USE_LIBSSH2=OFF",
                       "-DCURL_BROTLI=OFF","-DCURL_ZSTD=OFF","-DUSE_NGHTTP2=OFF",
                       "-DENABLE_THREADED_RESOLVER=ON","-DCURL_USE_PKGCONFIG=OFF",
                       "-DHAVE_CLOCK_GETTIME=0","-DHAVE_GETENTROPY=0","-DHAVE_GETRANDOM=0",
                       "-DCMAKE_PREFIX_PATH="+str(root),"-DCURL_CA_BUNDLE=none","-DCURL_CA_PATH=none"]
                extra += ["-DCURL_DISABLE_"+p+"=ON" for p in
                          "DICT FILE FTP GOPHER IMAP LDAP LDAPS MQTT POP3 RTSP SMB SMTP TELNET TFTP WS".split()]
            else:
                extra=["-DZLIB_BUILD_EXAMPLES=OFF"]
            out=Path(tmp)/(name+"-build")
            run("cmake","-S",source,"-B",out,*options,*extra)
            if name=="zlib":
                # The pinned release declares both shared and static targets even
                # on Generic. Build only the static one and normalize its name.
                run("cmake","--build",out,"--target","zlibstatic","-j2")
                (root/"include").mkdir(exist_ok=True)
                (root/"lib").mkdir(exist_ok=True)
                archive=out/"libzlibstatic.a"
                if not archive.exists():
                    archive=out/"libz.a"
                shutil.copyfile(archive,root/"lib/libz.a")
                shutil.copyfile(source/"zlib.h",root/"include/zlib.h")
                shutil.copyfile(out/"zconf.h",root/"include/zconf.h")
                continue
            run("cmake","--build",out,"-j2")
            run("cmake","--install",out)
        pem=Path(tmp)/"roots.pem"
        run("curl","-fsS","https://curl.se/ca/cacert.pem","-o",pem)
        if b"BEGIN CERTIFICATE" not in pem.read_bytes():
            raise SystemExit("Invalid CA bundle")
        shutil.copyfile(pem,root/"cacert.pem")
        for name in ("curl","mbedtls","mbedx509","mbedcrypto","z"):
            if not (root/"lib"/("lib"+name+".a")).is_file():
                raise SystemExit("Missing archive for "+name)
    print(f'export MR_NETWORK="{root}"')


if __name__=="__main__":
    build()
