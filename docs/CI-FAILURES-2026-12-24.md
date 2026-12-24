# CI failures - 2026-12-24

Addendum to docs/CI-FAILURES.md. Merge this section into docs/CI-FAILURES.md at the next pass.

## Run 51446753408 - Build, test and release - main - commit 7888856

Finished 2026-12-24 01:08:37 UTC (3 h 16 min). 12 of 14 jobs passed, and `MediaPics_v1.0.1.ipa` was built. `Deep UI test (small)` and `Deep UI test (tags)` failed, so the run is red and v1.0.1 was not published.

### 1. Deep UI test (tags) - real test failure

- **Job:** Deep UI test (tags), job 158980452114, started 00:21:09 UTC, finished 01:08:12 UTC.
- **Failed step:** Run the UI test shard (step 10), exit code 65.
- **Failing test:** `PhotoTagsTests.testPhotoTagsBrowserAndDetail`, 1889.754 s.
- **Message:** `PhotoTagsTests.swift:191: XCTAssertTrue failed - UI issues in shard tags: tags: Rebuild index button not found`

**What failed:** after the test re-indexes one photo inside the Photo tags detail sheet, it closes the detail sheet, closes the Photo tags browser sheet with Done, then goes back to Settings and looks for the "Rebuild index" button. `UI.scrollToButton` never found it, so the test logged `tags: Rebuild index button not found`. The Settings root was not ready when the search started: the test only waits for a Done button, then runs `UI.toTop(app, passes: 5)` on a screen that may still show the closing sheet, and the search then scrolls a view that is not there. The shard also ran about 31 minutes, so most of its time went into scrolling and waiting, not into the check.

**How to fix:**

1. After tapping Done on the browser sheet, wait for a Settings-only element (for example the "Photo tags" row) with `waitForExistence(timeout: 10)` before any `toTop` call. Do not run `toTop` while a sheet can still be on screen.
2. Before the rebuild check, assert the sheet is gone: if `app.staticTexts["Photo tags"]` is not hittable, the sheet is still up. Swipe the sheet down once, then retry.
3. Give the "Rebuild index" button an accessibility identifier (for example `tags.rebuildIndex`) in the app and query it by identifier. The current query depends on the visible label, which changes to "Rebuilding..." while the index runs.
4. Scroll the Settings list only upward when the Settings tab is confirmed on screen, and cap the scroll passes at 3. The check must fail in seconds, not after minutes of scrolling.
5. Re-run only the `tags` shard to prove the fix.

### 2. Deep UI test (small) - runner failure, no code failure

- **Job:** Deep UI test (small), job 158980452033, started 23:01:07 UTC, finished 23:47:50 UTC.
- **Annotation:** `The hosted runner lost communication with the server. Anything in your workflow that terminates the runner process, starves it for CPU/Memory, or blocks its network access can cause this error.`

**What failed:** the macOS hosted runner stopped reporting during the job. That is an infrastructure failure, so it says nothing about the app code and the shard never produced a result.

**How to fix:**

1. Re-run only the failed jobs. This one should pass on a fresh runner.
2. If it repeats on the `small` shard, lower the memory pressure of that shard: use the largest simulator runtime the runner offers, and avoid the parallel `-parallel-testing` option for that shard.
3. Watch the run duration. This run took 3 h 16 min, close to the 6 h job limit, so a stall on a late shard wastes the whole run. Split the `tags` shard's long scroll loops (see above) to cut the time it holds a runner.
