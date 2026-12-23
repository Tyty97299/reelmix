# CI failures - 2026-12-23 (second log)

Addendum to docs/CI-FAILURES.md. Merge this section into docs/CI-FAILURES.md at the next pass.

## Run 51432373339 - Build, test and release - main - commit 88b71c5

Started 2026-12-23 20:36 UTC. Build, Unit tests, agent-device drive and the prompts shard passed. Two shards failed on a loaded simulator:

| Shard | Test | Message | Cause and fix |
| --- | --- | --- | --- |
| Deep UI test (tour) | `TourTests.testAlbumsPromptAndAlbumTour` (`TourTests.swift:86`) | `tour: the album did not open` | The album build took longer than the 25 s wait for `Close album`. `AlbumTests` and `makeAlbum` already waited 180 s, but tour, gate, dark and prompts still waited 25 s. Fixed in commit `fba5d63` (waits raised to 180 s). |
| Deep UI test (gate) | `GateTests.testIndexGateBlocksUntilEveryPhotoIsTagged` (`GateTests.swift:165`) | `gate: the album did not open once the gate was open` | Same cause: the 25 s wait for `Close album` was too short on a slow runner. Fixed in commit `fba5d63` (waits raised to 180 s). |

## Tags shard fix (commit 88b71c5)

The Photo tags test scrolled the open browser sheet to the top with a downward drag. That drag closes a sheet, so the search field was found but could not be focused. The test now closes the sheet, reopens Photo tags from Settings, and searches from the top of a fresh sheet.

A new full run starts from the cleanup commit on top of `fba5d63`.
