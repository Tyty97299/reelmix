# CI failure log (ReelMix) - 2026-12-21e

This entry belongs in `docs/CI-FAILURES.md` under `## 2026-12-21`. It is kept in its own file because the main log is large; merge it there on the next ReelMix pass.

### Run 50779177508 - Build, test and release - 15:38 UTC (started 10:25 UTC, 5 h 18 min) - main - commit e2982e2 (v1.4.0)
- Failed job/step: `Deep UI test (editor)`, `Deep UI test (templates)`, `Deep UI test (bigtext)`. Cancelled: `Deep UI test (tpl-b)` at 14:44 UTC and `Deep UI test (prompts)` at 15:38 UTC.
- What failed:
  1. `Deep UI test (editor)`: "The hosted runner lost communication with the server." The job hung in the step `Draw the app icons and sample photos` from 10:35 UTC and GitHub ended it at 11:23 UTC with the runner-communication error. No test code ran.
  2. `Deep UI test (bigtext)`: the same runner-communication error at 12:50 UTC after 49 minutes. No test failure, just a lost macOS runner.
  3. `Deep UI test (templates)`: real test failure. `ReelMixUITests/AllTemplatesTests.swift:62` `testEveryTemplateCardOpensMake` failed after 2042 s with "UI issues in shard templates". These template cards were not reachable: Golden Hour, Wanderlust, Slow Living, City Beat, Year in Review, Good Taste, Pawfect Days, Hype Cut, After Dark, Clean Canvas, Main Character (and the list was cut off in the annotation). Exit code 65.
  4. `Deep UI test (tpl-b)` and `Deep UI test (prompts)` were cancelled, most likely because the run hit the end of the macOS queue and the workflow stopped the remaining shards.
  5. `Unit tests`, `Deep UI test (export)`, `(perm)`, `(small)`, `(tpl-a)`, `(large)`, `(empty)`, `(dark)`, `(edges)`, `(tour)` and `agent-device drive` all passed. The `Build ReelMix_v1.4.0.ipa` job passed too, so the v1.4.0 IPA was built. The release publish job did not run (skipped) because render/test jobs failed.
- How to fix:
  1. Templates shard: the template cards are in the list but the UI test cannot reach them. Make each card reachable before the test taps it: put the template grid in a lazy container that builds every cell, or give each card a stable accessibility identifier and scroll it into view with `UI.scrollIntoView` before tapping. Run the templates shard alone (`xcodebuild test ... -only-testing:ReelMixUITests/AllTemplatesTests`) and confirm all 11 cards open the Make sheet. The test spends 2042 s on this, so also cut the per-card wait to about 20 s so a stuck card fails fast instead of burning 34 minutes.
  2. Editor and bigtext shards: the macOS runner was lost, so the app was not at fault. Re-run only these two jobs (`Re-run failed jobs` on run 50779177508). If they keep losing the runner, lower the parallelism of the UI matrix so fewer `macos-26-intel` runners run at once, and move the icon and sample-photo drawing step to a cached artifact instead of rebuilding it in every job.
  3. After the templates fix is pushed, re-run the full workflow so the cancelled `tpl-b` and `prompts` shards run again and the release step can publish.
