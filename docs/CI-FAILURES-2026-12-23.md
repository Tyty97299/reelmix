# CI failure - 2026-12-23 (run 51180377038)

## 2026-12-23 - branch v1.0.1-release, workflow "Build, test and release"

- Run: 51180377038 (commit 157f675), finished 2026-12-23 02:42:24 UTC, duration 4 h 44 min.
- Build job `Build MediaPics_v1.0.1.ipa` failed at step "Package Payload into an unsigned IPA" with exit code 1. The .app compiled fine (`build/Build/Products/Release-iphoneos/MediaPics.app`).
- Cause: the packaging step checks `CFBundleShortVersionString`, `CFBundleVersion`, `CFBundleIdentifier` and `CFBundleDisplayName` with PlistBuddy, then requires `DISPLAY = MediaPics`. `CFBundleDisplayName` is not in `Info.plist` (the display name comes from the project build setting), so the test fails before `cp -R` and no IPA is made.
- Fix: add `CFBundleDisplayName` = `MediaPics` to `MediaPics/Info.plist`, or relax the step to accept an empty display name and fall back to `CFBundleName`. Also print each checked value so the log names the failing field.

### Deep UI tests: 7 of 12 shards failed

- `tags`: `PhotoTagsTests.swift:181` - "Rebuild index button not found".
- `tour`: `TourTests.swift:203` - "tour-remix: photo 1 button not found".
- `viewer`: `ViewerTests.swift:70` - "tagging did not finish within 240 s".
- `bigtext`: tagging timeout 240 s, "AI album did not open the album", "Settings tab not found".
- `dark`: `UIInteraction.swift:194` - typing into `mediapics.prompt` failed, "Neither element nor any descendant has keyboard focus"; test re-ran after 3 simulator stalls and still failed.
- `small`: hosted runner lost communication with the server (infrastructure, no app fault).
- Single tests took 15-26 minutes each (tour 1588 s, tags 1425 s), so the whole run took 4 h 44 min.
- Cause: the app is very slow to answer in the simulator (indexing and tagging), and several identifiers/buttons the tests wait for are missing after the 1.0.1 UI changes. The long waits then trip the 240 s tag timeout and the keyboard-focus check.
- Fix: update the UI tests to the new 1.0.1 labels and accessibility identifiers (`Rebuild index`, photo cells, Settings tab, `mediapics.prompt`), tap the prompt field before typing, raise the tagging timeout or seed a small library for tests, and split the slow tours into smaller shards so one timeout does not fail a whole shard.

_Logged automatically from the GitHub email notice; the email was then deleted._
