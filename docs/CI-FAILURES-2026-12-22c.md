# CI failures 2026-12-22c

## Run 51016990078: Build, test and release (main, 6374036)

- Run: https://github.com/Tyty97299/reelmix/actions/runs/51016990078
- Started: 2026-12-22 09:01 UTC. Finished: 2026-12-22 11:48:58 UTC (2 h 47 m 56 s).
- Branch: main, commit 63740365e12c365e40dd0cf3a93474a30e3c8c81.
- Workflow: Build, test and release.
- Result: failed. 15 jobs passed, 1 job failed, `Publish v1.0.0` was skipped because of the failure.

### Failed job: Deep UI test (tags)

- Job: https://github.com/Tyty97299/reelmix/actions/runs/51016990078/job/157510434081 (job id 157510434081)
- Failed step: `Run the UI test shard` (exit code 65).
- Failing test: `MediaPicsUITests.PhotoTagsTests testPhotoTagsBrowserAndDetail` (ran 903.266 s).
- Message: `PhotoTagsTests.swift:172: XCTAssertTrue failed - UI issues in shard tags: tags: search field could not be focused`.
- Eight annotations, all from this one test (one warning is the Node.js 20 deprecation note).

### What failed

The tags shard UI test could not focus the search field in the tags browser. The test waited about 15 minutes and then failed the accessibility/UI-issue gate. The build job and every other UI shard passed, so the app binary is fine. The cause is most likely the test tapping the search field before the tags browser keyboard/field is ready, or the field being covered by the keyboard, sheet or toast at that moment.

### How to fix

1. In `MediaPicsUITests/PhotoTagsTests.swift` around line 172, tap the search field only after `waitForExistence` and after checking that it `isHittable`; dismiss the keyboard, sheet or any toast first, then tap.
2. If the field is behind the keyboard, scroll it into view before the tap.
3. Reduce the wait budget so a stuck focus fails fast instead of burning 15 minutes of runner time.
4. After the fix, re-run only the failed jobs so `Publish v1.0.0` can run.

### Note

The `Build MediaPics_v1.0.0.ipa` job passed, so the IPA exists as a workflow artifact (run 51016990078) but is not on GitHub releases yet. `Publish v1.0.0` stays skipped until the tags shard passes.
