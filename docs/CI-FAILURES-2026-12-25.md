# CI failure log 2026-12-25 (v1.0.2)

| Run | UTC | Workflow | Failed job | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 51692100209 (attempt 1) | 00:58 | Build, test and release (main, commit 61518f5) | Deep UI test (tour) | Build, unit tests, agent-device, albums, prompts, viewer, gate, dark, small, large, bigtext, empty, perm, tags and UI test report passed. The tour job ended as failure about 43 minutes after it started, with the steps `Report UI test failures`, `Collect the UI evidence`, `Upload the UI evidence tour` and `Upload the UI logs` still pending and no tour artifacts uploaded. The runner went away before the test reported, so this was a runner loss, not a test or app failure (tour passed in run 51659929427). No code change. Rerun of failed jobs only (run attempt 2) passed tour, UI test report and Publish v1.0.2. |
