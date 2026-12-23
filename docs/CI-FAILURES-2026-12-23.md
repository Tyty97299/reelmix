# CI failures - 2026-12-23

Addendum to docs/CI-FAILURES.md. Merge this section into docs/CI-FAILURES.md at the next pass.

## Run 51326504389 - Build, test and release - main - commit a6cb796

Finished 2026-12-23 16:07 UTC (4 h 09 min). Unit tests, agent drive and 12 of 13 deep UI shards passed, and `MediaPics_v1.0.1.ipa` was built. `Deep UI test (tags)` failed, so the run is red and publish did not go out.

- **Failed job:** Deep UI test (tags)
- **Failed step:** Run the UI test shard (step 10), exit code 65
- **Failing test:** `PhotoTagsTests.testPhotoTagsBrowserAndDetail`, `MediaPicsUITests/PhotoTagsTests.swift:181` (the `ev.finish()` issue check), 1075 s
- **Message:** `XCTAssertTrue failed - UI issues in shard tags: tags: search field could not be focused`

**What failed:** the test opened the Photo tags sheet, found the "Search tags" field, then ran `UI.toTop(app, passes: 4)` while that sheet was still open, then tapped the field. A downward drag inside a sheet dismisses the sheet (the same trap as the gate shard in run 51004731248). The field was still found but no longer hittable, so `UI.focusForTyping` never focused it. The focus wait then used up most of the shard time before the issue was recorded.

**How to fix:** never call `UI.toTop` inside the Photo tags sheet. Scroll it upward only, close it with Done, reopen "Photo tags" from Settings, and search from the top of a fresh sheet. Also cap the focus wait to about 8 s so a closed sheet is reported at once as `tags: search field could not be focused` instead of stalling the shard.
