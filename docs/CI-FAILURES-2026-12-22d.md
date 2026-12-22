# CI failure log (ReelMix / Media Pics) - 2026-12-22, part d

Second entry for the same run after its re-run attempt. Part c holds attempt #1.

## 2026-12-22

### Run 51016990078, attempt #2 - Build, test and release - main - commit 6374036
- Failed job/step: `Deep UI test (tags)` (job 157620717824, macos-26-intel), step "Run the UI test shard".
- What failed: attempt #2 of the run with the fixed tags test failed again on the tags shard. The job started at 11:51:59 UTC, built the app and the UI tests, then sat in "Run the UI test shard" until the job ended as failed at 13:24:28 UTC. That is about 81 minutes inside the shard, the same long wait seen in attempt #1. Every other job in this attempt passed: unit tests, the gate, bigtext, small, large, empty, perm, viewer, dark, tour, prompts, agent-device drive, and `Build MediaPics_v1.0.0.ipa`. Because the tags job failed, the `Publish` job did not run, so no Media Pics IPA was published for this run. The job log archive was not available from the API at the time of this entry (`BlobNotFound`), so the exact assertion line is not captured here; the attempt #1 entry in `docs/CI-FAILURES-2026-12-22c.md` holds the last known assertion (`search field could not be focused`).
- How to fix: treat the tags shard as too slow and too brittle rather than as a one-off. In `PhotoTagsTests` (testPhotoTagsBrowserAndDetail): search for the search field with a wait on existence and on `isHittable`, dismiss any keyboard or sheet first, scroll it into view, and tap it before typing. Replace the long implicit wait with a bounded 20 to 30 s expectation, and add a screenshot plus element tree dump on failure so the next run explains itself. Add a per-step timeout on "Run the UI test shard" (for example 20 minutes) so a hang fails fast instead of burning 80 minutes. Then re-run only the failed jobs so `Publish` can release `MediaPics_v1.0.0.ipa`. Still do not publish the v1.4.0 IPA from run 50779177508.
