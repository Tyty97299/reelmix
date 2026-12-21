# CI failures, 2026-12-21 (ReelMix / Media Pics)

Section file for failed runs of 2026-12-21. These rows are merged into `docs/CI-FAILURES.md` at the next merge.

## 2026-12-21 - branch v1.4.0 (ReelMix 1.4.0 helper)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 50863636239 | 18:00 | ReelMix 1.4.0 helper (branch v1.4.0, commit 154ffd9) | Apply the patch and push to main | The patch step itself worked (log line `Media Pics patch applied`), then `git push origin HEAD:v1.4.0` was rejected: `! [remote rejected] HEAD -> v1.4.0 (refusing to allow a GitHub App to create or update workflow .github/workflows/build-ipa.yml without workflows permission)`. The helper patch touched `.github/workflows/build-ipa.yml` as well as app files, and the Actions token has `Contents: write` but no `workflows` permission, so the whole push was refused. Nothing landed on v1.4.0 or main; the commit exists only on the runner. Second problem in the same log: the patch came from eight dpaste.com links and six of them answered `HTTP Error 429: Too Many Requests` (each still reported `downloaded ... 38636 bytes`, which is the size of an error page, not the patch), so the applied text cannot be trusted. How to fix: keep `.github/workflows/*` out of every runner push, send only Swift/app files in the patch, and apply workflow edits from outside Actions (GitHub integration or web editor with workflow permission). Stop hosting patches on dpaste: commit them under `docs/patches/` (fetched from the raw URL) or apply the edits through the GitHub integration. Re-run the helper with a patch that has no workflow file in it, and check the applied diff before pushing. |
