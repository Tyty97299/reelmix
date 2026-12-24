# CI failures - 2026-12-24 (second log)

Addendum to docs/CI-FAILURES.md. Merge this section into docs/CI-FAILURES.md at the next pass.

## Run 51480215709 - Build, test and release - main - commit 6b57b74

Started 2026-12-24 01:12 UTC. Unit tests, agent-device drive, the IPA build and 11 of 12 UI shards passed. Two shards failed:

| Shard | Test | Message | Cause and fix |
| --- | --- | --- | --- |
| Deep UI test (empty) | n/a | `Failed to CreateArtifact: Failed to make request after 5 attempts: Request timeout` | GitHub artifact upload timed out; no test assertion failed. Re-run the shard. |
| Deep UI test (tags) | `PhotoTagsTests.testPhotoTagsBrowserAndDetail` | `tags: Rebuild index button not found` | After the search was cleared, the list stayed scrolled down with the keyboard up, so the first tag row sat under the header and was not hittable. The detail block was skipped and the browser sheet stayed open. Fixed by closing and reopening the Photo tags sheet before opening the detail, and by reporting a clear issue if the first row is still not hittable. |
