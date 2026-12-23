# MangaPad 2

A native Objective-C manga reader for the jailbroken iPad 2 on iOS 9.3.5.

## Development documents

Start with the [approved V2 specification](MangaPad-V2.md). It governs scope, source selection, data storage and stage order. The [original blueprint](MangaPad_blueprint.md) preserves the detailed device constraints, UI behavior, build instructions and known issues. Where they differ, follow V2. In particular, leave 1.3.0 data untouched, skip migration, exclude MangaDire and use the official Catalog API for the new Comick provider.

## Stage 1 · Launch test

The expected screen is an empty white window. No library or network operations are implemented yet.

Run the Linux checks with Python 3, binutils and dpkg-deb installed.

```sh
python3 -m unittest -v
```

These tests use a temporary metadata archive and sample Mach-O tool output. They do not compile or sign the app.

For a device build, prepare the toolchain and a private working copy of the SDK using [blueprint section 11](MangaPad_blueprint.md#11-building-on-linux). Put clang, arm-apple-darwin11-ld, the cctools versions of otool and nm, and ldid on PATH. The build prefers arm-apple-darwin11-prefixed inspection tools. Set LD_IOS to override the linker. Keep the SDK outside the repository.

```sh
SDKROOT=/absolute/path/to/iPhoneOS9.3.sdk python3 build.py
dpkg-deb --info MangaPadTest.deb
dpkg-deb --contents MangaPadTest.deb
```

Only install a package from a successful build. Confirm the package ID is io.github.mangapad.test and the executable is /Applications/MangaPadTest.app/MangaPadTest with mode 755.

## Device acceptance

1. Install MangaPadTest.deb with Filza. Confirm MangaPad Test appears alongside the existing app.
2. Open the test app, background it, resume it and relaunch it. Check that the white window remains responsive to app switching.
3. Verify /var/mobile/Documents/MangaPadTest/Manga exists and belongs to mobile. Confirm the original library is unchanged.
4. Remove only MangaPad Test and verify documents remain. Record the tested commit, iOS version and any launch or install failures before starting Stage 2.
