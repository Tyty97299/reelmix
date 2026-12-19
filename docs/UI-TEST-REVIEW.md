Tested build: ReelMix 1.2.0 (build 3), iPhone simulators on macOS 26 runners with Xcode 26.6 and iOS 26.5. Shards cover a regular iPhone (iPhone 17 Pro), a large iPhone, a small iPhone (SE class), large accessibility text, dark mode, denied and empty photo library, and every tab, template, prompt, editor control, shot editor control, saved reel and export. Every step saves a screenshot and an accessibility tree; the exact totals are in `UI-TEST-SUMMARY.json`.

## App bugs found by the test and fixed in 1.2.0

1. **Rendered video text was upside down.** The Editor preview showed the hook ("2026 IN PHOTOS") and shot captions ("DEC") rotated 180 degrees, so every exported video would carry upside-down text. Cause: `TextOverlayRenderer.makeTextImage` flipped the Core Graphics context (translate + scale y -1) and then drew with Core Text, which is already upright in a bitmap context. The flip was removed; hook, shot captions, end-card title and subtitle now render upright.
2. **Opening Settings could freeze the whole app for minutes.** `AppModel` read `SystemLanguageModel.default.availability` (Apple Intelligence) synchronously on the main thread at launch, on app activation and in Settings `onAppear`. On a loaded simulator the call blocked for more than 5 minutes: the UI stopped answering, the accessibility snapshot timed out and the tour shard failed. `AppModel` now starts with `.unknown`, runs the check once off the main thread and refreshes it in the background when the app becomes active. Settings stays responsive and shows the honest fallback text until the answer arrives.
3. **The multi-line prompt fields trapped the keyboard.** The Make prompt, the Editor "Change it with words" field and the shot "Lower caption" field are multi-line, so the keyboard Done key inserted a newline and the keyboard stayed up; the only way out was to build. The UI tests spent up to four minutes per prompt trying to hide it. The screenshot evidence shows the keyboard toolbar Done pill above the keyboard, but tapping it left the keyboard up in the multi-line field. Make and Editor now show a Done button above the keyboard that also resigns the first responder (`resignFirstResponder`), and Make, Editor and the Shot editor put the keyboard away as soon as you scroll (`.scrollDismissesKeyboard(.immediately)`); the shot editor already has Done in its navigation bar.
4. **Home: the "Scan again" chip sat under the floating + button on the smallest iPhone.** The chip now keeps clear of the + button.
5. **Accessibility labels.** The Make prompt, "Change it with words" and "Lower caption" text fields had only placeholders; they now have labels ("Describe your reel", "Describe your changes", "Lower caption"). Trees report 0 buttons without a label or identifier in every shard.

## Test-harness problems found and fixed (not app bugs)

- Dragging down inside a sheet dismissed the sheet; the macOS tests now close sheets with Close/Done and reopen from Home.
- The iOS 26 photo permission alert can appear more than 8 seconds late on a loaded runner; the wait was raised, and the test taps "Allow Photo Access" again if needed.
- The iOS 26 "Rebuild photo index?" confirmation is a popover bubble with only the destructive action; the tests tap outside to cancel and tap the bubble to confirm.
- `UI.findAlertButton` compared ASCII "don't allow" against iOS's "Don’t Allow" (typographic apostrophe, U+2019), so the permission test never saw the alert's deny button and the system alert blocked the screen; it now normalises the apostrophe before matching.
- `TourTests` waited 150 s for the first scan of 42 photos while saving a screenshot every half second, which slowed the scan itself; the budget is now 300 s and the scanning screenshots are capped at 24.
- `BuildExportTests` (export shard) started by tapping "Open & edit" on the Reels tab, but a fresh simulator has no saved reel, so the test used to stop after one screenshot and never tested template switching, caption styles, Update preview, Rebuild with this, export, share or delete. It now builds a reel first when the Reels tab is empty, and handles the iOS 26 confirmation popover in the delete dialog.
- `UI.closeSheet` dragged the sheet down when its Close button was scrolled out of view; on a long sheet that only scrolls back to the top, so the empty Make sheet logged "Make a reel button not found after closing the sheet". It now scrolls the sheet to the top and taps Close.
- The empty-library shard launched with the simulator's 6 built-in Photos samples, so it was testing a normal library. The app now honours `-reelmix.emptyLibrary` (a launch argument next to the existing `-reelmix.tab`, `-reelmix.open` and `-reelmix.prompt` hooks) so `PhotoLibraryService.fetchAllAssets` returns nothing and the real empty states and alert are exercised. The build wait went from 18 s to 45 s.
- `UI.dragUp`/`dragDown` queried every nested ScrollView first, which cost 40 to 100 seconds per drag on the Editor screen. They now use plain screen coordinates (about 2 seconds per drag). The editor shard was split into `editor` and `export`, the template build shards take fewer playback and progress shots, and long scroll-to-top loops were shortened so every job stays under the 55 minute limit.
- agent-device (pinned 0.22.7) prepares its runner slowly on the cloud runners and its snapshot backend reports "regular iOS snapshot presentation requires a valid viewport" after slow accessibility work; the alert accept call hit the XCTest runner watchdog. It did press real UI in the last run (Allow Photo Access, 15 evidence steps). The job installs the built app with `xcrun simctl install`, is trimmed and short, and stays non-blocking; the 14 XCUITest shards are the source of truth.

## Behaviour confirmed (not bugs)

- The library shows 42 photos because CI seeds 36 generated sample photos plus 6 stock simulator photos.
- ReelMix is portrait-only on iPhone by design (`UISupportedInterfaceOrientations` = portrait), so rotating the simulator keeps the portrait UI.
- Template cards show a horizontally scrolling chip row, so the fourth chip peeks in from the right edge on purpose.
- The "ghost" percentage in a build progress screenshot is the numeric roll animation captured mid-frame.

## Limits

- Everything here ran in the iPhone simulator. Vision scanning, Apple Intelligence answers and final video playback still deserve a check on a real iPhone.
- Apple Intelligence availability in the simulator depends on the host Mac; on runners without it ReelMix falls back to the on-device rules, which is the designed behaviour.
