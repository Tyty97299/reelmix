# CI failures - 2026-12-26 (v1.0.8 pass)

Section file. Merge these rows into the top of docs/CI-FAILURES.md, then delete this file.

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| [51950332333](https://github.com/Tyty97299/reelmix/actions/runs/51950332333) (d1649a5) | 2026-12-26 16:32:47 | Build, test and release | Deep UI test (features) > Run the UI test shard | `FeatureV108Tests.swift:231` XCTAssertTrue failed: "the new album made from the selection did not show in the gallery" (test `testAlbumVideoAndMultiSelect`, 571 s, exit code 65). Fix: after the multi-select add-to-album action finishes, the gallery must reload and show the new album before the test reads it. Post the selection change and refresh the album list, and let the test wait on a stable album-count predicate before scrolling. |
| [51950332333](https://github.com/Tyty97299/reelmix/actions/runs/51950332333) (d1649a5) | 2026-12-26 16:32:47 | Build, test and release | Deep UI test (prompts) > Run the UI test shard | Hosted runner lost communication with the server after 3 h 41 m. This is infrastructure, not app code. Fix: re-run the failed jobs. If it repeats, split the prompts shard or lower its photo count so one job does not hold a runner for hours. |
