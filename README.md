# Media Pics

Media Pics is a photos-only app. Type a prompt like "make an album of 30-50 pictures of my 2026 year", and the app builds a real photo album from your own photos. Everything runs on the iPhone. There are no accounts, no ads, and no network calls.

Media Pics replaces ReelMix in this repository. The bundle identifier stays `com.tyty97299.reelmix`, so a Media Pics build upgrades ReelMix on your iPhone. ReelMix v1.4.0 was not published.

## What it does

- **Photo-only index**: scans every photo on device with Vision and stores a real tag set in the local index: what it is (landscape, person, group photo, selfie, food, animal, city, beach, indoor, night, document, screenshot), people count, place (Photos location plus the offline gazetteer), date and time of day, season, weather look, dominant colours, mood, sharpness, exposure, stored orientation and duplicate fingerprint. Unsure tags stay unknown. Videos and screen recordings are skipped. Every tag is visible in Settings, Photo tags, and one photo or the whole library can be re-tagged.
- **Indexing gate**: the AI album button stays disabled until every photo is tagged. The app shows the real count, for example "1,204 of 3,500 photos tagged", plus the time left from the measured tagging speed. The gate is checked in the album builder as well as in the UI, and it follows the current photo list and each photo's modification date: a changed or new photo keeps the gate closed until it is tagged again. Tagging saves in small batches (up to 20 photos or 2 seconds) and on pause or cancel, and resumes by itself after a restart or a memory warning. Photos decode at 2048 px for Vision, so large libraries tag faster.
- **Prompt parsing**: reads the count or count range, the dates, places, people, subjects and mood from the words, with on-device rules plus Apple Intelligence when it is available. Month, season and relative date words never become place names. Any selfie word means selfies. Several subject words (for example "beach and food") match any of those scenes. Picks exactly that many real photos when enough match. When there are not enough matches, the album gets only the matching photos (never padded with unrelated ones) and says why in one line.
- **Album controls next to the prompt box**: QUANTITY (30, 40, 50 photos, or a range like 30-50) and ORIENTATION (any, portrait, landscape, square). They are tappable and also understood when typed. The chips wrap to a new line so none is cut off. Each pick follows the photo's stored orientation and the count.
- **Real photos only**: a saved graphic never enters an album and is never tagged as a place. An image with no camera metadata (no EXIF make, model, lens, shutter or focal length) that also looks synthetic (PNG, big flat colour areas, illustration, logo, wallpaper, cartoon or game art, meme, screenshot-like) is dropped. A landscape, city, beach or travel tag needs real camera evidence, so Vision calling a logo "city" does not make it travel. With a 2026 filter, real 2026 camera photos match a places prompt with a known place, coordinates only, or no place at all. Outdoor sunset, water, beach, skyline, landmark and city photos rank high; portraits, people and baby photos rank lower. The album holds only photos that pass the filters, and the header count, the photo list and the fallback line always state the same number.
- **Deterministic selection**: the same prompt and the same library always give the same album, with the same photos, order, name and cover, whatever order the index is read in. Photos are scored for quality and bursts collapse into one best shot.
- **Date and place order**: albums group photos from the same day and place together by default, with the highest scoring photo as the cover. Place names come from the photo GPS on the device, so typed place names match even without a Vision label.
- **Albums are live views**: an album stores only the prompt, photo IDs and small per-album lists from the index. Media Pics names the album, chooses the highest scoring cover and orders the photos by date and place. Rename, delete, remove one photo, add any photo from the library by hand, change the cover, drag to reorder the story and remix with a new prompt or a follow-up such as "more sunsets"; your photos are never copied. A removed photo stays out across launches, remixes and fresh tag passes (per-album exclusion), and a hand-added photo stays in even when it scores low (pinned). One Undo control reverses the last edit (remove, add, cover or reorder) and Restore removed brings back every removed photo; the edit history is saved with the album, so Undo works after a relaunch. Every photo shows one short human sentence that names the real reason it is here and in this position, for example "Sunset over the water, 2026, and it is the sharpest of the three near-identical shots"; no line shows when there is no honest reason.
- **Screens**: albums gallery, album grid, full-screen viewer, rename, delete and remix, all in Apple's Liquid Glass style.
- **Works on iOS 18 and later.** Apple Intelligence (iOS 26, iPhone 15 Pro and later) reads prompts more richly. The on-device rules always work.

## Build and test

```sh
python3 Tools/make_icon.py
xcodebuild test -project MediaPics.xcodeproj -scheme MediaPics -destination 'platform=iOS Simulator,name=iPhone 16'
```

GitHub Actions builds an unsigned archive on every push and attaches `MediaPics_v1.0.6.ipa` to the `v1.0.5` release from `main`. Install it with Sideloadly or AltStore using your own Apple ID, then re-sign every 7 days.

## Deep UI test

Every push runs 12 XCUITest shards on iPhone simulators (small, regular and large screens, dark mode, accessibility text size, photo permission states, empty photo library, the indexing gate paused part way, and every screen, control, sheet and album action). Each step saves a screenshot and an accessibility tree (500+ screenshots per run). The release carries `UI-TEST-REPORT.md`, the contact sheets, the hero screenshots and `UI-Test-Evidence.zip`. The review notes are in `docs/UI-TEST-REVIEW.md`, and CI failures and the agent-device fallback are logged in `docs/CI-FAILURES.md`.

## Honest limits

- Apple Intelligence needs iOS 26 and Apple Intelligence turned on, on iPhone 15 Pro or later. Without it the app uses on-device keyword rules and works fully.
- Apple's key-free cloud model (Foundation Models with Private Cloud Compute) needs iOS 27 and the newer Xcode SDK. This build targets iOS 18 and ships with Xcode 26.6, so prompt reading uses the on-device model when it is available and on-device rules otherwise. Media Pics makes no network calls of its own.
- Vision tagging and an end-to-end run on a real photo library need a real iPhone. CI compiles every target, runs the pure unit tests and drives the app in the iPhone simulator.
- Media Pics is portrait-only on iPhone.

## Version 1.0.7 (build 8)

Hard negative and numeric album filters, local People names, live albums and the 80-image selection audit.

- **Negative and numeric filters are hard rules**: prompts like "photos of me and my family, no selfies", "beach photos without screenshots", "only photos with people", "night photos, no blurry", "night photos, no duplicates", "beach photos, no graphics" and "fewer than 20, just the best" can never include an excluded kind, even when that lowers the count. `AlbumSelector` applies them as hard filters; "fewer than 20" picks at most 19. The album count line states what was left out in plain words, for example "14 photos, selfies left out".
- **Name a person once**: a small People section on the library screen lists the face groups the app already makes (`Person 1`, `Person 2`...) and lets you name, rename or forget a name. Names are stored only on the iPhone in `MediaPics/people.json`, never uploaded. Prompts like "photos with Grandma" or "me and Leo at the beach" match that person's photos, rank them above scenery, and use the name in the album reason line. An unnamed group is never guessed by name.
- **Albums stay live**: when new matching photos arrive in Photos after an album was built, the album adds them on the next open without a manual rebuild and shows a small dismissible "N new" chip. Dismissing the chip restores the album as it was and remembers the dismissed photos, including after relaunch.
- **80-image selection audit**: the fixed fixture library grows from 64 to 80 images: 67 real camera photos (adding a screenshot graphic, a panorama, a blurry night shot, a burst duplicate pair and a no-face scenery shot, plus extra travel and people photos) and 13 saved graphics. Five prompts run in `AlbumV106Tests`; new `AlbumV107Tests` cover every negative and numeric phrase, named people, local-only names and live albums. The audit table, speed numbers and screenshot totals stay in `UI-TEST-REPORT.md`.
- **Report hygiene**: `UI-TEST-REPORT.md` includes only Media Pics rounds plus the current pass; pre-rename ReelMix video notes are removed from the review notes and generator. `docs/CI-FAILURES.md` stays the single CI log.
- **Release**: `MediaPics_v1.0.7.ipa` (build 8), tag `v1.0.7`, with hero screenshots, contact sheets, `UI-TEST-REPORT.md`, `UI-TEST-SUMMARY.json` and `UI-Test-Evidence.zip`. Liquid Glass stays, all 12 UI shards stay, and older tags and releases are unchanged.

## Version 1.0.6 (build 7)

Selection audit, people and faces, wider place names and faster album open and scroll.

- **Selection audit**: a fixed library of 64 image fixtures covers real camera travel photos (beach, sunset over water, skyline, landmark, mountain, family dinner and selfie portrait) plus 12 saved graphics that must never be picked (app icon on a gradient, bull mascot logo, illustration of girls on a scooter, night mountain wallpaper, abstract green art, meme with text and a settings-list screenshot). Five fixed prompts run in `AlbumV106Tests`: "make an album of 30-50 pictures of my 2026 year", "best places i've been in 2026", "photos of me and my family", "beach photos" and "my best sunset photos". Every result has zero graphics, at least 80% real camera photos that fit the prompt, and the count line always equals the photos shown. The result table is added to `UI-TEST-REPORT.md`.
- **People and faces**: face feature prints are clustered on device so photos of the same person share the same person id (`Person 1`, `Person 2`...). Prompts mentioning me, my family, my friends or a named person rank real photos of people above empty scenery and never pick a graphic of a person. The exclude faces filter behaves as before.
- **Wider place names**: on-device reverse geocoding now stores city, area, region and country (with region and area in the offline gazetteer, plus Boca Raton). A place filter matches the city, the area, the region or the country, never a guessed name, so "beach in Boca Raton", "photos from Florida" and "my trip to New York" match.
- **Speed**: an `AlbumOpenCache` keeps a 50-photo album's resolved photo list in memory, so reopening it is a cache hit under 1 second with no re-tagging (signpost-measured in unit tests). A 5,000-photo library scroll plan builds only the visible window; a signpost check keeps every scroll frame inside a 16 ms budget. Measured times are in `UI-TEST-REPORT.md`. Bounded tag concurrency and resume after a kill stay.
- **Release**: `MediaPics_v1.0.6.ipa` (build 7), tag `v1.0.6`, with hero screenshots, contact sheets, `UI-TEST-REPORT.md`, `UI-TEST-SUMMARY.json` and `UI-Test-Evidence.zip`. Liquid Glass stays, all 12 UI shards stay, and older tags and releases are unchanged.

## Version 1.0.5 (build 6)

Undo for every album edit, a human why-this-photo line, a faster bounded-concurrency tag pass and steadier CI.

- **Undo and Restore removed**: remove, add by hand, cover and reorder each save an undo snapshot in the album. One Undo control reverses the last edit and Restore removed brings back every removed photo in the current album. Removed photos, hand-added photos, the cover, the drag order and the undo history all survive app relaunch, a remix with a new prompt and a fresh tag pass.
- **Why this photo**: each album photo shows one short human sentence naming the real reason it is in the album and in this position, for example "Sunset over the water, 2026, and it is the sharpest of the three near-identical shots". No line shows when there is no honest reason.
- **Faster large-library tagging**: tagging runs with bounded concurrency (up to four photos in flight) while keeping the progress line, measured time left and resume after a kill. A mocked 5,000-photo unit test must finish inside the 10 minute simulated budget.
- **CI stability**: every UI evidence upload retries on artifact-service timeouts instead of failing a shard; the viewer test waits for the album grid, finds photo tiles by accessibility identifier and closes the viewer with the Close button. The 12 UI shards, contact sheets and UI test report stay.
- **Docs**: all dated `CI-FAILURES-*.md` notes are merged into `docs/CI-FAILURES.md` in date order and de-duplicated; only that file remains.
- **Tests**: new `AlbumV105Tests` and `ScanV105Tests` cover every undo, restore, relaunch/remix/fresh-tag-pass persistence, caption wording rules, bounded concurrency and the 5,000-photo budget.
- **Release**: `MediaPics_v1.0.6.ipa`, tag `v1.0.5`, with the UI test report, contact sheets, hero screenshots, `UI-TEST-SUMMARY.json` and evidence archive. Liquid Glass stays, and older tags and releases are unchanged.

## Version 1.0.4 (build 5)

Better picking, a caption on every photo, whole album editing and resumable tagging for large libraries.

- **Whole album editing**: remove a photo (stored as a per-album exclusion, so it stays out after reload and remix), add any photo from the library by hand (pinned, so it always stays even if it scores low), change the cover with the star button, and drag photos to reorder the story (order sticks). Albums stay live views over the index, never copies.
- **Why this photo**: each photo in the album view shows one short line from the tags that picked it, for example "beach, August, 2026". No line when nothing applies.
- **Wider quality ranking**: blurry, very dark, heavy screen or document looks and near-duplicates of a better shot rank below good photos of the same subject. A real photo of a requested subject is never dropped for a screenshot of that subject. All v1.0.2 and v1.0.3 rules stay.
- **Large library tagging**: the scan loop (`ScanRunner`) runs off the main thread, yields between photos, keeps the progress line and measured time left, saves in small batches and resumes where it stopped after the app is killed mid-pass. Unit tests include a mocked 5,000-photo library that runs the gate through to done and a mid-pass resume test.
- **Tests**: new `AlbumV104Tests` and `ScanV104Tests` cover blurry vs sharp of the same place, screenshot vs real photo, near-duplicate drop, captions, persistent removal, pinned hand-added photos, cover choice and drag order.
- **Release**: `MediaPics_v1.0.4.ipa`, tag `v1.0.4`, with the UI test report, contact sheets, hero screenshots and evidence archive. Older tags and releases are unchanged.

## Version 1.0.3 (build 4)

Better real photo picks, live album editing and on-device place names.

- **Photo scoring**: every candidate photo is scored before the pick. The score uses measured sharpness, exposure, faces with eyes open (Vision face landmarks and face capture quality), no motion blur, no heavy text overlay, resolution and Vision's aesthetics score. The highest scoring photos fill the requested count instead of the first matches.
- **Burst collapse**: burst shots and near-identical frames (close in time with a very similar fingerprint or feature print, or an almost identical fingerprint at any time) collapse into one photo, keeping the highest scoring shot.
- **Date and place order**: albums are grouped by day and place by default. Groups run in date order, the best photo comes first inside each group, and the highest scoring photo is the cover. The header count, the plain line and the number of photos always agree.
- **Place names from GPS**: photo coordinates are reverse geocoded on the device with Apple's reverse geocoder plus the offline gazetteer, and the result is cached by rounded coordinate. Photos show real place names, and a typed place name matches those photos even when no Vision label says it.
- **Edit live albums**: remove one photo in Edit mode, add more matching photos from the Add photos sheet, and remix with a follow-up prompt such as "more sunsets" (keeps the album's photos and adds more that match). Albums stay live views over the index, never copies, and keep the Liquid Glass look.
- **Tag cache**: tags and the last progress snapshot are cached on the device, so a second launch does not tag the library again. The progress line and the time left stay correct after the app is closed and reopened.
- **Tests**: new unit tests cover photo scoring, burst collapse, date and place order, place names from coordinates, the place cache, live album edits, follow-up remix and the tag cache. The 12-shard UI matrix covers the new edit, add and follow-up states and stays above 500 screenshots.
- **Housekeeping**: the dated CI failure notes are merged into `docs/CI-FAILURES.md` under their dates, and leftover helper files are removed.
- **Release**: `MediaPics_v1.0.3.ipa`, tag `v1.0.3`, with the UI test report, contact sheets, hero screenshots and evidence archive. Older tags and releases are unchanged.

## Version 1.0.2 (build 3)

Real photos only, plus a more reliable CI test run.

- **Saved graphics never enter an album**: the scanner now reads real camera metadata (EXIF make, model, lens, shutter time, focal length), notes PNG files and measures flat colour areas. An image with no camera metadata that looks synthetic (PNG, big flat colour areas, illustration, logo, wallpaper, cartoon or game art, meme, screenshot-like) is marked as a graphic and dropped from albums. Graphics are never tagged with city, beach, landscape, nature or travel.
- **Real evidence for scene tags**: landscape, city, beach, nature and travel matching needs a real camera photo. The travel group no longer matches a photo only because Vision called it city or landscape.
- **Counts always agree**: the album holds only photos that pass the filters. When fewer than the requested minimum match, the matches are shown and one plain line says why. The header count, the stored count, the fallback line and the photo list use the same number.
- **2026 places prompts**: "Make an album of the best places i've been during my 2026 year" is read as a 2026 travel prompt. Real 2026 camera photos are eligible when the place is known, known only from coordinates, or not known at all. Outdoor sunset, water, beach, skyline, landmark and city photos rank high; portraits, people and baby photos rank lower.
- **Tests**: new unit tests with fixtures for an app icon, a logo, a wallpaper, an illustration, abstract art, a meme and a real camera travel photo. They assert that only the real travel photo is picked for "best places" and that the header count, fallback line and photo list always agree. The 12-shard UI matrix stays above 500 screenshots; the layout tours use fewer repeated scroll shots and no longer open the tag detail sheet outside the tags shard, and the long shards have more time.
- **Release**: `MediaPics_v1.0.2.ipa`, tag `v1.0.2`, with the UI test report, contact sheets, hero screenshots and evidence archive. Older tags and releases are unchanged.

## Version 1.0.1 (build 2)

Improvement pass on album selection, indexing speed and the Liquid Glass UI.

- **Album selection**: deterministic selection (same prompt and library give the same album), exact requested count with no padding from non-matching photos, one-line reason when there are not enough matches, month and season words no longer become place names, any selfie word means selfies, several subject words match any of those scenes, and the place filter matches place or country.
- **Indexing speed and gate**: the index saves in batches (up to 20 photos or 2 seconds) instead of after every photo, photos decode at 2048 px for Vision, a busy scan reports the real tagged count, and the gate follows the current photo list and modification dates so a changed or new photo keeps the gate closed until it is tagged again.
- **UI polish**: QUANTITY and ORIENTATION chips wrap instead of clipping, the viewer has a black backdrop, the gallery and Settings leave room for the floating tab bar, and the prompt placeholder is shorter.
- **Tests**: new unit tests cover determinism, exact counts, multi-subject matching, place parsing and matching, orientation shortfall, selfie parsing, changed-photo gate counts, scan batch policy and busy-scan outcomes. The 12-shard UI matrix stays in place.
- **Release**: `MediaPics_v1.0.1.ipa`, tag `v1.0.1`, with the UI test report, contact sheets, hero screenshots and evidence archive.

## Version 1.0.0 (build 1)

First Media Pics release. Photos-only album app built on the ReelMix photo index. All reel and video editing parts are removed: no reels, no video editing, no music, no beats, no transitions, no export and no templates. Unit tests cover prompt parsing, the count rule, the indexing gate, the time estimate and photo tagging. Release: `MediaPics_v1.0.0.ipa` with the UI test report, contact sheets, hero screenshots and the full evidence archive.

## ReelMix history

ReelMix versions 1.0.0 to 1.3.0 were published as unsigned IPAs. Version 1.4.0 was built in CI but not published; this repository now builds Media Pics. The older entries are kept in `CHANGELOG.md` for history.
