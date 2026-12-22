# CI failure log: 2026-12-22 (run 51079598925, sixth entry)

## Build, test and release: main

- **Run:** [51079598925](https://github.com/Tyty97299/reelmix/actions/runs/51079598925)
- **Commit:** `5b89e56` (main)
- **Started:** 2026-12-22 14:15:46 UTC
- **Finished:** 2026-12-22 20:46:05 UTC (6 h 30 min)
- **Result:** failed (2 of 16 jobs failed). Publish v1.0.0 was skipped because the run was red.

### Job 1: Deep UI test (gate): failed

- Job: [157720921016](https://github.com/Tyty97299/reelmix/actions/runs/51079598925/job/157720921016)
- Ran: 14:54:42 to 15:56:10 UTC
- **What failed:** the hosted macOS runner lost communication with the GitHub server. One annotation only: *"The hosted runner lost communication with the server. Anything in your workflow that terminates the runner process, starves it for CPU/Memory, or blocks its network access can cause this error."* No test failure, no assertion. The job log is no longer downloadable (`BlobNotFound`), so the exact step is unknown.
- **How to fix:** this is the same lost-runner pattern as earlier runs (51016990078, 51085642086). It is infrastructure, not app code. Re-run the failed jobs and confirm the shard is green. If it repeats on the same shard, move the gate shard to a lighter simulator or split it, since 12 macOS runners start at once in this workflow.

### Job 2: Deep UI test (dark): failed

- Job: [157720921059](https://github.com/Tyty97299/reelmix/actions/runs/51079598925/job/157720921059)
- Ran: 15:27:18 to 17:23:59 UTC
- **What failed:** `MediaPicsUITests.DarkModeTests/testDarkTour` failed twice, at 15:55:52 and again at 16:18:11, each after 10 to 11 minutes.
  - Error: `MediaPicsUITests/UIInteraction.swift:206: Failed to get matching snapshots: Unable to perform work on main run loop, process main thread busy for 30.0s`
  - The shard also logged three simulator stalls (*"Shard dark hit a simulator stall; erasing and re-preparing the simulator, then retrying (retry 1, 2, 3 of 3)"*) and ended with exit code 65.
- **How to fix:** the app's main thread blocks for over 30 s during the dark-mode tour, so XCUITest cannot take snapshots. Two things to do:
  1. Find what blocks the main thread at that point: the dark-mode tour loads the album/tour screens; check for sync work on the main thread (photo loading, thumbnail generation, or `Photos` library calls) and move it to a background queue.
  2. Make the tour resilient: increase the snapshot timeout, and in `UIInteraction.swift` wait for the app to be idle (for example poll `app.waitForExistence` / a hittable element) before requesting snapshots. A 30 s stall on a 3.4 GHz CI simulator points at a real hang, not slow CI.

### Note

Job logs for this run expired and returned `BlobNotFound`, so the failure detail above comes from the check-run annotations. The runner stall and the main-thread block are both real and must be fixed in the app before the dark shard can pass.

