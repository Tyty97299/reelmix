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

## Run 51326504389 - attempt 3 (the re-run) - same commit a6cb796 - `Deep UI test (tags)` failed again

Finished 2026-12-23 20:30:21 UTC (3 h 28 min). Attempt 3 was a plain re-run of the same commit, so no code fix was in it. Unit tests, agent-device drive, the build of `MediaPics_v1.0.1.ipa`, and 12 of 13 deep UI shards passed. `Deep UI test (tags)` failed, so the run is red and v1.0.1 was not published.

- **Failed job:** Deep UI test (tags), job 158778481188
- **Failed step:** Run the UI test shard (step 10), exit code 65. That step ran 17:33:07Z to 20:27:09Z, about 2 h 54 min.
- **Failing test:** `PhotoTagsTests.testPhotoTagsBrowserAndDetail`. It failed twice in the same job: 1171.8 s and 1326.3 s.
- **Messages (annotations):**
  - `MediaPicsUITests/UIInteraction.swift:167: error: Failed to get matching snapshots: Timed out while evaluating UI query.`
  - `MediaPicsUITests/UIInteraction.swift:167: error: Failed to get matching snapshots: Unable to perform work on main run loop, process main thread busy for 30.0s`
  - `MediaPicsUITests-Runner (98196) encountered an error (The test runner failed to initialize for UI testing. (Underlying Error: Timed out waiting for AX loaded notification))`
  - `Restarting after unexpected exit, crash, or test timeout`
  - The shard logged the simulator watchdog three times: `Shard tags hit a simulator stall; erasing and re-preparing the simulator, then retrying (retry 1 of 3)`, then 2 of 3, then 3 of 3. No retries were left after the last stall.

**What failed:** this is a different failure from attempt 2. The app's main thread stayed busy for 30 s or more while the test tried to read the UI. XCUITest could not read the element tree (UI query timeout, then main run loop busy), the simulator stalled, and the shard used up all three erase-and-retry attempts. The last retry could not even start the test runner (AX loaded notification timeout). The failing point is the same test as attempt 2, `testPhotoTagsBrowserAndDetail` around `PhotoTagsTests.swift:181`, so the Photo tags path is still the weak point.

**How to fix:**
1. Find what blocks the main thread on the Photo tags path. Prime suspect: the tags browser loads and matches photo tags (Vision/photo library scan) on the main thread. Move the scan and matching to a background queue, publish results to the view on the main actor, and show a loading state while it runs.
2. Make the test tolerant of slow work: wait for a "tags loaded" state with a bounded wait of about 20 s, and fail with a clear message (`tags: browser never finished loading`) instead of letting the UI query time out.
3. In `UIInteraction.swift:167`, retry a failed snapshot once after 2 s and then report the step name, so the log shows which element query hung.
4. Raise the simulator watchdog budget: 3 stalls on one shard is not enough headroom. Keep the erase-and-retry, but fail the shard early with a clear message after two stalls, and let a fresh job pick it up.
5. Re-run only the `tags` shard to prove the fix before another full run.
