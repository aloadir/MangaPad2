# MangaPad 2

A native Objective-C manga reader for the jailbroken iPad 2 on iOS 9.3.5.

## Development documents

Start with the [approved V2 specification](MangaPad-V2.md). It governs scope, source selection, data storage and stage order. The [original blueprint](MangaPad_blueprint.md) preserves the detailed device constraints, UI behavior, build instructions and known issues. Where they differ, follow V2. In particular, leave 1.3.0 data untouched, skip migration, exclude MangaDire and use the official Catalog API for the new Comick provider.

## Stage 3 · Catalog test

Build 2.0~stage3-2 adds Library, Online Sources, Files, Updates and Settings. Sources start disabled. Tap a source, enable it, then tap Browse. Saving a series stores only its ID, slug, source and title. Chapter taps request metadata and show the page count. Image rendering comes in Stage 4. Files lists local names and Updates explains the pending update checks.

| Source | Test focus |
| --- | --- |
| MangaDex | Title search, language and rating filters, external releases, Data Saver metadata |
| Comick | [Official Catalog API](https://api.comick.dev/docs/) only. Search by title, fetch details by slug, list chapters by comic HID and resolve image metadata by chapter HID. No accounts or OAuth. |
| BRScans | Test Portuguese, original and textless variants independently. A missing variant returns no pages. |
| Weeb Central | Online only. Check clean titles, full chapter list and page count. |

All four adapters require on-device verification. Catalog requests run one at a time. The build rejects redirects and caps catalog responses at 12 MiB. It honors a cooldown for HTTP 429 and a rolling 35 requests per minute for MangaDex At-Home. HTML changes, unavailable titles, TLS and provider restrictions can affect results. No access challenges are bypassed.

### Retesting the first device report

The owner verified launch, all five tabs, rotation, Brazilian Portuguese, source enablement and Comick search on stage3-1. MangaDex TLS, BRScans DNS and a Comick 403 prevented full browsing verification.

In stage3-2, select a Comick result and tap **Save / Salvar** even if details or chapters fail. Check **Library / Biblioteca**, force quit MangaPad Test in the app switcher, and reopen it offline. The same title should appear once. Reconnect before testing browsing. The error label now separates series details from chapter-list failures. A 403 is a refusal and does not trigger a fallback.

For BRScans, only a DNS failure on the API triggers a public website request. The fallback filters the titles listed on /mangas locally. A release labeled Site uses the page images listed on the public chapter page. The fallback cannot select other translations. Test counts on a known title.

### HTTPS options

The existing build command uses the device's native HTTPS stack when MR_NETWORK is unset. iOS 9's older trust roots or TLS support may reject modern endpoints. For the V2 transport, prepare the pinned static curl, mbedTLS and zlib dependencies outside Git with the original SDK and Linux cross tools. The one-time helper needs cmake, ninja, git, curl and LLVM tools on PATH. It downloads the Mozilla CA bundle from curl.se. This cross-build still needs verification on the Linux build machine.

```sh
export SDKROOT="$HOME/Development/SDKs/iPhoneOS9.3.sdk"
export MR_NETWORK="$HOME/Development/MangaPadNetwork"
python3 network.py && python3 build_ios9.py
```

Keep MR_NETWORK set to reuse those libraries. Neither transport disables certificate checks.

## Stage 2 · Core tests

The owner ran the full Linux suite on Debian x86-64 at commit 267c592 with MR_TEST32=1. All seven tests passed with no skips, including the 32-bit core and ZIP64 checks. The separate Foundation test covers source settings, progress and backup recovery. Its result is still pending.

Stage 1 build 20e5be8 installed and opened on the owner's iPad. The owner confirmed coexistence, an intact original library, background and resume, and the test Manga directory. Preservation after uninstall remains unverified.

Run the Linux tests from the repository root with Python 3.9+, a C compiler, zlib headers, binutils and dpkg-deb.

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

## Stage 3 device acceptance

1. Install the test package with Filza. Check that only MangaPad Test updates and the original library stays intact.
2. Open all five tabs, rotate the iPad and change the interface language. Check English and Brazilian Portuguese tab titles after relaunch.
3. Enable one source at a time. Browse, search, view details, save a series, open a chapter and verify page count or an explicit unavailable message. Try pagination where available.
4. Force quit and reopen. Check that favorites and source choices persist. Disable the source and confirm its saved series remains. Re-enable, then remove the favorite.
5. Repeat with the other three sources. Report the source, title, chapter and error for a failed request. Test offline and retry after reconnecting.

Run the **MangaPad core and catalog** workflow from Actions for the native store and parser fixtures and a UIKit syntax check. The modern SDK check complements the armv7 build on Linux.
