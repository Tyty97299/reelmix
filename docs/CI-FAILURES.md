# CI failure log (ReelMix)

Every GitHub Actions failure notice is written here with what failed and how to fix it, then the email is deleted.

## 2026-12-18 - branch main (v1.0.0 builds)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 50361353083 | 18:34 | Build, test and release (main, commit 3aae0ae) | Build for a generic iOS device without signing; Run the unit tests; Build the app for the simulator | Xcode itself crashed while reading `ReelMix.xcodeproj`, before compiling any code: "** INTERNAL ERROR: Uncaught exception while building ** Uncaught Exception: -[XCConfigurationList remoteContainerItem]: unrecognized selector sent to instance" with `-[PBXTargetDependency target]` on the stack (exit code 134, Abort trap: 6). In `project.pbxproj` a `PBXTargetDependency` (most likely on the unit test or simulator screenshot target) points at a UUID whose object is an `XCConfigurationList` instead of a `PBXTarget` or `PBXContainerItemProxy`, so Xcode gets the wrong object type when it reads the target dependency. How to fix: open `ReelMix.xcodeproj/project.pbxproj`, check every `PBXTargetDependency` `target = ...` UUID and its `PBXContainerItemProxy` `containerPortal`, `proxyType` and `remoteGlobalIDString` values, and point them at the real `PBXNativeTarget` object IDs (all UUIDs unique across object types), or regenerate the project file with XcodeGen or Tuist so the IDs stay consistent; then run `xcodebuild` locally and push. All three jobs failed on the same project parse, so no tests, screenshots, IPA or release assets were produced. |
