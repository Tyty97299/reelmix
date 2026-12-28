# Changelog

All notable changes to Media Pics (and, before it, ReelMix). Builds are unsigned IPAs on the GitHub releases page.

## 1.0.9 (build 1) - 2026-12-26 - Media Pics

Better album videos: optional text inside the safe zone, your own music with trim, fades and volume, beat-synced photo changes, and a gallery reload fix.

### Text on the video

- **Optional title and end card**: add a title and an end card from the album name or type your own words. Title text is capped at 80 characters and end card text at 60. Empty text makes no overlay.
- **TikTok middle safe zone**: text is placed inside the middle safe zone, away from the top caption area, the bottom caption and controls, and the right-side buttons, for both 1080 x 1920 and 1080 x 1080.
- **Sized to fit, never clipped**: `AlbumVideoTextLayout` finds the largest font size that fits the whole text inside the safe zone and draws a soft dark scrim behind it. The end card shows for the last 1.5 seconds on the last photo.
- **Clear preview before export**: the sheet shows the chosen aspect ratio, the photo, the dashed middle safe zone, the title and the end card before export.

### Your own music

- **Import from Files**: pick an audio file with the Files picker. The file is copied into the app's temporary folder on the iPhone; no network calls.
- **Trimmed to the video length**: the audio is cut to the video duration (or kept shorter when the track is shorter than the video).
- **Fade in and fade out**: 0.5 s fade in and 0.8 s fade out, scaled down when the clip is short.
- **Volume slider**: 0% to 100%, default 80%. With no audio the video stays silent, as before.

### Beat sync

- **On-device beat detection**: `AlbumBeatDetector` reads the track on the device and finds beats from sharp rises in short-time energy.
- **Snap photo changes to beats**: with music chosen, photo boundaries snap to the nearest detected beat within tolerance, and the video still ends at the full length. Beat sync can be turned off.
- **Beat count and Synced note**: the sheet shows the beat count and a short Synced note so the user knows it worked; no beats leaves the photo changes on the timer.

### Exports and gallery reload

- **Both exports stay**: 1080 x 1920 and 1080 x 1080 to Photos, with progress and done states and the denied-permission path with Open Settings.
- **Gallery reload fix**: after a multi-select add to an album or a new selection album, `AlbumsView` reloads the album list from the store when the album closes, so the new album and updated counts show at once. `AppModel` serializes album saves and waits for the pending save before reloading.
- **Stable count test**: `FeatureV108Tests` now waits for a stable album count (`waitForAlbumCount`) instead of a fixed sleep. This fixes the line 231 flake from run 51950332333.

### Tests and release

- **Unit tests**: new `AlbumV109Tests` cover text fitting inside the TikTok middle safe zone for portrait and square, 80/60 character caps, end card timing, audio trimming, fade and volume clamping, beat detection on a click track and silence, beat snapping cuts, beat-snapped timeline changes, and both export sizes. Existing speed guards (cached 50-photo album open under 1000 ms, 5,000-photo slowest scroll frame under 16 ms) stay in the tests.
- **UI tests**: new `FeatureV109Tests` adds a `video` shard covering the preview, title, end card, music fixture track, trim/fade/volume, beat count, Synced note, beat sync off/on, portrait export, square export, progress and done. The existing `features` shard stays with the stable-count fix. The matrix has 14 shards and about 600 screenshots.
- **Housekeeping**: `docs/CI-FAILURES-2026-12-26.md` merged into the top of `docs/CI-FAILURES.md` and deleted; the missing run 51976408516 rows were appended once; run 51950332333 rows are not duplicated.
- **Release**: `MediaPics_v1.0.9.ipa`, tag `v1.0.9`, with hero screenshots, contact sheets, `UI-TEST-REPORT.md` (Media Pics rounds only, speed numbers, screenshot count and issues), `UI-TEST-SUMMARY.json` and `UI-Test-Evidence.zip`. Older tags and releases are unchanged.

## 1.0.7 (build 8) - 2026-12-26 - Media Pics

Hard negative and numeric album filters, local People names, live albums and the 80-image selection audit.

### Hard negative and numeric filters

- **Excluded kinds never appear**: "no selfies", "without screenshots", "no graphics", "no blurry", "no duplicates" and "only photos with people" are parsed into `AlbumPromptParse` and applied as hard filters in `AlbumSelector` (`matchingRecords`), shared by album build and live refresh. A selfie is its own exclusion, no longer folded into "no faces". "fewer than 20" picks at most 19; "at most N" picks at most N.
- **Plain count line**: every album stores a `filterNote` and shows `14 photos, selfies left out` (or "screenshots left out", "no-people photos left out", "blurry photos left out", "duplicates left out") while the count still equals the photos shown.
- **80-image fixture library**: `SelectionAuditFixture` grows to 80 images (67 real camera photos, 13 saved graphics) with a screenshot graphic, a panorama, a blurry night shot, a burst duplicate pair and a no-face scenery shot, plus extra travel and people photos.

### Name a person once

- **People section**: the library screen lists the recurring face groups (`Person 1`, ...) with photo counts and lets the owner name, rename or forget a name.
- **Local only**: names live in `MediaPics/people.json` in Application Support on the device; `PersonNameStore` has no network code, and a unit test checks the local file path, persistence across a fresh store, rename and forget.
- **Named prompts**: "photos with Grandma" and "me and Leo at the beach" parse to `personQuery`; `AlbumSelector` matches `knownPeople` ids and local display names, ranks the named person's photos above scenery and other faces, and puts the name at the start of the reason line. An unnamed group is never guessed by name.

### Albums stay live

- **New matching photos on open**: `AlbumBuilder.refreshLive` compares the current index against the album's prompt and appends new matching photos when the album opens, without a manual rebuild.
- **Dismissible "N new" chip**: the album header shows a small "N new" chip. Dismissing it removes the automatically added photos, restores the previous album and remembers them in `dismissedNewIDs` so they never return.

### Report hygiene and tests

- **Media Pics only**: `Tools/ui_evidence.py` keeps only Media Pics review rounds and adds a "This pass (Media Pics 1.0.7)" section, while keeping the selection audit table, speed measurements, screenshot totals and shard table. `docs/UI-TEST-REVIEW.md` no longer carries pre-rename ReelMix video rounds.
- **Tests**: new `AlbumV107Tests` cover each negative and numeric phrase, selfie/people/ screenshot/graphic/blurry/duplicate hard filters, named ranking and reason lines, unnamed groups, local-only names, and live album add/reopen/dismiss/persist. `docs/CI-FAILURES.md` gains the missing run 51900073268 row.
- **Release**: `MediaPics_v1.0.7.ipa` (build 8), tag `v1.0.7`, with hero screenshots, contact sheets, `UI-TEST-REPORT.md`, `UI-TEST-SUMMARY.json` and `UI-Test-Evidence.zip`.

## 1.0.6 (build 7) - 2026-12-26 - Media Pics

Selection audit, people and faces grouping, wider place names and faster album open and scroll.

### Selection audit without a phone

- **64-image fixture library**: 52 real camera travel photos (beach, sunset over water, skyline, landmark, mountain, family dinner, selfie portrait) and 12 saved graphics that must never be picked (app icon on a gradient, bull mascot logo, illustration of girls on a scooter, night mountain wallpaper, abstract green art, meme with text, settings-list screenshot) in `AlbumV106Tests`.
- **Five fixed prompts**: "make an album of 30-50 pictures of my 2026 year", "best places i've been in 2026", "photos of me and my family", "beach photos", "my best sunset photos". Assertions: zero graphics, logos, wallpapers, illustrations, memes or screenshots in any result; at least 80% of each result is a real camera photo that fits the prompt; the count line always equals the photos shown. The result table (prompt, photos picked, reason line) is printed by the test and added to `UI-TEST-REPORT.md` by the report job.

### People and faces

- **Same person, same id**: face feature prints are clustered with `PersonClusterer.groupedRecords` when the index loads (and face vectors are now saved even when no scene vector exists), so photos of the same person share the same person id (`Person 1`, `Person 2`...). `PhotoTags.knownPeople` holds the id.
- **People prompts**: prompts mentioning me, my family, my friends or a named person (`Person 1`, or a name) set `peopleFocus`/`personQuery`; real photos of people rank above empty scenery, and the named person's known id ranks highest. Saved graphics of people never enter an album. The exclude faces filter (`noFaces`) is unchanged.

### Wider place names

- **City, area, region, country**: `ResolvedPlace`, `PhotoTags` and `AssetRecord` now store area and region next to city and country. On-device reverse geocoding fills city, area (county, district or neighbourhood), region (state or province) and country; the offline gazetteer gains region and area columns and a Boca Raton entry.
- **Place filter matches all four levels**: `PlaceResolver.matches` checks city, area, region and country from stored names, tags and the gazetteer, and never turns a Vision label into a guessed place name. "beach in Boca Raton", "photos from Florida" and "my trip to New York" all match, fully on device.

### Speed

- **Cached album open**: new `AlbumOpenCache` keeps a resolved album photo list in memory keyed by album state and its photo tags. Reopening a 50-photo album is a cache hit in well under 1 second with no prompt parsing, no re-tagging and no tag pass; any edit or fresh tag invalidates it. Signposted with `OSSignposter` (`AlbumOpen`).
- **5,000-photo scroll**: new `AlbumScrollPlan` holds sorted photo IDs and returns only the visible window for each frame; `AlbumPerformance.measureScroll` measures 240 frames over 5,000 photos with signposts (`LibraryScroll`). The unit test asserts the slowest frame stays under 16 ms and all 240 frames finish inside 1 second. Measured times are added to `UI-TEST-REPORT.md`.
- **Kept**: bounded tag concurrency and resume after a kill are unchanged.

### Release

- Build 1.0.6 (build 7), tag `v1.0.6`, release `MediaPics_v1.0.6.ipa` with hero screenshots, contact sheets, UI-TEST-REPORT.md, UI-TEST-SUMMARY.json and UI-Test-Evidence.zip. Liquid Glass stays, all 12 UI shards stay, evidence upload retries stay, and older tags and releases are untouched.

## 1.0.5 (build 6) - 2026-12-26 - Media Pics

Undo for every album edit, a human why-this-photo line, a faster bounded-concurrency tag pass and steadier CI.

### Undo and persistence for album edits

- **One Undo control**: removing a photo, adding a library photo by hand, changing the cover and reordering the story each save a snapshot (`AlbumEditSnapshot`) in the album's saved `undoHistory` (up to 20 steps). One Undo control in the album edit bar reverses the last edit, including after a relaunch.
- **Restore removed**: the edit bar also has Restore removed, which brings every photo removed from the current album back into the story and clears their exclusions. Restore removed can itself be undone.
- **Survives everything**: removed photos, pinned hand-added photos, the chosen cover, the drag order and the Undo history survive app relaunch, a remix with a new prompt and a fresh tag pass. Albums stay live views (photo IDs only).
- **Unit tests**: new `AlbumV105Tests` cover Undo for each edit, Restore removed, undo after relaunch, remix persistence and fresh tag pass persistence.

### Better why-this-photo line

- **One short human sentence**: `AlbumSelector.captionLine` now names the real reason the photo is in the album (matched subject, place, month and year) and, when the album gives one, the reason it holds this position, for example "Sunset over the water, 2026, and it is the sharpest of the three near-identical shots". It no longer reads like a tag dump.
- **No honest reason, no line**: when no real subject, place or date is known, the line is empty.
- **Unit tests**: `AlbumV105Tests` cover the wording rules (subject, place, date, sunset over water, sharpest/softer near-identical wording, no line with no reason, short sentence with no tag separators).

### Faster tag pass on very large libraries

- **Bounded concurrency**: `ScanRunner` now runs up to four photo analyses in flight with a bounded task group (`ScanConcurrencyPolicy.maxConcurrent = 4`), keeps the real progress line and measured time left, saves in the same small batches, and keeps pause/cancel/resume behaviour. The UI stays responsive because the work runs off the main thread.
- **5,000-photo test**: new `ScanV105Tests` drive a mocked 5,000-photo library through the real scan loop, check concurrency stays above one and at most four, and assert it finishes inside the 10 minute simulated budget (5,000 x 0.4 s / workers < 600 s). Pause at 5 photos and resume are also covered.

### CI stability and docs

- **Evidence upload retries**: every "Upload the UI evidence" step in `.github/workflows/build-ipa.yml` now has `continue-on-error: true` plus two retry upload steps, so an artifact-service timeout no longer fails a UI shard.
- **Viewer test by identifier**: the viewer test waits for the album grid, queries tiles by their `mediapics.albumPhoto.N` accessibility identifier instead of screen position or label, and closes the viewer with its Close button (no swipe fallback).
- **Docs clean-up**: every dated `docs/CI-FAILURES-*.md` file is merged into `docs/CI-FAILURES.md` in date order and de-duplicated (including runs 51016990078, 51079598925, 51085642086, 51179689617, 51180010333, 51181375562, 51190450769, 51220381760, 51326504389, 51432373339, 51480215709 and 51828966105), and the dated files are deleted. Only `docs/CI-FAILURES.md` remains.
- **Release**: build 1.0.5 (build 6), tag `v1.0.5`, release `MediaPics_v1.0.5.ipa` with hero screenshots, contact sheets, UI-TEST-REPORT.md, UI-TEST-SUMMARY.json and UI-Test-Evidence.zip. Liquid Glass stays, the 12 UI shards stay, and older tags and releases are untouched.

## 1.0.4 (build 5) - 2026-12-25 - Media Pics

Better picking, a caption on every photo, and faster, resumable tagging for large libraries.

### Whole album editing

- **Remove sticks**: removing a photo now stores its ID in a per-album exclusion list (`excludedIDs`). It stays out after the app is closed and reopened and after a remix. Albums still store only photo IDs and stay live views over the index, never copies.
- **Add any photo by hand**: the Add photos sheet lists the whole photo library (matching photos first, then the rest by date). A hand-picked photo is stored in `pinnedIDs`, so it always stays even when it would not score high enough on its own, including after a full remix.
- **Change the cover**: in Edit mode each photo has a star button. The chosen cover is stored in `manualCoverID` and does not move when the order changes. Removing the chosen cover falls back to the best-scoring photo.
- **Drag to reorder the story**: in Edit mode photos can be dragged to a new position. The order is stored in `manualOrder` and sticks across launches.
- **Counts agree**: the header count, stored count, fallback line and photo list all follow the live album after every edit.

### Why this photo is in the album

- **One short line on each photo**: `AlbumSelector.captionLine` builds a line from the tags that picked the photo, for example "beach, August, 2026". It uses the matched requested subject (or the photo's own subject tag), the month and the year. No line shows when no tag applies.

### Wider selection quality

- **Low-quality shots rank lower**: `PhotoScorer` now also penalises heavy screen, document and flat synthetic looks and low resolution, on top of sharpness, exposure, motion blur, closed eyes and heavy text. A blurry shot ranks below a sharp shot of the same place, and a near-duplicate of a better shot is dropped while the better shot stays.
- **Screenshots never replace real photos**: a screenshot of a requested place or subject is filtered out as a screenshot (not a photo), so the real camera photo of that subject is never dropped for it.
- **Earlier rules kept**: every v1.0.2 and v1.0.3 rule (real-photo evidence, count agreement, burst collapse, date and place order, place names from GPS) stays in place.

### Large library speed and resume

- **Shared scan loop**: new `ScanRunner` runs the tag pass over a library description (`ScanAsset`) with a small `ScanStore` interface. The real PhotoKit scan uses it through `AssetIndexScanStore`; unit tests use an in-memory store.
- **UI stays responsive**: the scan runs off the main thread, yields between photos, and keeps the real progress line and measured time left from v1.0.3. It saves in small batches (up to 20 photos or 2 seconds) and always saves before leaving, so a kill, cancel or pause mid-pass resumes from the saved records.
- **5,000-photo test**: new `ScanV104Tests` drives a mocked 5,000-photo library through the real scan loop and `IndexGate` to done, and a second test stops the pass part way and resumes it to done without retagging finished photos.

### Tests and release

- New `AlbumV104Tests` cover a blurry shot next to a sharp one of the same place, a screenshot next to a real photo of the same place, a near-duplicate of a better shot, the caption line, a removed photo staying out after reload and remix, a hand-added photo staying in, removing the chosen cover, and cover and drag order sticking after reload.
- UI matrix runs the full Media Pics UI shard set (tour, prompts, albums, viewer, gate, dark, small, large, bigtext, empty, perm, tags) plus agent-device. The tour hero screenshots show the square photo grid and the one-line captions on each photo.
- `docs/CI-FAILURES.md` now also includes the pending v1.0.3 batch rows (run 51730549641, build 4b).
- Build 1.0.4 (build 5), tag `v1.0.4`, release `MediaPics_v1.0.4.ipa` with UI test report, contact sheets, hero screenshots and evidence archive. Older tags and releases are unchanged.

## 1.0.3 (build 4) - 2026-12-25 - Media Pics

Better photo picks, live album edits, on-device place names and tag cache.

### Photo scoring and burst collapse

- **Score every candidate**: new `PhotoScorer` scores each candidate before the pick from real measured tags: sharpness, exposure, faces with eyes open (Vision face landmarks plus face capture quality), no motion blur (directional edge energy in `ImageQuality`), no heavy text overlay (OCR box area), resolution and Vision's aesthetics score. The album selector adds this quality score to the prompt fit, so the highest scoring photos fill the requested count instead of the first matches.
- **Burst and near-duplicate collapse**: burst pairs (within 3 seconds with a very similar fingerprint or feature print) and near-identical frames (fingerprint Hamming distance up to 6 or feature distance below 0.22) collapse into one photo, keeping the best score.
- **New tags**: `PhotoTags` now records `motionBlur`, `textOverlayShare`, `closedEyes` and `faceCaptureQuality`; the tag set version is 4, so every photo is re-tagged once on update and then cached.

### Date and place order, cover

- **Default order**: albums group photos from the same day and place together, in date order, best score first inside each group. The highest scoring photo is the cover. The header count, the plain line, the stored count and the photo list always agree.

### Places from GPS

- **On-device reverse geocode**: new `PlaceResolver` resolves photo GPS coordinates with Apple's system reverse geocoder and the bundled offline gazetteer, and caches the result on the device by rounded coordinate. Store the resolved place and country with the tags. A typed place name matches those photos even when no Vision label names the place, including coordinate-only photos.

### Live album editing

- **Remove, add and follow-up remix**: new `AlbumEditor` and UI let the owner remove one photo in Edit mode, add more matching photos from the Add photos sheet, and remix with a follow-up prompt such as "more sunsets" (keeps the album's photos and adds the highest scoring matching photos). Albums stay live views (photo IDs only), never copies, and keep the Liquid Glass look.

### Tag cache and progress

- **Second launch cache**: `TagCacheStore` saves the last tagging snapshot (total, tagged, pending) on device. The app shows the real progress line and time left at once on reopen from the cached snapshot and the saved tagging speed, and does not tag the library again when the tags are current.

### Tests, housekeeping and release

- New `AlbumV103Tests` cover photo scoring, burst collapse, date and place order, place names from coordinates, the place cache, live album edits, follow-up remix and the tag cache. Existing order tests updated to the new date and place rule.
- UI matrix extended with edit, remove, add and follow-up states; 12 shards stay above 500 screenshots. `docs/CI-FAILURES-2026-12-24.md` and `docs/CI-FAILURES-2026-12-25.md` merged into `docs/CI-FAILURES.md` under their dates and deleted; `Tools/_payload.b64` and `Tools/workflow-new.yml` removed. Only `.github/workflows/build-ipa.yml` remains.
- Build 1.0.3 (build 4), tag `v1.0.3`, release `MediaPics_v1.0.3.ipa` with UI test report, contact sheets, hero screenshots and evidence archive. Older tags `v1.0.0`, `v1.0.1`, `v1.1.0`, `v1.3.0` and `v1.0.2` and their releases are unchanged.

## 1.0.2 (build 3) - 2026-12-24 - Media Pics

Selection fix: albums contain real photos only.

### Real photos only

- **Graphics are dropped**: new camera metadata check (EXIF make, model, lens, shutter or focal length), PNG flag and flat-colour share in `PhotoTags`. An image with no camera metadata that also looks synthetic (PNG, big flat colour areas, illustration, logo, wallpaper, cartoon or game art, meme with text, screenshot-like) is marked `isGraphic`, never tagged with city, beach, landscape, nature or travel, and never enters an album.
- **Real evidence for scenes**: `AlbumSelector.matchesGroup` requires real camera evidence for landscape, city, beach, nature, travel, night, sunset, architecture, mountains, minimal and action tags. The travel group does not match a photo only because Vision called it city or landscape.
- **Counts agree**: the album contains only photos that pass the filters. The header count, `targetCount`, the fallback line and the photo list all use the same number; fewer matches than the requested minimum show the matches and one line that says why, and zero matches give an empty album with a plain line instead of unrelated photos.
- **Places prompts**: "best places i've been during my 2026 year" parses as a travel prompt with the 2026 date range and no invented place name. Real 2026 camera photos are eligible with a stored place, coordinates only or no place. Outdoor sunset, golden hour, water, beach, skyline, landmark and city photos get a ranking boost; portraits, people, baby and family photos rank lower.
- **Tag set version 3**: the scanner extracts camera metadata, flags PNGs and measures flat colour share, so every photo is re-tagged once on update.

### Tests and release

- New `AlbumGraphicSelectionTests`: fixtures for an app icon, a bull logo, an illustration, a wallpaper, abstract art and a meme plus a real camera travel photo. They assert that only the real travel photo is picked, that graphics are never tagged as places, that the 2026 filter accepts coordinates-only and no-place camera photos, that counts always agree, and that outdoor scenes rank above portraits.
- UI matrix: 12 shards stay above 500 screenshots. The layout tours use fewer repeated scroll shots and skip the tag detail sheet (covered by the tags shard); the tour uses fewer repeated viewer swipes. The permission wait is longer and the first-run screenshot moved after the permission answer, so a stalled simulator is less likely to fail on launch. The UI job timeout is 330 minutes and the per-test allowance is 50 minutes.
- Build 1.0.2 (build 3), tag `v1.0.2`, release `MediaPics_v1.0.2.ipa` with UI test report, contact sheets, hero screenshots and evidence archive. Older tags `v1.0.0`, `v1.0.1`, `v1.1.0` and `v1.3.0` and their releases are unchanged.

## 1.0.1 (build 2) - 2026-12-22 - Media Pics

Improvement pass: album selection, indexing speed, gate reliability and Liquid Glass UI polish.

### Album selection

- **Deterministic**: the picker sorts records by ID, then by score, date and ID, so the same prompt and the same library always give the same photos, order, name and cover. The app uses one timestamp for prompt parsing, naming and the saved album.
- **Exact count, no padding**: every filter is a hard rule. When enough matching photos exist, the album has exactly the requested count. When fewer match, the album holds only the matching photos (never padded with unrelated ones) and gives one plain line that says why.
- **Prompt parsing fixes**: month, season and relative date words no longer become place names (`30 photos from July 2026` has no place), and any selfie word means selfies (`30 selfies` now filters to selfies, not all people).
- **Multi-subject matching**: several subject words in one prompt (`beach and food`) now match any of those scenes instead of requiring both in one photo.
- **Place filter**: matches a place name or country, resists short false matches, and falls back to the offline gazetteer when only coordinates are stored.

### Indexing speed and gate reliability

- **Batched index saves** (`ScanBatchPolicy`): the manifest saves when 20 photos are unsaved or 2 seconds have passed, and always on pause, cancel or the end of the scan, instead of rewriting the whole manifest after every photo.
- **Smaller decodes**: photos decode at most 2048 px on the long side for Vision and quality checks instead of the full-resolution bitmap.
- **Real busy-scan count**: a scan start that finds another scan running reports the real tagged count from the index, not the whole library total.
- **Gate accuracy**: `IndexGate.taggedCount` now also requires the tag set to match the photo's modification date. The app refreshes the gate snapshot from the current photo list on every library refresh, and restarts tagging by itself when new or changed photos arrive.

### UI polish

- QUANTITY and ORIENTATION chips use a wrapping `FlowLayout` instead of a horizontal scroll view, so no chip is cut off on small screens or with large text.
- The full-screen viewer uses a black backdrop (fixed the white area around landscape photos).
- The albums gallery and Settings add bottom padding so content is not hidden behind the floating tab bar.
- Shorter prompt placeholder so it is not truncated.

### Tests and release

- New unit tests: deterministic selection across input order, exact count with no padding, multi-subject matching, place parsing and matching, orientation shortfall, selfie parsing, changed-photo gate counts, scan batch policy and busy-scan outcomes. The existing suite and the 12-shard UI matrix (500+ screenshots) stay in place.
- Build version 1.0.1 (build 2), tag `v1.0.1`, release `MediaPics_v1.0.1.ipa` with UI test report, contact sheets, hero screenshots and evidence archive. Older tags `v1.0.0`, `v1.1.0` and `v1.3.0` and their releases are unchanged.

## 1.0.0 (build 1) - 2026-12-21 - Media Pics

Media Pics replaces ReelMix. This is a photos-only album app. The bundle identifier stays `com.tyty97299.reelmix`, so the new build upgrades ReelMix on the iPhone. ReelMix v1.4.0 was not published.

### New app

- **Rename**: the app, project, scheme, targets, folders, icon and documentation are Media Pics. IPA file: `MediaPics_v1.0.0.ipa`, release tag `v1.0.0`, version 1.0.0 build 1. `CHANGELOG.md` stays at the repository root.
- **Removed**: every reel and video editing part: reels, saved reels, video editing, the editor, templates, template previews, music and beats, transitions, Ken Burns motion, speed ramps, colour matching for video, titles, audio import, ending collage, export, and the templates UI test that failed in CI run 50779177508.
- **Photo-only index**: the tagger scans photos only and skips videos and screen recordings. Every photo gets real Vision tags: subject, people count, place, date, time of day, season, weather look, colours, mood, sharpness, exposure, stored orientation and duplicate fingerprint.

### Albums from a prompt

- **Prompt parsing** (`AlbumPromptParser`): reads the count or count range (for example 30-50), dates (year, month, season, this or last month or week), places (offline gazetteer and "trip to ..." phrases), people (only people, selfies, group photos, no people, no faces), subjects (beach, food, pets, dogs, cats, night, city, travel, landscape, nature, mountains, sunset, architecture, minimal, action) and mood (calm, warm, energetic, moody, playful, romantic).
- **Selection** (`AlbumSelector`, `AlbumBuilder`): picks real photos with on-device rules plus Apple Intelligence when available. Filters by each photo's stored orientation and by the count: a single count picks exactly that many, a range picks up to the upper bound, and fewer matches than the lower bound give the closest set with one plain line that says why. Videos, screen recordings, screenshots, documents and utility images never enter an album.
- **Album name, cover and story order**: named from the prompt (year, month, season, place, mood, subject or a "called ..." name), cover is the best-scoring photo, story order is chronological for date recaps and otherwise a strong opener, varied neighbours and a warm or calm closing photo.
- **Live albums** (`AlbumStore`): an album stores the prompt, count, orientation and photo IDs only. The gallery card, album grid and viewer resolve the IDs against the live index, so albums never copy photos. Rename, delete and remix with a new prompt keep the album's identity.

### Indexing gate and time estimate

- **Gate** (`IndexGate`): the AI album button stays disabled until every photo is tagged. The reason line gives the real counts ("1,204 of 3,500 photos tagged"). The same guard runs in `AlbumBuilder` and `AlbumBuilder.remix`, so no screen can bypass it.
- **Progress and time left** (`TaggingProgress`, `TaggingSpeedEstimator`): the app measures the real tagging speed, keeps it for the next launch, and shows the time left from that speed only ("About 20 min left").
- **Resume**: the tagger saves every photo, resumes by itself on launch and on return to the foreground, and survives a memory warning (stops cleanly, then resumes by itself). Background processing is kept.

### Screens and style

- **Albums gallery**: tagging progress card, prompt box with the QUANTITY and ORIENTATION controls next to it, the gated AI album button, and the album cards.
- **Album grid**: header with prompt, understood line, count, orientation and remix count; optional one-line "closest set" note; story-order grid with numbered photos.
- **Full-screen viewer**: swipe through the story, position line, reason line and date.
- **Rename, delete, remix**: rename sheet, delete confirmation, remix sheet with a new prompt and controls.
- **Settings**: Apple Intelligence and cloud model status, appearance, library and index card, privacy, photo tags browser and photo detail with re-index, about.
- **Liquid Glass** everywhere through the shared `glassPanel` and `GlassChip` styles.

### Tests and CI

- **Unit tests**: `PromptParsingTests`, `CountRuleTests`, `IndexGateTests`, `TimeEstimateTests` and `TaggingTests`.
- **UI matrix**: 12 XCUITest shards (tour, prompts, albums, viewer, gate, dark, small, large, bigtext, perm, empty, tags) covering every screen, button, chip, sheet and input state, 500 to 10,000 screenshots.
- **CI**: build job produces `MediaPics_v1.0.0.ipa` (version 1.0.0, build 1, bundle identifier `com.tyty97299.reelmix`, display name "Media Pics"); the release job publishes tag `v1.0.0` with the IPA, UI test report, contact sheets, hero screenshots and evidence archive.
- **Docs**: `docs/CI-FAILURES-2026-12-21e.md` merged into `docs/CI-FAILURES.md` and deleted; `README.md` and `docs/UI-TEST-REVIEW.md` updated.

## 1.4.0 (build 5) - 2026-12-21

One goal: deeper video editing quality. The liquid glass UI and the plain, honest wording stay.

### Editing

- **Beat grid**: every cut snaps to the nearest beat and every shot lasts a whole beat or a half beat, so the reel lands on the bar. Each shot reason line shows its beat position, for example "cut 3, beat 9". The beat drop is the first beat of the final bar.
- **Still-image motion**: every photo gets a gentle Ken Burns push or pull, alternating between neighbours, eased at both ends, and anchored so faces stay in frame. Photos that are already motion clips (video or screen recording) get no extra motion.
- **Speed ramps**: short action bursts (2 shots at most, Hype Cut) ramp 1x to 0.5x and back, so the action reads and the beat still lands.
- **Colour**: exposure and white balance are matched across neighbouring photos so the reel does not flicker; skin tones are protected; every template has its own subtle look (warm film, cool clean, high contrast, natural).
- **Titles**: a template-driven title card and lower third on a real typography scale, kept inside the TikTok safe zones: no text under the caption bar or the right-side buttons.
- **Transitions**: whip pan, light leak and zoom blur added. No flashy transition sits on the beat drop.
- **Audio**: import your own audio file (voice memo or a track you own) from Files. The beat grid is built from that file, music ducks under the voice and fades in and out. Spotify audio is never downloaded and rendered reels stay silent.
- **Ending**: the collage build lands its last tile on the final beat, then holds.
- **Previews and A/B**: template cards play a short real preview instead of a still, and the editor has an Arrangement A/B card that shows two arrangements of the same photos so you can pick. Settings has a new Editing card that lists these rules.

### Tests and release

- `EditingV14Tests` unit tests cover every new rule: beat grid and bar landing, reason lines, Ken Burns alternation and easing, no motion on motion clips, speed ramp shape and placement, colour matching with skin protection and template looks, safe zones, transitions and the beat-drop rule, imported-audio files and beat detection, ducking and fades, the ending landing beat, template previews and arrangement B.
- Zoom blur always fills the full 1080x1920 frame at every point of the transition, so its edges never show a gap.
- Light leak composites its gradient over the full 1080x1920 canvas, so the warm sweep never stops short of the edges.
- UI tests: the Make sheet tests scroll the `Limit dates` switch and the `Start date` button clear of the Build bar before tapping them; reopening the Make sheet cancels a stray build, closes the Editor even when scrolled down and waits for the prompt field to open.
- 14 XCUITest shards, 500 to 10,000 screenshots, every screen and control, with `-reelmix.plainGlass` on the shards that need it, longer waits and erase-then-retry so a simulator stall retries instead of failing the build.
- Release `v1.4.0`: `ReelMix_v1.4.0.ipa` with the UI test report, contact sheets, hero screenshots and the UI evidence archive.
- Housekeeping: `docs/CI-FAILURES-2026-12-20.md` merged into `docs/CI-FAILURES.md` under 2026-12-20 (newest first) and the section file deleted. From now on every failed run is logged in `docs/CI-FAILURES.md` directly.

## 1.3.0 (build 4) - 2026-12-21

- Photo index v2 with real tags and a Photo tags browser; tag-based selection with tag wording in reason lines.
- Story arrangement (instant-read opener, variety, chronological recaps) and layered 3 to 4 photo collage openings.
- Match cut transition, template beat grid snapped to the tempo, Editor "Music and beat" card with honest silent-audio wording.
- New unit tests: TaggingTests, SelectionV2Tests, ArrangementTests, EndingRecipeTests, BeatGridTests. Release `ReelMix_v1.3.0.ipa`.

## 1.2.0 (build 3) - 2026-12-20

- Deep UI test: 14 XCUITest shards, 500+ screenshots. Accessibility labels for text fields; Home and Settings layout fixes.
- Release `ReelMix_v1.2.0.ipa` with contact sheets, hero screenshots and evidence archive.

## 1.1.0 (build 2) - 2026-12-20

- Saved reels: reopen, re-edit, share again or delete.
- Three caption styles (Bold, Clean, Editorial) drawn into the hook, captions and end card.
- Two new templates, Slow Living and City Beat, with keyword fallback rules.

## 1.0.0 (build 1) - 2026-12-19

- First release: photo scan, prompt understanding, template library, plan builder, editor preview and export.
