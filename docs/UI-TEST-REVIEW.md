## Round 5 (Media Pics 1.0.9)

Tested build: Media Pics 1.0.9 (build 1), photo-album app, bundle identifier `com.tyty97299.reelmix`.

- Text on the video: optional title and end card, from the album name or own words. `AlbumVideoTextLayout` keeps text inside the TikTok middle safe zone and fits the font to the whole text, never clipped. The sheet shows a clear preview with the safe zone before export. Unit tests cover portrait and square safe zones, long text fitting, empty text and end card timing.
- Music: an audio file imported from Files is copied on device, trimmed to the video length, faded in and out and controlled by a volume slider. With no audio the video stays silent. Unit tests cover trim, fade and volume clamping.
- Beat sync: beat detection on device finds beats in the track and snaps photo changes to the nearest beat. The sheet shows the beat count and a Synced note, and beat sync can be turned off. Unit tests cover click-track beats, silence, snapping cuts and beat-snapped timeline changes.
- Export sizes: 1080 x 1920 and 1080 x 1080 to Photos stay, with progress and done states and the denied-permission path. The new `video` UI shard covers the preview, title, end card, music, trim/fade/volume, beat count, Synced note, beat sync off/on, portrait export, square export, progress and done.
- Issue fixed from run 51950332333: `FeatureV108Tests.swift:231` failed because the test read the gallery after a fixed 0.6 s sleep and the lazy album grid had not shown the new selection album. `AlbumsView` now reloads the album list from the store when an album closes, and `AppModel` serializes album saves and waits for the pending save before reloading. `FeatureV108Tests` now waits on a stable album count (`waitForAlbumCount`, two matching reads) before it scrolls for the new album card; it takes `features-gallery-count` and `features-gallery-after-add` shots.
- Speed guard and audit stay: the cached 50-photo album open stays under 1000 ms (0.146 ms) and the 5,000-photo scroll slowest frame stays under 16 ms (0.058 ms). The 80-image selection audit table stays in `UI-TEST-REPORT.md`. The report keeps only Media Pics rounds, with no old ReelMix video rounds.
- Housekeeping: `docs/CI-FAILURES-2026-12-26.md` merged into the top of `docs/CI-FAILURES.md` and deleted; the run 51976408516 rows from local commit 3b0e75a were appended at the end; the run 51950332333 rows exist once.

## Round 4 (Media Pics 1.0.8)

Tested build: Media Pics 1.0.8 (build 1), photo-album app, bundle identifier `com.tyty97299.reelmix`.

- Unit tests cover people merge with fixture faces, merge name preservation and relaunch, multi-select add surviving a remix, per-photo length clamping (1.5 s to 5 s, default 3 s), export sizes (1080 x 1920 and 1080 x 1080) and the album video timeline for 1, 20 and 200 photos.
- The UI screenshot matrix adds a `features` shard: People merge with the fixture face groups, long-press multi-select, selection count, Cancel, new album from the selection, adding a selection to an existing album, the album video look sheet, the per-photo length slider, export progress and export done. The existing 12 shards stay, for 13 shards total.
- The v1.0.6 speed guard stays in the unit tests and the measured numbers stay in `UI-TEST-REPORT.md`; the 80-image selection audit table stays there too. The report keeps only Media Pics rounds and the current pass, with no old video-editor or reels rounds.

## Round 3 (Media Pics 1.0.4)

Tested build: Media Pics 1.0.4 (build 5), commit `fcb7bb6`, run 51844529237.

- Unit tests: 75 of 75 passed (including `AlbumV104Tests` and `ScanV104Tests`, with the mocked 5,000-photo resume pass through the gate to done). The unsigned IPA build and package passed.
- UI matrix: all 12 Media Pics shards launched (tour, prompts, albums, viewer, gate, dark, small, large, bigtext, empty, perm, tags) plus the agent-device pass. Tour (55 shots, 0 issues), prompts, albums (95 shots, 0 issues), viewer, gate, dark, small, large, bigtext and tags passed. The perm shard test passed (0 issues) but its evidence upload hit a GitHub artifact service timeout (`Failed to CreateArtifact: Failed to make request after 5 attempts: Request timeout`); the job was re-run with no code change.
- Screenshot review (round 3): the first run of the 1.0.4 matrix showed the album grid cells had uneven widths and heights, and the caption lines on some cells started outside the left edge and were clipped ("andscape, ..."). Cause: `PhotoThumbView(...).aspectRatio(1, .fit).frame(maxWidth: .infinity)` let each photo keep its own aspect, so cells were not square. Fixed in `fcb7bb6` for `AlbumGridView` and `AddPhotosSheet` with a `Color.clear.aspectRatio(1, .fit)` square base and the photo in an overlay. The new tour hero `Album.png` and album shots confirm square, aligned cells with full captions in every cell. In edit mode the Cover pill is now hidden so the index badge and the star and minus buttons do not overlap; the edit controls are covered by the model unit tests, and the edit-mode screenshot script step did not capture shots in this run because the second album it opened was an empty food album.
- Empty states reviewed: the empty album card ("No photos in this album yet. Add photos or type a follow-up in Remix...") and the zero-photo food album header show the correct count and message; the gallery empty state, tag gate, and small/bigtext layouts show no clipped text.

## Round 2 (Media Pics 1.0.1)

Tested build: Media Pics 1.0.1 (build 2), photo-album app, bundle identifier `com.tyty97299.reelmix`.

Same 12 XCUITest shards and coverage as Round 1 (500+ screenshots, every screen, button, chip, sheet and input state).

UI fixes checked against the v1.0.0 screenshots:

- QUANTITY and ORIENTATION chips wrap with `FlowLayout`; `50 photos`, `30-50 photos`, `Square` and the other chips are fully visible and hittable on the regular and small iPhones and with accessibility extra large text.
- The albums gallery and Settings leave 120 pt of bottom padding for the floating tab bar, so the empty-state card and the Library and index rows are not hidden behind it.
- The full-screen viewer draws a black backdrop behind the photo instead of the white `Theme.surface` fill around landscape photos.
- The prompt and remix fields use a shorter placeholder so it is not cut off.
- Album selection fixes: deterministic picks, exact count without padding, one-line reason when matches are short, no month or season place names, selfie words, multi-subject matching, place/country matching.
- Indexing fixes: batched index saves, 2048 px decode for Vision, real busy-scan count, and gate counts that follow the current photo list and modification dates.

## Round 1 (Media Pics 1.0.0)

Tested build: Media Pics 1.0.0 (build 1), photo-album app, bundle identifier `com.tyty97299.reelmix`.

Shards cover the whole app on iPhone simulators (macOS 26 runners, Xcode 26.6, iOS 26.5):

- `tour`: first run, photo permission, the live tagging gate, the prompt box with the keyboard open and closed, the Understood line, every QUANTITY chip (30, 40, 50, 30-50) and every ORIENTATION chip (Any, Portrait, Landscape, Square), AI album, the album grid, the full-screen viewer with swipes both ways, rename, remix, delete and the tagging sheet and Settings and Photo tags. This shard keeps real Liquid Glass and takes the hero PNGs (Albums, Prompt, Album, Viewer, Scan, Settings).
- `prompts`: 32 typed prompts (counts, ranges, years, months, seasons, places, people, subjects, mood, named album, no faces) with the Understood line after each one, chip states, typed values overriding chips, keyboard open and closed, and an album built from a typed prompt.
- `albums`: ten albums built from different prompts (year, exact counts, portrait, landscape, square, no people, people only, food, range, trip), gallery scrolling, reopening an album, rename, two remixes and delete, plus the cancel paths of rename, remix and delete.
- `viewer`: open the viewer from photo 1, swipe through the story, swipe back, reopen from another photo, scroll the grid and open a later photo.
- `gate`: launches with `-mediapics.pausedTagging`; the paused partial state, the disabled AI album button with a valid prompt typed, a tap that does nothing, the tagging sheet with Continue tagging, and the enabled button with an album built after every photo is tagged.
- `dark`: dark mode on every screen, sheet and control, plus the appearance chips (Light, Dark, System) and the Photo tags browser and detail.
- `small`, `large`, `bigtext`: the layout tour on a small iPhone, a large iPhone and a large iPhone with accessibility extra large text: gallery, prompt and controls, tagging sheet, album grid, viewer, rename, remix, delete, Settings, Photo tags and the rebuild confirmation.
- `perm`: first-run permission card, the system photo alert, full access, Settings access state, appearance, relaunch without a second alert, and an album flow.
- `empty`: `-mediapics.emptyLibrary`: 0 of 0 photos tagged, the gate reason, disabled AI album button, chips, tagging sheet, Settings, Photo tags, rebuild confirmation.
- `tags`: the Photo tags browser, search with a real word and a word with no matches, one photo detail and re-index, rebuild confirmation cancel path and the appearance chips.

The app was built and the simulator shards were run by GitHub Actions on the v1.0.0 tree. The exact totals are in `UI-TEST-SUMMARY.json`; every shard saves a screenshot and an accessibility tree for each step.
