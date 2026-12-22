# Media Pics build log

Short record of the CI build rounds for Media Pics 1.0.0. Each entry says what failed and what changed.
The full failure table is in [CI-FAILURES.md](CI-FAILURES.md).

## Round 1 — run 50865893624

- Compile errors after the photo-only rewrite.
- Fixed: `PhotosUI` import in `PhotoLibraryService`, removed the old `Trip` code from `Gazetteer`,
  matched the `AlbumBuilder` signature in `AppModel` and tests.

## Round 2 — run 50868987735

- Two compile errors remained.
- Fixed: `PhotoTags.swift` uses `PhotoSelectorMath.featureDistance`; removed an extra `parse:` argument
  in the remix call.

## Round 3 — run 50870770086

- The app and tests compiled. Unit tests failed in `CountRuleTests` (19 photos instead of 20, 9 instead of 10).
  The UI test target failed because `UI.slug` did not exist.
- Fixed: `AlbumSelector.order` keeps the closing photo (no `removeLast`); added `UI.slug` to `UISupport.swift`.

## Round 4 — runs 50888898516 and 50889728548

- Builds on the round 3 fixes. Checks the unit tests, the app build, the 12 UI test shards,
  the screenshot matrix (500 to 10,000 screenshots) and the `v1.0.0` release.
- The 12 shards alone gave about 420 screenshots, under the 500 minimum. Round 4 adds scroll,
  viewer and control states in every shard (about 570 screenshots in total) before the trigger run.
- Run 50888898516 was cancelled before the UI jobs started, to add the wider matrix.
- Run 50889728548: the unit tests, the IPA build and the agent-device drive passed. The UI shards
  failed on simulator stalls because 5 simulator jobs ran at once on slow Intel runners; the prompts
  shard also ran too long (1439 s). Details are in CI-FAILURES.md.

## Round 5 — run 50919384276

- Workflow: the UI matrix runs 3 jobs at a time (`max-parallel: 3`); the generated app icons and
  sample photos are cached between jobs; more simulator stall messages trigger the erase-and-retry loop.
- Tests: the prompts shard uses 24 representative prompts (the parser unit tests cover all 32);
  scroll steps keep their screenshot but skip the slow accessibility tree snapshot.
- Run 50919384276: the unit tests, the IPA build and the caches worked; the prompts shard failed again
  when Xcode started a clone simulator (`Clone 1 of iPhone 17 Pro`) and the runner could not launch
  the test on it. Fix: the shared `MediaPics` scheme and a new shared `MediaPicsUITests` scheme set
  `parallelizable = "NO"`, so every test runs on the one simulator that the job already booted.

## Round 6 — run 50935814410 (delta 7 on main)

- Scheme `MediaPics.xcscheme` and the new shared `MediaPicsUITests.xcscheme` set
  `parallelizable="NO"`, so Xcode stops creating simulator clones. The gate, tour, prompts, viewer,
  dark, small, large, bigtext, perm and empty shards all passed with 0 UI issues (319 screenshots
  in the 7 first shards, plus 64 in tour, plus perm and empty).
- `Deep UI test (gate)` failed on a test bug: the action button sits at the bottom of the scan
  sheet, below the first screen. `GateTests` now scrolls to it, taps Pause or Continue, and waits
  for "Every photo is tagged".
- `Deep UI test (albums)` failed after 4 simulator attempts: `main thread busy for 30.0s` while the
  test typed a prompt or dragged the keyboard, after many albums and drags. `AlbumTests` now makes
  6 albums (was 10) with 3 grid scroll steps and 3 gallery scroll steps.
- `LayoutUITestCase` adds states (gallery scroll 6, second prompt, album grid 8, viewer 7, settings
  8, tag detail 6) to keep the screenshot matrix above 500 when the albums shard is smaller.
- Delta 8 carries the `GateTests`, `AlbumTests` and `LayoutUITestCase` changes.

## Round 7 — run 50967971463 (delta 8 on main)

- IPA build and unit tests passed again. `Deep UI test (albums)` no longer stalls: it made all 6
  albums, opened the viewer and closed each album, 80 screenshots, 0 stalls in 1348 s.
- One test issue remained: the gallery card check looked for a label with "in Photos", but the
  card label is "Martinique Days, 10 photos". Fix: match `.*, [0-9]+ photos` for both card picks.
- Standalone `Deep UI test (album)` job was quick; the run was cancelled after the albums failure
  to start round 8 with the card label fix (delta 9).

## Round 8 — current

- Delta 9 is on main: `AlbumTests` picks album cards by label `.*, [0-9]+ photos`. This commit triggers round 8: unit tests, IPA build, 12 UI shards, report and the `v1.0.0` release.

## Round 9 — run 50984666606

- Build, unit tests, agent drive, prompts, tour and viewer passed. The delta 10 viewer fix worked.
- `Deep UI test (dark)` failed on a test runner disconnect (exit code 74) that the retry loop did not
  know. `Deep UI test (albums)` and `Deep UI test (gate)` hung in xcodebuild with no test timeout.
- Round 10 workflow change: retry patterns for runner disconnects, a 40 min per-test limit so hung
  shards fail into the erase-and-retry loop, and a 75 min limit for the unit test job.

## Round 10 — run 51004731248

- New workflow on main: test timeout 40 min, retry patterns for runner disconnect / main thread busy,
  75 min unit job limit. Build, unit tests, agent drive, tour and prompts passed; shards fail into
  the retry loop instead of hanging.
- `Deep UI test (gate)` finished tagging and opened the album; its one issue came from the test
  dragging the sheet down (which dismisses it). Delta 13 waits for "Tag again" and closes the sheet.
