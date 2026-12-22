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

## Round 5 — current

- Workflow: the UI matrix runs 3 jobs at a time (`max-parallel: 3`); the generated app icons and
  sample photos are cached between jobs; more simulator stall messages trigger the erase-and-retry loop.
- Tests: the prompts shard uses 24 representative prompts (the parser unit tests cover all 32);
  scroll steps keep their screenshot but skip the slow accessibility tree snapshot.
- Run 50919384276: the unit tests, the IPA build and the caches worked; the prompts shard failed again
  when Xcode started a clone simulator (`Clone 1 of iPhone 17 Pro`) and the runner could not launch
  the test on it. Fix: the shared `MediaPics` scheme and a new shared `MediaPicsUITests` scheme set
  `parallelizable = "NO"`, so every test runs on the one simulator that the job already booted.
- The next run (this commit) checks the unit tests, the IPA build, the 12 UI shards, the report and the `v1.0.0` release.
