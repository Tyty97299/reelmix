# CI failures - 2026-12-24

Addendum to docs/CI-FAILURES.md. Merge this section into docs/CI-FAILURES.md at the next pass.

## Run 51446753408 - Build, test and release - main - commit 78888567

Started 2026-12-23 21:52 UTC. Unit tests, agent-device drive, the IPA build, UI test report and 10 of 12 UI shards passed. Two shards failed:

| Shard | Test | Message | Cause and fix |
| --- | --- | --- | --- |
| Deep UI test (small) | n/a | Hosted runner lost communication with the server | Simulator infrastructure failure, not an app or test assertion. Re-run the shard. |
| Deep UI test (tags) | `PhotoTagsTests.testPhotoTagsBrowserAndDetail` | `tags: Rebuild index button not found` | The Photo tags test reached the end (search, detail and re-index steps passed) but the Photo tags browser sheet was still open with the keyboard up when it looked for `Rebuild index` in Settings. The evidence screenshot `tags-after-detail` shows the sheet over Settings. Fixed by closing the browser sheet in a loop until the `Search tags` field is gone before the Settings checks. |

Also fixed in this run: the tour, gate, dark and prompts tests now wait up to 180 s for an album to open on a slow runner. Tour and gate passed with that wait.
