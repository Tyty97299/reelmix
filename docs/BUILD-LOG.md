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

## Round 4 — runs 50888898516 and current

- Builds on the round 3 fixes. Checks the unit tests, the app build, the 12 UI test shards,
  the screenshot matrix (500 to 10,000 screenshots) and the `v1.0.0` release.
- The 12 shards alone gave about 420 screenshots, under the 500 minimum. Round 4 adds scroll,
  viewer and control states in every shard (about 570 screenshots in total) before the trigger run.
