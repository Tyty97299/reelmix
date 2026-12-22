# CI failure log - 2026-12-22 (Media Pics 1.0.1, run 51181375562)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 51181375562 | 22:33 | Build, test and release (main, commit e2bbc68) | Build MediaPics_v1.0.1.ipa: Package Payload into an unsigned IPA | The app compiled (`** BUILD SUCCEEDED **`) and the IPA step failed its Bundle check: the workflow test compared `CFBundleDisplayName` with `MediaPics` (no space), but the built Info.plist has `Media Pics`. The v1.0.1 workflow was copied into the branch by hand and the space was lost in that line. How to fix: set the check back to `test "$DISPLAY" = "Media Pics"` in `.github/workflows/build-ipa.yml`, then push (the workflow file can only be changed from outside Actions). Fixed in the next commit; the other checks and steps were unchanged. |
