# MangaPad V2 development specification

Approved 23 December 2026 · [Development repository](https://github.com/aloadir/MangaPad2)

Build a native manga reader for a jailbroken iPad 2 running iOS 9.3.5. V2 governs development wherever it differs from the original blueprint. Start with an empty library. Never import, rewrite or remove MangaPad 1.3.0 data. MangaDire is excluded.

## Delivery sequence

Work in small, testable stages. For each stage except 2, produce a test Debian package and record the device result before advancing. Stage 2 uses automated tests. A provider failure must leave the library and other providers usable.

| Stage | Deliverable | Acceptance check |
| --- | --- | --- |
| 1 | Linux cross-build, signed empty UIKit app and test package | Owner installs on iPad 2, launches to an empty window, backgrounds, resumes and relaunches without a crash. Verify removal preserves documents. |
| 2 | Core models, provider registry, settings, storage, page pairing and ZIP utilities | Test identity collisions, settings isolation, backup recovery, odd page counts, unsafe paths and 32-bit overflow. |
| 3 | Five tabs and wave 1 browsing | Search, open details, list chapters and resolve sample page metadata. Check empty results, language filters and network failures. |
| 4 | Reader with left-to-right, right-to-left and vertical scrolling | Verify rotation, zoom, progress restoration and memory pressure on long chapters. |
| 5 | Remaining sources, one wave at a time | Run common provider tests and a device smoke test per source. Record unsupported capabilities. |
| 6 | Downloads and update checks | Interrupt and resume a permitted download, reopen offline and deduplicate updates. |
| 7 | Local CBZ, ZIP, images and folders | Check natural ordering, nested folders, corrupt archives and offline progress. |
| 8 | Uploads and iCloud import | Test cancellation, duplicate names and unavailable storage. |
| 9 | PDF reading | Render on demand and restore position in a large document. |
| 10 | Groups, two-page spreads, blank pages, themes and localization | Check light, dark, gray and black themes in English and Brazilian Portuguese. Verify cover alignment in both directions. |
| 11 | Release QA, final Debian package, README and licenses | Repeat clean install, upgrade within V2, offline, memory and removal tests on hardware. |

## Application structure

Use Objective-C with ARC and programmatic UIKit. The five tabs are Library, Online Sources, Files, Updates and Settings. Keep source parsing out of view controllers. MRProvider defines operations for search, series details, chapters and page resolution. MRSourceRegistry maps stable IDs to installed providers. Use shared MRMadara logic only where verified compatible.

MRStore owns state and recovery. MRHTTP schedules requests. MRDownloader handles permitted offline copies. MRImage decodes and scales pages. MRReader handles presentation and progress. Cap decoded cache at 56 MB excluding visible pages, downsample images above nine million pixels and evict nonvisible images under memory pressure.

## Identity and storage

Start state.json at schemaVersion 1. Serialize writes, validate a temporary file, retain the last valid state as a .bak and replace atomically. Recover from backup on corruption. Keep local file identity separate from remote identity.

- **Source** stores sourceId, display name, base URL, languages, capabilities, rating, provider version and last verification date. Changing a domain must preserve identity.
- **Series** stores sourceId, ident, title, author, artist, description, status, coverFile, original language, available languages and longStrip.
- **Chapter** stores kind (remote, file or dir), sourceId, ident, mangaId, number, volume, title, language, group, readableAt, externalURL, pages, variant and non-sensitive sourceData. Preserve fractional numbers and alternate releases.
- **Page** carries index, image URL, required headers, source metadata and optional transformation in memory. Resolve transient URLs again when needed. Keep credentials and temporary headers out of state.

Use remote:sourceId:seriesId and remote:sourceId:seriesId:chapterId with each component escaped independently. Use stable release IDs that distinguish variants. Never merge by name or chapter number. Key favorites, progress, updates and downloads consistently. Test identical IDs across sources and multiple groups releasing the same chapter.

## Source settings

Persist MRSourceSettings under sourceSettings[sourceId], separately from global reader preferences. Expose enablement, preferred languages, rating filter, image quality and provider-specific options only where supported. Validate values against the registered source. Disable unsupported actions in both UI and provider code. Disabling a source stops new requests while preserving saved entries and progress. Keep request limits internal.

## Provider rollout

| Wave | Source | Scope |
| --- | --- | --- |
| 1 | MangaDex | Native API integration with Data Saver selection. |
| 1 | BRScans | Preserve distinct chapter variants. |
| 1 | Weeb Central | Online only. Clean display titles without changing identifiers. |
| 1 | Comick | Build a new native MRComickProvider using the official Catalog API. Verify the current contract at api.comick.dev before implementation. Test search, details, chapters and reader image metadata where available. No clones, OAuth, account features or sync. |
| 2 | MangaFox, MangaHub | Verify each site's current access and pagination independently. |
| 3 | Mangago, MangaHere, Asura Scans | Support publicly accessible content only. Mark unavailable chapters explicitly. |
| 4 | MangaFire | Conditional on ordinary permitted access. Leave disabled if access requires circumventing restrictions. |

For every provider, record verified operations and test representative responses, malformed data, missing fields, pagination and rate limits. Offer offline access only where permitted. Respect access restrictions, challenges and paywalls. Keep unsupported operations unavailable.

## Networking and packaging

Use curl multi with mbedTLS, TLS 1.3 support, verified hostnames and Mozilla trust roots. Identify MangaPad honestly. Limit concurrent transfers to five. Pause on HTTP 429 and honor Retry-After. Space MangaDex requests by at least 250 ms. Limit At-Home to 35 requests per rolling minute including retries and cap MangaDex downloads at 25 chapters per batch.

Cross-compile armv7 for iOS 9.0 with the iPhoneOS 9.3 SDK. Verify PIE, minimum OS, SDK, imports and SHA-1 signing before packaging. Use iphoneos-arm, gzip compression and firmware >= 9.0. Keep the SDK and local build products out of Git.

Use MangaPad Test (io.github.mangapad.test) at /Applications/MangaPadTest.app with data in /var/mobile/Documents/MangaPadTest/Manga owned by mobile. Refresh the icon cache on install and removal. Keep this identity separate from the release application.
