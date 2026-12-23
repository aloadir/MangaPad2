# MangaPad: blueprint for rebuilding the app

This document gives an AI developer everything needed to rebuild **MangaPad**, a manga and comics reader for a jailbroken iPad 2 on iOS 9.3.5. It describes version 1.3.0 plus the changes listed in section 2: what the app does, how it must behave, how to build it on Linux without a Mac, and in what order to work.

Values such as sizes, limits and addresses come from the working app. Keep them unless you have a reason to change them.

---

## 1. Instructions for the AI

1. **Read the whole document before writing code.** Section 3 (iOS 9 limits) and section 14 (known traps) will save you the most time.
2. **Work in the order of section 13.** Finish and test each stage before starting the next.
3. **You probably can't run iOS apps.** Test everything you can on Linux (section 12). Tell the owner plainly what only the iPad can confirm.
4. **Deliver a `.deb` file** at the end of every stage except stage 2, which has nothing to see on the iPad. The owner installs it with Filza and reports back. Until stage 11, build it as a separate test app (section 11), so it never replaces the MangaPad the owner already uses.
5. **Ask the owner before adding an online source.** This blueprint has one: MangaDex.
6. **Never work around a site's bot check, paywall or block.** Show a clear message instead.
7. **Don't claim something works on the iPad until the owner has said so.**
8. Write interface text in plain, short sentences, in **English and Brazilian Portuguese**. Error messages say what happened and what to do next.

If the owner gives you access to the existing repository (`aloadir/MangaPad`, private, MIT license), use its `main` branch as the reference. This document is enough without it.

---

## 2. The product

**User:** one person with an iPad 2, who also uses a Debian PC.

**Goal:** a comfortable reader, similar in spirit to Komikku for Android, on a tablet that modern apps no longer support.

### Features

| Area | What it does |
|---|---|
| MangaDex | Search, popular and latest lists, series page, reading online, downloads, check for new chapters |
| Own files | CBZ, ZIP, PDF, and JPG, JPEG, JFIF, PNG, GIF, WebP, BMP, TIF and TIFF images |
| Adding files | Upload page for a PC's browser, iCloud Drive, "Open in… MangaPad" from other apps, or copying with Filza |
| Reader | Right to left, left to right, vertical scroll, two pages side by side in landscape, zoom, virtual blank pages. Reading mode and one or two pages are remembered for each series |
| Library | MangaDex series and imported files, with covers, progress and groups |
| Settings | Three themes, app language, chapter languages, reading defaults, data saver |

### Not included

- CBR, CB7, EPUB, AVIF and HEIC files, and PDFs protected by a password.
- Accounts, tracking services (MyAnimeList, AniList), notifications, and checks while the app is closed.
- Any way to read chapters that a publisher hosts on its own site.

### Changes from version 1.3.0

| Change | Section |
|---|---|
| The paged options, not only the reading mode, are stored for each series | 5, 9 |
| `/at-home/server` requests have their own limiter | 6 |
| Drawing ahead is limited by memory, not only by number of pages | 9 |
| A clear rule tells a group from a folder that is one book | 5, 10 |
| Series names are also cut at a number between dashes | 10 |
| Test builds install beside the current app | 11 |
| Part of the tests runs in 32-bit | 12 |
| The empty app is tested on the iPad in stage 1; languages, themes and page pairing start earlier | 13 |

---

## 3. Target device and iOS 9 limits

| Item | Value |
|---|---|
| Device | iPad 2, 1024 × 768 screen, scale 1 (not Retina) |
| Processor | A5, 32-bit **armv7** |
| Memory | 512 MB in total; aim to stay well under 200 MB |
| System | iOS 9.3.5, jailbroken |
| Installed at | `/Applications/MangaPad.app`, from a `.deb` package |
| Runs as | user `mobile`, without a sandbox container |

What iOS 9 can't do, and what to do about it:

| Limit | Consequence |
|---|---|
| TLS 1.2 at most, and outdated root certificates | **Don't use NSURLSession.** MangaDex marks TLS 1.2 as deprecated. Include curl with mbedTLS (TLS 1.3) and your own certificate list. |
| No WebP decoding | Include libwebp's decoder. |
| No system dark mode | Build the themes yourself. |
| Largest texture is limited | Show tall images as stacked tiles. |
| No `clock_gettime`, `getentropy`, `os_unfair_lock` or `@available` support library | Avoid them, or supply replacements (section 11). |
| UIKit of 2015 | No SF Symbols, no safe areas, no `UICollectionView.refreshControl`, no diffable data sources. |
| Apps pause in the background | Uploads need the app open. Downloads get only the few minutes iOS allows. |
| `CGFloat` is `float` on armv7 | Watch out in methods declared in one file and overridden in another. Use `double` in shared interfaces. |
| `NSInteger`, `long` and `size_t` have 32 bits, and `BOOL` is a `signed char` | Use `int64_t` for file sizes, ZIP offsets, free space and times in milliseconds. Never put a number or a bit mask straight into a `BOOL`; write `!= 0`. Section 12 says how to test this. |

---

## 4. Technology

- **Language:** Objective-C with ARC, plus plain C for the ZIP reader. No Swift: its runtime isn't on iOS 9.
- **Interface:** UIKit in code. No storyboards or XIBs, because compiling them needs a Mac.
- **Bundled libraries, linked statically:** curl 8.24, mbedTLS 3.6.8, zlib 1.3.1, libwebp 1.6.0 (decoder only).
- **System frameworks:** UIKit, Foundation, CoreGraphics, QuartzCore, ImageIO, CoreFoundation, SystemConfiguration.
- **Certificates:** Mozilla's root list as `cacert.pem` inside the app (for example, from Python's `certifi`).

### Modules

The names are suggestions. The separation matters: everything in the first group uses only Foundation and C, so it can be tested on Linux.

| Module | Job |
|---|---|
| **Testable on Linux** | |
| `MRCore` | Folders, models, interface texts, languages, file types, chapter order, page pairing, series options |
| `MRStore` | Everything the app remembers |
| `MRZip` (C) | Reads ZIP files |
| `MRHTTP` | Network client and request limiters |
| `MRMangaDex` | MangaDex requests and parsing |
| `MRProvider` | Gives the pages of a chapter, whatever its origin |
| `MRDownloader` | Download queue, and the check for new chapters |
| `MRGroups` | Series names, groups, moving files |
| `MRServer` | Upload server |
| `MRPDFScan` | Decides whether a PDF page can be decoded directly |
| **Needs iOS** | |
| `MRImage` | Decoding, covers |
| `MRPDF` | Draws PDF pages |
| `MRReader` | The reader |
| `MRUI` | The other screens |
| `main` | Start-up, tabs, opening files from other apps |

### Threads

- Interface, storage and all callbacks: **main thread only**.
- Network: one dedicated thread running curl's multi interface.
- File reading: one serial queue. Page decoding: one serial queue per reader. Covers: one serial queue.
- Upload server: one listening thread and one small thread per connection.

---

## 5. Data

### Folders

```
/var/mobile/Documents/MangaPad/
  Manga/                         the user's files; a subfolder is a group or a book (see below)
  Downloads/<mangaId>/manga.json          {"title": "..."}
  Downloads/<mangaId>/<chapterId>/0000.jpg, 0001.jpg ...
  Downloads/<mangaId>/<chapterId>/chapter.json   written last; marks the chapter as complete
  Downloads/queue.json           downloads still waiting
  Lists/<mangaId>.json           saved chapter lists, for offline use
  Covers/                        covers kept for good
  .cache/                        temporary pages and covers; trimmed at start when over 250 MB, oldest first
  state.json, state.json.bak     everything in the table below
```

### Group or book

Decide by what is directly inside a folder of `Manga`. Ignore hidden files and file types the app can't read.

| Contents | The folder is |
|---|---|
| Only images | One **book** (`dir`). It opens in the reader. |
| At least one CBZ, ZIP or PDF, or at least one subfolder | A **group**. Images lying beside them appear as one "Loose images" item. |
| Nothing | A **group**, still empty |

Decide again each time the folder is read. Don't store the answer, because the owner can change the folder from the PC or with Filza.

### Models

**Chapter:** `kind` (`md` MangaDex, `file` a CBZ/ZIP/PDF, `dir` a folder of images), `ident` (MangaDex id or full path), `mangaId`, `number` (text, such as "10.5"), `volume`, `title`, `lang`, `group`, `readableAt` (ISO date as text), `externalURL`, `pages`. Its key is `kind:ident`.

**Series:** `ident`, `title`, `author`, `desc`, `status`, `coverFile`, `originalLang`, `langs`, `longStrip`.

### `state.json`

| Key | Contents |
|---|---|
| `settings` | `uiLang` (en), `langs` (["pt-br","en"]), `mode` (rtl), `twoUp` (yes), `saver` (yes), `auto` (yes), `awake` (yes), `theme` (0), `lastCheck`, `unseen`. Defaults in parentheses. |
| `library` | Items with `key`, `kind` (md or dir), `title`, `path` or `manga`, `addedAt`, `readAt`, `lastKey`, `lastTitle`, `watermark`, `fresh` (number of new chapters) |
| `progress` | Chapter key → `{p: page, c: page count, r: read, t: time}` |
| `modes` | Series key → `{m: reading mode, two: two pages in landscape}`. Holds only what the user chose for that series; anything missing comes from `settings`. Version 1.3.0 stored plain text here, such as `"rtl"`: read it as `{m: "rtl"}`. |
| `pairs` | Chapter key → `{b: [pages with a blank before them], c: first page stands alone}` |
| `seen` | Folder key → `{t, title}` of the last thing read there |
| `recents` | The last 10 chapters opened |
| `updates` | Up to 300 new chapters found |

**Series key**, used by `modes`: the MangaDex id for a MangaDex series, the group's folder for a file or image folder inside a group, or the file or image folder itself when it isn't in a group.

Rules:

- Save 1 second after a change, and at once when the app goes to the background. Write atomically, and keep the previous file as `.bak`. If the main file is damaged, load the backup.
- Join change notifications, so that 50 moved files redraw the screens once.
- A chapter becomes *read* when its last page is reached, and stays read when reopened. Opening a finished chapter starts at page 1.
- **When a file or folder is renamed or moved, update every key and path that contains it** (progress, modes, pairs, seen, library, recents). When it's deleted, remove them. Match whole path parts: renaming `Serie` must not touch `Serie 2`.
- **Options when files change groups:** a file that joins a group follows the group's options. If the group has none, it takes those of the first added file that has some. Ungrouping copies the group's options to each file that leaves, so nothing the user chose is lost.

---

## 6. Network client

Use one thread with `curl_multi`. Any thread can add a request; wake the loop with `curl_multi_wakeup`. Always answer on the main thread. A cancelled request never answers.

- At most 5 transfers at once, higher priority first. Suggested order: chapter page list, search and series, page on screen, covers, downloads, reports.
- Requests to `api.mangadex.org` start at least **250 ms** apart.
- Requests to `/at-home/server` also go through **a second limiter: at most 35 in any 60 seconds**. The 250 ms gap alone would allow 240, and MangaDex accepts 40. Downloads may use at most 25 of the 35, so a chapter the user opens never waits behind them. Count retries too.
- `User-Agent: MangaPad/<version> (iPad; iOS 9; personal manga reader)`. Always send an honest name, never a browser's.
- Follow up to 5 redirects, only to http or https. Connection timeout 25 s. Give up when slower than 50 bytes/s for 30 s.
- Load `cacert.pem` once, and give it to each connection through curl's `CURLOPT_SSL_CTX_FUNCTION` with `mbedtls_ssl_conf_ca_chain`. **Never turn certificate checks off.**
- Refuse answers over 120 MB in memory.

Give each of these problems its own message: no connection, certificate refused ("check the iPad's date and time"), HTTP 429 ("try again in a minute"), other HTTP errors, and a redirect to an address containing `/edge/challenge`, which is a browser check that the app can't answer.

---

## 7. MangaDex

Official documentation: <https://api.mangadex.org/docs/>. Read it before you start, because rules change.

### Rules to respect

- Send a real User-Agent and no `Via` header.
- About 5 requests per second for each IP address, and 40 per minute for `/at-home/server`. Section 6 has a limiter for each.
- `offset + limit` can't exceed 10,000.
- On HTTP 429, stop and wait. Insisting can get the IP address blocked.
- Credit MangaDex, and show the scanlation group on every chapter.

### Requests

Encode `[` and `]` as `%5B` and `%5D`. Repeat list parameters, one for each value.

| Purpose | Request |
|---|---|
| Search and lists | `GET /manga?limit=30&offset=N&includes[]=cover_art&includes[]=author&contentRating[]=safe&contentRating[]=suggestive&hasAvailableChapters=true&availableTranslatedLanguage[]=…&order[X]=desc` |
| | `X` is `relevance` with `&title=…` for a search, `followedCount` for Popular, or `latestUploadedChapter` for Latest |
| Chapters | `GET /manga/{id}/feed?limit=500&offset=N&translatedLanguage[]=…&includes[]=scanlation_group&order[chapter]=asc&contentRating[]=safe&contentRating[]=suggestive&contentRating[]=erotica` until all are loaded |
| New chapters | The same feed with `limit=50&order[readableAt]=desc` |
| Pages | `GET /at-home/server/{chapterId}` |
| Cover | `https://uploads.mangadex.org/covers/{mangaId}/{fileName}.256.jpg` (or `.512.jpg`) |

### Reading the answers

- Check the type of every value. Fields can be null, and an empty `description` can arrive as a list instead of an object.
- Title: English, then `pt-br`, then `ja-ro`, then any other. Description: app language first. Cut it at a line that starts with `---`.
- The author and cover file name are in `relationships`, under `attributes`.
- The tag "Long Strip" means the series should open in vertical scroll.
- A chapter with 0 pages and an `externalUrl` is on the publisher's site. Show it dimmed, and explain when tapped. Skip chapters with 0 pages and no address.

### Page images

The answer has `baseUrl`, `chapter.hash`, `chapter.data` and `chapter.dataSaver`. Build `{baseUrl}/{data or data-saver}/{hash}/{file name}`.

- The address is good for 15 minutes. Ask for a new one after 14.
- If an image fails, ask for a new server and try again, twice at most.
- Check that the bytes really are an image (look at the first bytes) before you save or show them.
- When the base address doesn't contain `mangadex.org`, report every load, good or bad, with a POST to `https://api.mangadex.network/report` as `application/json`: `{"url", "success", "cached", "bytes", "duration"}`. `cached` is true when the `X-Cache` header starts with `HIT`; `duration` is in milliseconds.

### Chapter order and next chapter

- Sort by chapter number as a number, so 9.5 comes before 10. Chapters without a number come first. Break ties by date.
- The same chapter often exists from several groups and in several languages. **"Next" must go to the next number**, not to another version of the same chapter. Prefer the same language, then the same group. Skip chapters on publishers' sites.

### Downloads

- One chapter at a time, one page after another, with at least 2 s between chapters (5 s after a failure).
- Continue where it stopped: keep the queue on disk and skip pages already saved.
- Keep failed chapters in a list with the reason and a "Try failed again" button.
- Use the quality chosen in Settings.

### New chapters

- Check MangaDex series in the library when the app opens, if the last check was more than 3 hours ago, or when the user asks. One request for each series.
- For each series, store the newest `readableAt` seen (the *watermark*). Newer chapters are new. Compare as text, using MangaDex's own dates, so the iPad's clock doesn't matter. The first check only sets the watermark.

---

## 8. Files, images and PDF

### ZIP reader

Write it in C on top of zlib. It opens a file, lists entries, and extracts one entry into memory.

- Support stored and deflated entries, ZIP64, and files with extra bytes at the start.
- Refuse encrypted entries, entries over 100 MB, and damaged files, without crashing.
- Ignore `__MACOSX`, names starting with `.`, and anything that isn't an image.
- Sort pages with `localizedStandardCompare:`, so page 2 comes before page 10.

### Image decoding

**Never decode an image at full size.** Use ImageIO's `CGImageSourceCreateThumbnailAtIndex` with `FromImageAlways`, `WithTransform` and `ShouldCacheImmediately`, at the size needed on screen. For WebP, use libwebp's scaled decoding to BGRA.

- Fit each page to the screen: at most 9 million pixels.
- When the user zooms past 1.2×, decode that page again at up to 2048 pixels on the longest side.
- Images taller than 2048 pixels become stacked layers of 1024 pixels each.

### PDF

A PDF page is drawn into a bitmap at the size needed, on white, with the page's rotation applied (`CGPDFPageGetDrawingTransform`). Try an empty password for locked files. If it fails, say the PDF is protected.

Drawing a scanned page this way is slow on an A5. Three things make it bearable:

1. **Direct JPEG.** Most scanned manga PDFs have one JPEG for each page. Go through the page's drawing commands with `CGPDFScanner`. If the page shows exactly one upright JPEG that matches the page, take it with `CGPDFStreamCopyData` and decode it like any other image. **Use the normal drawing whenever there's any doubt**, so nothing on the page is ever lost.
2. **Keep slow pages.** If drawing took more than 0.25 s, save the result as a JPEG in `.cache`, named after the file's path, date and size, plus the page and size on screen.
3. **Reopen the document** after about 12 pages drawn, to release memory iOS keeps.

The direct path is allowed only if all of this is true:

- The page isn't rotated.
- The image covers the page to within 2% and isn't more than 3% larger than it.
- The image isn't flipped, tilted or cut by a smaller clipping area.
- Nothing visible is drawn after it. Invisible text (text mode 3, from OCR) is fine.
- It has no mask, transparency, blend mode or `Decode` array.
- It has 1 or 3 color channels, not CMYK, in a plain RGB, gray or ICC color space.
- Its proportions match the page's to within 3%.

Ignore the JPEG's own rotation tag here, because PDFs do.

### Covers

- MangaDex covers come from the network. Keep library covers for good, and the others in `.cache`.
- A file's cover is its first page. A folder's cover is its first image, or the cover of the first item inside, up to 3 levels deep.
- Name saved covers after the path, date and size, so a replaced file gets a new cover.

---

## 9. Reader

### Modes

`rtl` (default), `ltr` and `vertical`.

**The app stores these options for each series:**

| Option | Values | Until the user chooses |
|---|---|---|
| Reading mode | `rtl`, `ltr`, `vertical` | The default from Settings; `vertical` for "Long Strip" series |
| Pages in landscape (paged modes) | one or two | The default from Settings |

- Changing an option in the reader saves it at once for that series, and every chapter or file of the series opens with it. Other series and the defaults in Settings don't change.
- Changing a default in Settings affects only series where the user hasn't chosen that option.
- Going to vertical and back keeps the choice of one or two pages.
- "Use the defaults" in the reader's menu forgets the choices for the series.
- Shifted pairs and blank pages are different: they repair one scan, so they stay stored for each chapter or file (`pairs`).

### Paged modes

- One horizontal paging scroll view. Each position holds one or two pages in a zoomable scroll view (1× to 4×). In `rtl`, the order of positions is reversed.
- Keep views only for the current position and its two neighbors.
- After the last page comes an end screen with "End of…" and a "Next: …" button.
- **Taps:** the left and right 24% of the screen turn the page. The middle shows or hides the bars. A double tap in the middle zooms to 2× and back. Use separate recognizers, so side taps don't wait for a possible double tap.

### Pairing pages

In landscape, when the series is set to two pages:

- The first page stands alone, unless the user shifts the pairs.
- A page wider than 1.05 times its height is already a double page, and stands alone.
- **Blank pages:** the user can add an empty page before any page, to repair a scan that lost one. A blank page is as large as its neighbor and nearly white. It's stored for each file and never changes the file.
- A blank page that can't be paired isn't shown.

Write this in stage 2, as a function without interface code, and test it. The reader is built on its result from the first version: each position holds a list of one or two pages. Here `-(n+1)` stands for the blank page before page `n`, counting from 0:

| Pages | Wide | Blanks before | Result |
|---|---|---|---|
| 6 | – | – | `[0] [1,2] [3,4] [5]` |
| 6 | 3 | – | `[0] [1,2] [3] [4,5]` |
| 6 | – | 3 | `[0] [1,2] [-4,3] [4,5]` |
| 6 | – | 2 | `[0] [1,-3] [2,3] [4,5]` |
| 5 | 2 | 2 | `[0] [1,-3] [2] [3,4]` |
| 4 | 1 | 1 | `[0] [1] [2,3]` |
| 4 | – | 0 | `[-1,0] [1,2] [3]` |

If a wide page is discovered while the user is scrolling, wait until the scrolling stops before pairing again. The page on screen must not change.

### Vertical mode

- Pages are stacked with no gap, as wide as the screen but at most 768 points.
- Until a page loads, assume a width-to-height ratio of 0.7. When the real size of a page above the current one becomes known, adjust the scroll position, so what's on screen doesn't jump.
- Keep views from 0.6 screens above to 1.6 screens below. Side taps scroll 85% of a screen.

### Loading

- Load the page on screen first, then the next ones, then the previous ones.
- Draw ahead: in paged modes, 2 and 3 positions ahead and 2 back; in vertical, the next 3 pages.
- **Memory limit:** decoded pages may use 56 MB in total, counting width × height × 4 bytes, with pages in views and in the cache counted once. Read the image's size before decoding it. If the next page would pass the limit, drop the pages farthest from the screen first, then stop drawing ahead.
- Pages touching the screen are always drawn, even over the limit. This matters for tall pages: one of 9 million pixels takes 36 MB, so three drawn ahead would use over 100 MB.
- Keep the total yourself. `NSCache` treats its limit only as a hint. Empty the cache on a memory warning.
- Before you decode a page, check on the main thread that it's still wanted. Otherwise, quick page turning builds a long queue.
- Give each chapter and each layout a number. Ignore results that belong to an old number.
- A page that fails shows the reason and "Tap to try again".

### Bars

- **Top:** Close, title, "Blank page" (only when two pages are showing), Reading mode.
- **Bottom:** previous and next chapter, a page slider and "12 / 40". In `rtl`, the slider and the chapter buttons are mirrored.
- "Blank page" offers: add before page N, add between pages N and N+1, remove this blank page, and remove all.
- "Reading mode" offers: the three modes, one or two pages in landscape, "Use the defaults", and shifting pairs by one page. The menu says that the reading mode and the number of pages are saved for this series, and shifting only for this chapter or file.
- Hide the status bar, and keep the screen on if the setting says so.

---

## 10. Other screens

Five tabs, each with its own navigation: **Library, MangaDex, Files, Updates, Settings.**

### Library

Two sections of covers, most recent first:

- **Series:** MangaDex series, and folders added by hand from other places. A badge shows the number of new chapters.
- **Imported files:** everything in the `Manga` folder, automatically: groups, books, and one "Loose images" item. Folders shown here don't appear in Series too.

Buttons: Continue reading, Group files, Downloads. Holding an item offers: rename, ungroup, add to a group, delete from the iPad (always confirm).

### Groups

A group is an ordinary folder inside `Manga`, so the app, the upload page and Filza all show the same thing. Section 5 says when a folder is a group and when it's one book. Only groups are offered as a destination for files.

- **Choose files…** shows a checklist, then asks for a new or existing group.
- **Group by name…** finds files of the same series, shows the proposal with the number of files in each group, and moves them only after confirmation.
- A group's page has a large Continue button, "3 of 12 read" and the files with covers, in natural name order. "Edit group" offers: add files, rename, ungroup.
- Moving never overwrites: a second `N 2.cbz` becomes `N 2 (2).cbz`. Ungrouping never deletes a file.

To get a series name from a file name, follow these steps in order:

1. Remove the file extension.
2. Change `_` to spaces, and `.` too if there are still no spaces.
3. Remove `[…]`, `(…)` and `{…}`.
4. Cut from the volume or chapter mark onward: `v`, `vol`, `volume`, `t`, `tomo`, `c`, `ch`, `chapter`, `cap`, `capítulo`, `ed`, `edição`, `issue`, `parte`, `livro`, `book`, `n°` or `#`, followed by a number. The mark must start a word, and may have a dot or spaces before the number.
5. Cut at a dash followed by a number, when the number ends the name or another dash follows it: ` - 041 - …` or ` - 041`.
6. Remove a number at the end.
7. Trim spaces, dashes and dots.

Compare names without case, accents or punctuation. Suggest a group for 2 or more files, or for 1 if the group already exists.

| File | Series |
|---|---|
| `One Piece v03 (2020) [Group].cbz` | One Piece |
| `One_Piece_Vol._12.pdf` | One Piece |
| `Naruto - Capítulo 12 - O começo.cbz` | Naruto |
| `Turma da Mônica Jovem #45.cbz` | Turma da Mônica Jovem |
| `20th Century Boys 01.cbz` | 20th Century Boys |
| `[Scan] Berserk - 041 - Eclipse.cbz` | Berserk |
| `Berserk - 041.cbz` | Berserk |
| `Zone - 7 Days.cbz` | Zone - 7 Days |
| `Vagabond.v01.c003.cbz` | Vagabond |
| `Dr. Stone cap 5.5.cbz` | Dr. Stone |
| `Volt 3.cbz` | Volt |
| `Akira.pdf` | Akira |
| `001.cbz`, `Vol 1.cbz` | none |

### MangaDex and series page

- Search field, Popular/Latest switch, Languages button. Load more results while scrolling.
- Series page: cover, title, author, status, description (tap to expand), Continue or Start reading, Add to Library, Download… (next 5, next 20, all unread), a filter by language, and the chapters.
- Each chapter shows its title, language, group, date, page reached and download state. Swiping offers "Mark read" and "Read up to here".
- The last chapter list is saved, so library series open offline.

### Files

- **On this iPad**, **iCloud Drive**, **Send files from your PC**, and recently read files.
- In a folder: subfolders, books with size and progress, "Read the N images in this folder", and each image on its own row. Tapping an image opens the reader at that image.
- iCloud Drive is at `/var/mobile/Library/Mobile Documents/com~apple~CloudDocs`. Files not yet downloaded appear as `.name.cbz.icloud`; start the download with `startDownloadingUbiquitousItemAtURL:` and wait for the real file. "Import file…" opens Apple's document picker.

### Upload from a PC

The server runs **only while its screen is open**. The screen shows the address in large letters, the file being received, and the free space, and keeps the iPad awake. It also warns that anyone on the same Wi-Fi can add or delete files. The owner chose to have no password.

Listen on port 8080, or the next free one up to 8089. Close each connection after one answer.

| Request | Purpose |
|---|---|
| `GET /` | The page, in the app's language |
| `GET /api/list?path=` | `{"entries": [{"name","dir","size"}], "free": bytes}` |
| `POST /api/check?path=&name=&size=` | Would this upload be accepted? |
| `POST /api/upload?path=&name=&mode=` | File in the request body. `mode`: empty, `replace` or `keep` (both) |
| `POST /api/mkdir?path=&name=` | New folder |
| `POST /api/rename?path=&name=` | Rename; keeps the file extension |
| `POST /api/delete?path=` | Delete |

Errors are JSON with `error` and `message`: 400 name or empty file, 403 not allowed, 404 missing, 409 already exists, 415 file type, 422 damaged file, 507 no space.

Security and reliability, all required:

- Paths stay inside `Manga`: refuse `..`, names starting with `.`, and links that lead outside (compare real paths).
- Every `/api/` request needs the header `X-MangaPad: 1`. Other websites can't send it, so they can't delete files through the user's browser. Don't answer CORS requests.
- Accept only a numeric address, `localhost` or `.local` in the `Host` header.
- Write uploads to a temporary file in 64 KB pieces and rename them when complete. Never hold a file in memory. A 300 MB upload used under 20 MB.
- Remove unfinished files. Keep 30 MB free. Check that archives open and contain images, and that PDFs start with `%PDF-`.
- After an early error, read what the browser is still sending (up to 4 MB), or it will report a lost connection instead of your message.
- Don't let a closed connection end the app: set `SO_NOSIGPIPE`.

The page is one HTML file with no outside resources. It has drag and drop for files and folders, buttons for both, a queue with progress sent one file at a time, a question about files that already exist ("Replace", "Keep both", "Skip", with "do the same for the others"), folders, rename, delete with confirmation, and "Try again" for failures. It follows the PC's light or dark theme. It lists files it can't send, such as CBR, by name.

### Updates, Downloads, Settings

- **Updates:** new chapters found, "Check now", "Clear", and the time of the last check. The tab shows a badge.
- **Downloads:** in progress, failed with reasons, and stored by series. Swipe to delete.
- **Settings:** theme, app language, chapter languages, default reading mode, default for two pages in landscape, keep the screen on, data saver, automatic check, clear temporary pages, version and credits.

Chapter languages offered: pt-br, en, es-la, es, pt, ja, fr, it, de, ru, pl, tr, id, vi, ko, zh, zh-hk, uk, ar. At least one must stay selected.

### Themes

Gray levels from 0 (black) to 1 (white):

| Use | Light | Dark gray | Black |
|---|---|---|---|
| Background | 1 | 0.13 | 0 |
| Background of grouped lists | system | 0.10 | 0 |
| Cells and bars | 1 | 0.16 | 0.08 |
| Text | 0 | 0.93 | 0.90 |
| Secondary text | 0.45 | 0.66 | 0.62 |
| Read items | 0.67 | 0.45 | 0.42 |
| Lines | 0.80 | 0.26 | 0.18 |
| Pressed row | 0.85 | 0.24 | 0.18 |

Accent color: RGB 0.82, 0.27, 0.30 in light; 0.93, 0.38, 0.40 in the dark themes. The reader is always black. Changing the theme or app language rebuilds the tabs.

Every screen takes its colors and texts from one shared place from the first version on. No screen has a color or a text of its own.

---

## 11. Building on Linux

This works on 64-bit Ubuntu 24.04 with clang 18, and needs no Mac. Preparing the tools took about 14 minutes on 2 cores.

### Tools

| Part | Source | Commit that worked |
|---|---|---|
| SDK | `theos/sdks`, folder `iPhoneOS9.3.sdk` | `0222fd5413cf4b9af096f37b4621afa2688572f7` |
| libdispatch | `swiftlang/swift-corelibs-libdispatch` | `0c24308df108631e981a640ac47c4dd563689320` |
| libtapi | `tpoechtrager/apple-libtapi` | `2a5705470a92691520fa2ff589482ea6c4039740` |
| Linker (ld64) | `tpoechtrager/cctools-port` | `7c795a0577400813459beed403ac1399197cd9a5` |
| Signing | `ProcursusTeam/ldid` | `18255c55405ab1702d8677bf42018eadc76e0b87` |
| curl | `curl/curl` | `e84766b621302deca6061aa5687a24e73bfaabbe` |
| mbedTLS | `Mbed-TLS/mbedtls`, with submodules | `82e69999f91126589a28b70dd75b69fbcabe2711` |
| zlib | `madler/zlib` | `51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf` |
| libwebp | `webmproject/libwebp` | `4fa21912338357f89e4fd51cf2368325b59e9bd9` |

Build libdispatch, then libtapi, then cctools with `--target=arm-apple-darwin11` and paths to both. **LLVM's own linker doesn't work**: it no longer supports armv7. Don't commit Apple's SDK to a repository.

### Repairing the SDK stubs

Work on a copy, and change its `.tbd` files:

1. Remove `i386` and `x86_64` from the architecture lists. Otherwise the linker takes them for simulator files.
2. Create an empty stub for each library in `/usr/lib/system/` that `libSystem.B.tbd` mentions and the SDK lacks.
3. Add these to the exports of `libSystem.B.dylib`; the real system has them, but the stub doesn't: `_memchr _memcmp _memcpy _memmove _memset _memccpy _memset_pattern4 _memset_pattern8 _memset_pattern16 _strchr _strcmp _strncmp _bzero`.

### Compiler and libraries

```sh
clang -target armv7-apple-ios9.0 -isysroot <SDK> -fuse-ld=<path>/arm-apple-darwin11-ld ...
```

- **mbedTLS:** turn on `MBEDTLS_THREADING_C`, `MBEDTLS_THREADING_PTHREAD` and `MBEDTLS_PLATFORM_MS_TIME_ALT`. Turn off `MBEDTLS_NET_C`, `MBEDTLS_SELF_TEST` and `MBEDTLS_TIMING_C`. Supply `mbedtls_ms_time()` using `mach_absolute_time()`.
- **curl:** static, with mbedTLS, your zlib and the threaded resolver. Turn off every protocol except HTTP and HTTPS, and every other optional library.
- **libwebp:** compile only the decoder, with `-mfpu=neon`.
- **zlib:** compile your own; the SDK's version is too old for curl.
- Add this file, because clang expects it and iOS 9 has no such library:

```c
int __isPlatformVersionAtLeast(unsigned p, unsigned a, unsigned b, unsigned c){ (void)p; (void)c; return a<9 || (a==9 && b<=3); }
int __isOSVersionAtLeast(int a, int b, int c){ (void)c; return a<9 || (a==9 && b<=3); }
```

Compile the app with `-O2 -fobjc-arc -fobjc-exceptions`. Add `-Wshorten-64-to-32 -Wformat`, and fix every warning: this is where 32-bit mistakes show up. Link with `-Wl,-dead_strip -Wl,-sdk_version,9.3`. The SDK version must be stated, or the linker may guess a wrong one from the folder's name.

### App bundle

`Info.plist` needs: identifier `io.github.mangapad`, minimum system 9.0, device family 2 (iPad), capability `armv7`, all four orientations, `UIViewControllerBasedStatusBarAppearance` on, `NSAllowsArbitraryLoads` on, icons of 29, 40 and 76 points, and document types for CBZ (a declared type of your own), ZIP, PDF, JPEG, PNG and GIF.

Sign with `ldid -Iio.github.mangapad -S<entitlements>`. Entitlements:

```xml
<key>application-identifier</key><string>io.github.mangapad</string>
<key>platform-application</key><true/>
<key>com.apple.private.security.no-container</key><true/>
<key>com.apple.developer.icloud-services</key><array><string>CloudDocuments</string></array>
<key>com.apple.developer.icloud-container-identifiers</key><array><string>com.apple.CloudDocs</string></array>
<key>com.apple.developer.ubiquity-container-identifiers</key><array><string>com.apple.CloudDocs</string></array>
```

### Package

- Architecture `iphoneos-arm`, `Depends: firmware (>= 9.0)`, files owned by root, program with mode 755.
- **Compress with gzip only:** `dpkg-deb --root-owner-group --uniform-compression -Zgzip -b`. Old iOS tools can't read newer formats.
- `postinst`: create `/var/mobile/Documents/MangaPad/Manga` owned by 501:501, then run `su mobile -c uicache`. `postrm`: run `uicache` on removal.

### Test builds

Until stage 11, build the app under other names, so it installs beside the MangaPad the owner uses and can't touch its library:

| | Test build | Final build |
|---|---|---|
| App name | MangaPad Test | MangaPad |
| Identifier: bundle, package, signature and entitlements | `io.github.mangapad.test` | `io.github.mangapad` |
| Program folder | `/Applications/MangaPadTest.app` | `/Applications/MangaPad.app` |
| Data folder | `/var/mobile/Documents/MangaPadTest/` | `/var/mobile/Documents/MangaPad/` |

Keep all of them in one build setting. The final build must open the library left by version 1.3.0, and its version number must be higher than 1.3.0.

### Check every build

- `otool -hl` shows armv7, `PIE`, and `LC_VERSION_MIN_IPHONEOS` with version 9.0 and SDK 9.3.
- `ldid -h` lists a **SHA-1** hash. iOS 9 needs it.
- The program doesn't import `clock_gettime`, `getentropy`, `objc_alloc_init` or `objc_opt_class`.

---

## 12. Testing on Linux

You can run the real code of the first group of modules on Linux with **GNUstep** (`tools-make`, `libobjc2` and `libs-base`, runtime `gnustep-2.0`, which supports ARC) and libdispatch. Compile curl and mbedTLS for Linux in the same way.

| Test | How |
|---|---|
| MangaDex | A local server with **TLS 1.3 only** and answers shaped like the documentation. Use curl's `CURLOPT_CONNECT_TO` in test builds to redirect the addresses. Never test against the real site. |
| Certificates | The app's real certificate list must refuse the test server. |
| ZIP | Accents, ZIP64, a sparse file over 4 GB, junk at the start, cut, empty and missing files |
| Reader | A small stand-in for UIKit with only geometry and scrolling. Play 40,000 random taps, drags, rotations, mode changes and blank pages, with slow and failing pages. Check that no page is lost, stuck or out of range, and that rotation keeps the page. |
| PDF shortcut | A stand-in for the CGPDF functions on top of `qpdf`, with about 30 small PDFs: plain scan, OCR text, text on top, line on top, CMYK, PNG, mask, rotated, cropped, flipped, inverted, clipped, broken |
| Groups | The table in section 10, plus moving, renaming and ungrouping while progress is kept. Folders with only images, only books, both, subfolders, and nothing |
| Page pairing | The table in section 9 |
| Series options | Two series with different choices keep them after a restart; a changed default doesn't touch them; "Use the defaults" clears them; renaming, grouping and ungrouping keep them; a `state.json` from version 1.3.0 still loads |
| Request limiter | A simulated clock with many downloads and an open chapter: never more than 35 page-list requests in any 60 seconds, and the chapter doesn't wait behind downloads |
| Memory limit | Tall pages of up to 9 million pixels in vertical mode: the total stays under 56 MB, except for pages touching the screen |
| Server | Every request, `..`, links, wrong `Host`, missing header, interrupted upload, 300 MB file, 30 requests at once |
| Upload page | A real browser, such as Chromium with Playwright |

**Run part of the tests in 32-bit.** The iPad is a 32-bit device, and normal Linux tests are 64-bit, so they can't notice numbers that no longer fit. Compile the C code (at least `MRZip` with zlib) with `-m32` and run its tests again. Try the same with GNUstep and the other modules. If GNUstep can't be built in 32-bit, tell the owner and rely on the compiler warnings in section 11 for those.

**Break the code on purpose once** to confirm that each random test can fail.

Linux tests can't check how screens look, real speed, ImageIO, PDF drawing or iCloud. Ask the owner to check those.

---

## 13. Work plan

| Stage | Build | Done when |
|---|---|---|
| 1. Tools | Section 11, with a test app that shows an empty window | The checks in section 11 pass; **on the iPad:** it installs beside MangaPad and opens. Don't go on until it does |
| 2. Core | Models, storage, series options, ZIP, network with both limiters, MangaDex, page providers, page pairing, the shared list of texts in two languages | Linux tests pass, and the C code also in 32-bit |
| 3. First version | Tabs, search, series page, Settings, and a reader with three modes and the memory limit. Shared colors for the three themes and both languages from the first screen on | **On the iPad:** covers appear, a chapter reads smoothly, and two series keep different reading modes |
| 4. Offline and updates | Downloads, check for new chapters | Tests pass; a downloaded chapter opens with Wi-Fi off |
| 5. Own files | Files tab, iCloud, "Open in…", covers, image rows | **On the iPad:** a CBZ opens from each place |
| 6. Upload | Server and page | Hostile tests pass; the owner sends a folder from the PC |
| 7. Look | Review of every screen in the three themes and two languages | The owner finds all text readable in each theme |
| 8. PDF | Drawing, direct JPEG, saved pages | PDF tests pass; **on the iPad:** pages turn at a good speed |
| 9. Library | Two sections, groups | Tests pass; the owner groups files and keeps progress |
| 10. Two pages | Two pages in the reader, blank pages, drawing ahead, and the choice of one or two pages for each series | Random test passes; **on the iPad:** two series keep different choices |
| 11. Delivery | Final names, README, license (MIT), setup and build scripts, tests | A clean copy builds with two commands; **on the iPad:** the final build opens the library of version 1.3.0. Ask the owner to copy `state.json` first |

### What the owner has confirmed so far

- **Works on the iPad 2:** opening, MangaDex covers, smooth reading, uploading from the PC, themes, PDFs, PDF covers, and two pages with PDFs.
- **Was too slow in version 1.2.0:** loading PDF pages. The three measures in section 8 were the answer.
- **Not confirmed yet in version 1.3.0:** the new PDF speed, blank pages and groups. They pass the Linux tests.

---

## 14. Known traps

1. **`memcpy` and similar are "undefined" when linking.** The SDK stub is incomplete, not your code. See section 11.
2. **A view controller must not be released on a background thread.** Don't capture the reader strongly in decoding blocks. Use weak references and plain functions.
3. **Setting `contentOffset` calls your scroll delegate at once.** Use a flag to ignore it while you're laying out, or rotation will jump to another page.
4. **Changing mode or rotating while pages are decoding** leaves blurry pages, because they were decoded for the old size. Number each layout and drop old results.
5. **Shortening long file names can cut off `.cbz`.** Shorten the name, never the extension. The limit used is 180 characters.
6. **File names on the iPad use decomposed accents.** Normalize before you compare names.
7. **`accept` gives sockets that inherit non-blocking mode on iOS.** Set them back to blocking.
8. **Stopping the server:** closing the listening socket may not wake its thread. Use a pipe and `poll`.
9. **curl obeys proxy variables** such as `HTTPS_PROXY`. Clear them in local tests.
10. **"Couldn't communicate with a helper application" in the iCloud picker** is a fault of some iOS 9.3.5 jailbreaks, not of the app. The tweak [FileProviderSandboxFix](https://github.com/Hedge-funds/FileProviderSandboxFix) solved it on the owner's iPad. Offer the PC upload as another way.
11. **MangaDex may ask for a browser check.** Explain it and stop there.
12. **Large queues:** keep the ids of waiting downloads in a set. Searching a list for each row gets slow with 1,000 chapters.
13. **A test that passes on 64-bit Linux can still fail on the iPad.** Look first for sizes, offsets and times kept in `NSInteger` or `long`.
14. **A test build with the final identifier replaces the owner's app.** Check the names in section 11 before you deliver a `.deb`.

---

## 15. Final checklist

- [ ] Every item in the feature table works, or the owner knows that it doesn't.
- [ ] All Linux tests pass from a clean copy.
- [ ] The build checks in section 11 pass.
- [ ] Every text exists in English and Portuguese.
- [ ] Deleting always asks first; moving never overwrites.
- [ ] Each series keeps its own reading mode and its choice of one or two pages.
- [ ] The final build uses the final names and opens the library of version 1.3.0.
- [ ] MangaDex and the scanlation groups are credited in the app.
- [ ] The licenses of curl, mbedTLS, libwebp and zlib are included.
- [ ] The README explains how to install, build and test.
- [ ] The owner has a list of what still needs checking on the iPad.
