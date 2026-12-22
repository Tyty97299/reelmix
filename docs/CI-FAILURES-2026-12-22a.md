# CI failures - 2026-12-22

Side log for the day. Entries also belong in `docs/CI-FAILURES.md`; this file is used when that file is being edited by another job at the same time, so no entry is lost.

## 2026-12-22 03:54 UTC - "ReelMix 1.4.0 helper" - run 50967237182 - branch v1.4.0 (2231c74)

- Workflow: `ReelMix 1.4.0 helper` (event: push)
- Job: `run`, job id 157343709202, failed step 3 "Apply the patch and push to main"
- Result: failure, exit code 1, run took 14.0 s
- Log: https://github.com/Tyty97299/reelmix/actions/runs/50967237182

### What failed

`python3 Tools/_apply_patch.py` runs `git apply --check /tmp/mediapics-delta8.patch` and the patch does not apply:

```
error: patch failed: docs/BUILD-LOG.md:38
error: docs/BUILD-LOG.md: patch does not apply
subprocess.CalledProcessError: Command '['git', 'apply', '--check', '/tmp/mediapics-delta8.patch']' returned non-zero exit status 1.
```

The job stopped before it committed or pushed anything, so `main` and `v1.4.0` were not changed by this run. The job's message was `Media Pics 1.0.0 tests: fix gate scroll, trim albums shard, widen layout states`.

### Why

The patch was cut against an older `docs/BUILD-LOG.md` (it expects the file to have more than 38 lines of the old text). The build log on `v1.4.0` has changed since the patch was made, so the context lines no longer match. This is the known helper style of failure: a pre-built patch plus a moving build log.

### How to fix

1. Do not rebase the old patch by hand. Build the change on the current branch tip instead: check out `v1.4.0` and make the edits there.
2. Keep `docs/BUILD-LOG.md` out of hand-made patches. Have the helper append its own log line at the end of the file instead of patching a fixed line range.
3. When a patch must be used, create it with `git diff` from the exact commit the workflow checks out (`2231c74` here), and add `git apply --3way` so a shifted context can still apply.
4. Add a guard in `Tools/_apply_patch.py`: on `--check` failure, print the patch and the current file head, then exit non-zero with a clear message, so the next run is diagnosable from one log read.

## 2026-12-22 03:58 UTC - "Build, test and release" - run 50935814410 - branch main (a7d0993)

- Workflow: `Build, test and release` (event: push)
- Result: run failed after 3 h 27 m 18 s. 11 of 14 jobs passed, including `Unit tests`, `Build MediaPics_v1.0.0.ipa`, `agent-device drive` and the small, large, dark, empty, bigtext, prompts, viewer and tour UI shards.
- Log: https://github.com/Tyty97299/reelmix/actions/runs/50935814410

Three UI shards failed, all in "Run the UI test shard" (step 10, exit code 65):

### Deep UI test (gate) - job 157239302072

- `GateTests.swift:161` failed in `GateTests.testIndexGateBlocksUntilEveryPhotoIsTagged` after 297 s.
- Message: `UI issues in shard gate: gate: Continue tagging button not found gate: the gallery did not report All photos tagged gate: AI album button was not enabled after tagging finished`

### Deep UI test (tags) - job 157239302255

- `PhotoTagsTests.swift:172` failed in `PhotoTagsTests.testPhotoTagsBrowserAndDetail` after 799 s.
- Message: `UI issues in shard tags: tags: search field could not be focused`

### Deep UI test (albums) - job 157239302324

- `UIInteraction.swift:206` failed in `AlbumTests.testAlbumsGalleryAndControls` twice: 3459 s and 1096 s. Test time outran the 297 s of the other shards by a lot.
- Message: `Failed to get matching snapshots: Unable to perform work on main run loop, process main thread busy for 30.0s`
- The shard hit a simulator stall three times (retries 1, 2 and 3 of 3, each after erasing and re-preparing the simulator) and failed on the last one.

### What it means

- The gate test walks the whole first run: tag every photo, then build an AI album. It looks for a "Continue tagging" button and for the "All photos tagged" line, and it wants the AI album button enabled at the end. All three checks failed, so the test timed out partway through the run (297 s is short for a first-run flow that tags the whole library).
- The tags test could not focus the search field on the detail screen, then ran 799 s, so it was probably stuck waiting on the keyboard or on a scrolling list.
- The albums test stalled the simulator on the main thread, which is typical of a heavy main-actor loop: indexing or drawing a whole album on the main thread blocks XCUITest snapshots.

### How to fix

1. Gate: raise the shard time limit or tag only a small, fixed set of photos in this test (the sample library is generated, so cap it at about 12 photos for the gate shard). Wait for the tagged progress text instead of one fixed button, and assert the AI album button with an expectation of 60 s rather than immediately.
2. Tags: scroll the detail screen to the search field before tapping, then assert `hasKeyboardFocus` with a 10 s wait. Do not assume the field is on screen at first paint.
3. Albums: move photo indexing and thumbnail work off the main actor (a detached task with `@MainActor` only for UI updates) so the app answers snapshots while it works. Then add a smaller album shard, since 3459 s per attempt will keep hitting the runner limit.
4. Keep the simulator stall retry as is, but fail fast after the third attempt with the artifact name in the message, so the cause is obvious in the title.
