# MangaPad 2

A native Objective-C manga reader for the jailbroken iPad 2 on iOS 9.3.5.

## Development documents

Start with the [approved V2 specification](MangaPad-V2.md). It governs scope, source selection, data storage and stage order. The [original blueprint](MangaPad_blueprint.md) preserves the detailed device constraints, UI behavior, build instructions and known issues. Where they differ, follow V2. In particular, leave 1.3.0 data untouched, skip migration, exclude MangaDire and use the official Catalog API for the new Comick provider.

## Stage 2 · Core tests

The owner ran the full Linux suite on Debian x86-64 at commit 267c592 with MR_TEST32=1. All seven tests passed with no skips, including the 32-bit core and ZIP64 checks. The separate Foundation test covers source settings, progress and backup recovery. Its result is still pending.

Stage 1 build 20e5be8 installed and opened on the owner's iPad. The owner confirmed coexistence, an intact original library, background and resume, and the test Manga directory. Preservation after uninstall remains unverified.

No new device package is required at this stage. The app still opens a white window. Run the Linux tests from the repository root with Python 3.9+, a C compiler, zlib headers, binutils and dpkg-deb.

```sh
python3 -m unittest -v
```

For full 32-bit coverage on x86-64 Ubuntu or Debian with i386 execution support, install the multilib dependencies once.

```sh
sudo apt-get install gcc-multilib lib32z1-dev
MR_TEST32=1 python3 -m unittest -v
```

The ZIP test creates a sparse file larger than 4 GiB. Use a filesystem that supports sparse files. The normal run explicitly skips the multilib test. To test the actual Objective-C state store on macOS with Command Line Tools installed, run

```sh
clang -fobjc-arc -Wall -ISources Sources/MRCore.c Sources/MRModels.m Sources/MRStore.m Tests/store.m -framework Foundation -o /tmp/mangapad-store-test
/tmp/mangapad-store-test
```

The C engine returns ZIP entries in archive order. The Files UI will apply natural sorting. The ZIP engine is tested against host zlib and will be linked to a bundled zlib for local reading. The registry defines ten sources. Provider capabilities remain empty until each adapter is verified. Never point the store at 1.3.0 data.

## Device builds

Use the original iOS 9.3 SDK and the Linux toolchain from [section 11](MangaPad_blueprint.md#11-building-on-linux). Keep the SDK outside Git. The wrapper adjusts stubs on a temporary copy.

```sh
SDKROOT="$HOME/Development/SDKs/iPhoneOS9.3.sdk" python3 build_ios9.py
dpkg-deb --info MangaPadTest.deb
dpkg-deb --contents MangaPadTest.deb
```

Only install a package from a successful build. Confirm the package ID is io.github.mangapad.test and the executable is /Applications/MangaPadTest.app/MangaPadTest with mode 755.

## Device acceptance

1. Install MangaPadTest.deb with Filza. Confirm MangaPad Test appears alongside the existing app.
2. Open the test app, background it, resume it and relaunch it. Check that the white window remains responsive to app switching.
3. Verify /var/mobile/Documents/MangaPadTest/Manga exists and belongs to mobile. Confirm the original library is unchanged.
4. Remove only MangaPad Test and verify documents remain. Record the tested commit, iOS version and any launch or install failures.

