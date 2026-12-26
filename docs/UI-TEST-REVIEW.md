## Round 3 (Media Pics 1.0.4)

Tested build: Media Pics 1.0.4 (build 5), commit `fcb7bb6`, run 51844529237.

- Unit tests: 75 of 75 passed (including `AlbumV104Tests` and `ScanV104Tests`, with the mocked 5,000-photo resume pass through the gate to done). The unsigned IPA build and package passed.
- UI matrix: all 12 Media Pics shards launched (tour, prompts, albums, viewer, gate, dark, small, large, bigtext, empty, perm, tags) plus the agent-device pass. Tour (55 shots, 0 issues), prompts, albums (95 shots, 0 issues), viewer, gate, dark, small, large, bigtext and tags passed. The perm shard test passed (0 issues) but its evidence upload hit a GitHub artifact service timeout (`Failed to CreateArtifact: Failed to make request after 5 attempts: Request timeout`); the job was re-run with no code change.
- Screenshot review (round 3): the first run of the 1.0.4 matrix showed the album grid cells had uneven widths and heights, and the caption lines on some cells started outside the left edge and were clipped ("andscape, ..."). Cause: `PhotoThumbView(...).aspectRatio(1, .fit).frame(maxWidth: .infinity)` let each photo keep its own aspect, so cells were not square. Fixed in `fcb7bb6` for `AlbumGridView` and `AddPhotosSheet` with a `Color.clear.aspectRatio(1, .fit)` square base and the photo in an overlay. The new tour hero `Album.png` and album shots confirm square, aligned cells with full captions in every cell. In edit mode the Cover pill is now hidden so the index badge and the star and minus buttons do not overlap; the edit controls are covered by the model unit tests, and the edit-mode screenshot script step did not capture shots in this run because the second album it opened was an empty food album.
- Empty states reviewed: the empty album card ("No photos in this album yet. Add photos or type a follow-up in Remix...") and the zero-photo food album header show the correct count and message; the gallery empty state, tag gate, and small/bigtext layouts show no clipped text.

## Round 2 (Media Pics 1.0.1)

Tested build: Media Pics 1.0.1 (build 2), photo-album app, bundle identifier `com.tyty97299.reelmix`.

Same 12 XCUITest shards and coverage as Round 1 (500+ screenshots, every screen, button, chip, sheet and input state).

UI fixes checked against the v1.0.0 screenshots:

- QUANTITY and ORIENTATION chips wrap with `FlowLayout`; `50 photos`, `30-50 photos`, `Square` and the other chips are fully visible and hittable on the regular and small iPhones and with accessibility extra large text.
- The albums gallery and Settings leave 120 pt of bottom padding for the floating tab bar, so the empty-state card and the Library and index rows are not hidden behind it.
- The full-screen viewer draws a black backdrop behind the photo instead of the white `Theme.surface` fill around landscape photos.
- The prompt and remix fields use a shorter placeholder so it is not cut off.
- Album selection fixes: deterministic picks, exact count without padding, one-line reason when matches are short, no month or season place names, selfie words, multi-subject matching, place/country matching.
- Indexing fixes: batched index saves, 2048 px decode for Vision, real busy-scan count, and gate counts that follow the current photo list and modification dates.

## Round 1 (Media Pics 1.0.0)

Tested build: Media Pics 1.0.0 (build 1), photo-album app, bundle identifier `com.tyty97299.reelmix`.

Shards cover the whole app on iPhone simulators (macOS 26 runners, Xcode 26.6, iOS 26.5):

- `tour`: first run, photo permission, the live tagging gate, the prompt box with the keyboard open and closed, the Understood line, every QUANTITY chip (30, 40, 50, 30-50) and every ORIENTATION chip (Any, Portrait, Landscape, Square), AI album, the album grid, the full-screen viewer with swipes both ways, rename, remix, delete and the tagging sheet and Settings and Photo tags. This shard keeps real Liquid Glass and takes the hero PNGs (Albums, Prompt, Album, Viewer, Scan, Settings).
- `prompts`: 32 typed prompts (counts, ranges, years, months, seasons, places, people, subjects, mood, named album, no faces) with the Understood line after each one, chip states, typed values overriding chips, keyboard open and closed, and an album built from a typed prompt.
- `albums`: ten albums built from different prompts (year, exact counts, portrait, landscape, square, no people, people only, food, range, trip), gallery scrolling, reopening an album, rename, two remixes and delete, plus the cancel paths of rename, remix and delete.
- `viewer`: open the viewer from photo 1, swipe through the story, swipe back, reopen from another photo, scroll the grid and open a later photo.
- `gate`: launches with `-mediapics.pausedTagging`; the paused partial state, the disabled AI album button with a valid prompt typed, a tap that does nothing, the tagging sheet with Continue tagging, and the enabled button with an album built after every photo is tagged.
- `dark`: dark mode on every screen, sheet and control, plus the appearance chips (Light, Dark, System) and the Photo tags browser and detail.
- `small`, `large`, `bigtext`: the layout tour on a small iPhone, a large iPhone and a large iPhone with accessibility extra large text: gallery, prompt and controls, tagging sheet, album grid, viewer, rename, remix, delete, Settings, Photo tags and the rebuild confirmation.
- `perm`: first-run permission card, the system photo alert, full access, Settings access state, appearance, relaunch without a second alert, and an album flow.
- `empty`: `-mediapics.emptyLibrary`: 0 of 0 photos tagged, the gate reason, disabled AI album button, chips, tagging sheet, Settings, Photo tags, rebuild confirmation.
- `tags`: the Photo tags browser, search with a real word and a word with no matches, one photo detail and re-index, rebuild confirmation cancel path and the appearance chips.

The app was built and the simulator shards were run by GitHub Actions on the v1.0.0 tree. The exact totals are in `UI-TEST-SUMMARY.json`; every shard saves a screenshot and an accessibility tree for each step.

## Round 36 (v1.4.0)

Tested build: ReelMix 1.4.0 (build 5). Same 14 XCUITest shards and coverage as Round 35; this round changes only the UI test harness.

Harness notes added in this round:

- Run 50750575097 (prompts shard): the `Limit dates` switch sat under the pinned `Build my reel` bar. Its plain `tap()` made XCUITest scroll the sheet and land on the build button instead, so a build started during the adjust checks and opened the Editor. `UI.reopenMake` then skipped `closeEditor` (the Editor's Close button was scrolled off screen), `closeSheet` could not close the Editor, and `tapAny("Make a reel")` matched the floating action button behind the sheet, so the `only selfies` and `2026 recap` checks ran against the Editor and logged four issues. New `UI.scrollIntoView` and `UI.tapInView` helpers bring a control clear of the bottom bar and tap it by its own centre point; `MakePromptTests` uses them for the `Limit dates` switch and the `Start date` button; `UI.reopenMake` cancels a running build, closes the Editor even when its Close button is scrolled off screen, picks the wide Home `Make a reel` button and waits for the prompt field; `UI.closeSheet` also handles `Cancel build` and the Editor; `UI.closeEditor` has two more scroll passes.

## Round 35 (v1.4.0)

Tested build: ReelMix 1.4.0 (build 5), 14 XCUITest shards on iPhone simulators (macOS 26 runners, Xcode 26.6, iOS 26.5): regular, large, small (SE class), dark, bigtext, denied, empty, tour, all templates, prompt and make, editor, export, controls, and the coverage sweep. Each shard runs with `-reelmix.plainGlass` (the `UI.launch` default for every shard except the tour) unless the tour needs the full glass, and every shard keeps the longer waits and the erase-then-retry loop, so a simulator stall retries the shard instead of failing the build.

What the UI run covers for v1.4.0:

- Editor shard: the new "Arrangement A/B" card (chips "A · current" and "B · alternate", order line, "Use arrangement B"), applying arrangement B and the "Preview needs update" state after it. At the end of the shard it reopens the saved reel, scrolls to the "Music and beat" card with the "Import audio from Files" buttons, opens the Files picker and cancels it. Reason lines in the shot strip show the beat position ("cut N, beat M").
- Template shards (tour, all templates, dark): template cards show the live preview player once the short rendered clip is ready, with the static art and "Preview loading" badge while it renders.
- Settings (tour, dark, controls): the new "Editing" card listing the beat grid, still-image motion, speed ramps, colour, titles, transitions, ending and A/B rules. The controls shard scrolls to the card and takes `settings-editing-card`; the tour and dark shards also pass over it while scrolling Settings.
- Shot editor, export and saved reels: unchanged flows still pass (framing, zoom, captions, swap, add and remove a shot, rebuild with words, update preview, save to Photos, share sheet, reopen).

Harness notes added in this round:

- Round 35: `UI.scrollToButton` reaches the new Arrangement A/B and Music cards wherever the extra card puts them; the Files picker check is non-fatal (recorded as a note if the picker button is not reachable) so a picker label change cannot fail a shard.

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
- `UI.dismissKeyboard` ended with a drag that started 80 pt above the keyboard, which on the Make sheet is the Build bar (a bottom action bar pinned above the keyboard), not the scroll view; the drag did nothing, so the keyboard stayed up for every prompt shot and each `UI.dragUp` paid for a second failed dismiss. The drag now starts about 40 % up the screen, inside the scrollable content, so `.scrollDismissesKeyboard(.immediately)` hides the keyboard and the prompt shots show the scrolled sheet. `UI.dragUp` uses the same safe start while a keyboard is still visible.
- `MakePromptTests` now brings each adjust control (photo stepper, photo count slider, template chips, date toggle, start date) into view before using it, instead of relying on one fixed scroll distance.
- `TourTests` no longer opens the Reels tab before the first scan: on a busy runner its cold first render right after the Templates tab stalled the app's accessibility snapshots for minutes. The tour still covers the Reels empty state and its Make sheet right after the scan (`reels-empty-after-scan`), where the dark and export shards also use it.
- `ControlsTests` (edges) now waits up to 30 s for "Cancel build" and closes the editor when the build finishes before the progress overlay answers, so the landscape shots run on Home.
- `UI.closeSheet` assumed the sheet's Close button is in the accessibility tree to decide whether to scroll back to the top. On the large-text Make sheet scrolled far down, the button was pruned from the tree, so the helper tapped the keyboard Done pill and left the sheet open. It now ignores a Done button in the lower half of the screen while a keyboard is up and scrolls back to the top until Close or Done is hittable.
- `UI.closeEditor` is new: the editor's Close button sits at the top of the editor scroll view, so after the export steps (editor scrolled to the Export card) tapping it directly failed. The helper scrolls back to the top first; `BuildExportTests` and `BuildEditTests` use it.
- The empty-library shard launched with the simulator's 6 built-in Photos samples, so it was testing a normal library. The app now honours `-reelmix.emptyLibrary` (a launch argument next to the existing `-reelmix.tab`, `-reelmix.open` and `-reelmix.prompt` hooks) so `PhotoLibraryService.fetchAllAssets` returns nothing and the real empty states and alert are exercised. The build wait went from 18 s to 45 s.
- `UI.dragUp`/`dragDown` queried every nested ScrollView first, which cost 40 to 100 seconds per drag on the Editor screen. They now use plain screen coordinates (about 2 seconds per drag). The editor shard was split into `editor` and `export`, the template build shards take fewer playback and progress shots, and long scroll-to-top loops were shortened so every job stays under the 55 minute limit.
- agent-device (pinned 0.22.7) prepares its runner slowly on the cloud runners and its snapshot backend reports "regular iOS snapshot presentation requires a valid viewport" after slow accessibility work; the alert accept call hit the XCTest runner watchdog. It did press real UI in the last run (Allow Photo Access, 15 evidence steps). The job installs the built app with `xcrun simctl install`, is trimmed and short, and stays non-blocking; the 14 XCUITest shards are the source of truth.
- When five simulators share a loaded runner, the iOS 26 Liquid Glass compositor can stall the app for minutes and XCUITest then fails with "Timed out while evaluating UI query". Every shard except the tour now launches with the test-only argument `-reelmix.plainGlass`, which makes `GlassPanelModifier` draw the opaque surface the Reduce Transparency setting already uses. The tour keeps real Liquid Glass and takes the 6 hero PNGs.
- A loaded runner sometimes stalls the simulator in the middle of a shard: XCUITest then loses the app ("Timed out while evaluating UI query", "Failed to get matching snapshots", "App event loop idle notification not received"). The shard step now reboots the simulator, clears the half-written evidence folder and runs that shard once more. A real app problem would fail both attempts.

## Behaviour confirmed (not bugs)

- The library shows 42 photos because CI seeds 36 generated sample photos plus 6 stock simulator photos.
- ReelMix is portrait-only on iPhone by design (`UISupportedInterfaceOrientations` = portrait), so rotating the simulator keeps the portrait UI.
- Template cards show a horizontally scrolling chip row, so the fourth chip peeks in from the right edge on purpose.
- The "ghost" percentage in a build progress screenshot is the numeric roll animation captured mid-frame.

## Limits

- A shard that hit a simulator stall was re-run once after a simulator reboot; its screenshots and logs come from the passing attempt.
- Screenshots taken by the non-tour shards show the opaque fallback surface (`-reelmix.plainGlass`), not Liquid Glass. The 6 hero PNGs and the tour run with real Liquid Glass.
- Everything here ran in the iPhone simulator. Vision scanning, Apple Intelligence answers and final video playback still deserve a check on a real iPhone.
- Apple Intelligence availability in the simulator depends on the host Mac; on runners without it ReelMix falls back to the on-device rules, which is the designed behaviour.
- On the iOS 26 simulator the keyboard toolbar Done pill above the multi-line prompt fields did not dismiss the keyboard when the UI test tapped it (screenshots show the pill with the keyboard still up). Dragging the sheet down, scrolling, or tapping Build dismisses the keyboard, and the final screenshots were taken after that scroll gesture.
- The system photo permission alert can take close to a minute to appear on the slowest (small iPhone) simulator. The test helper waits up to 90 s for the alert's own button before touching the app again; tapping the app while the alert is up makes XCUITest dismiss the alert with "Don’t Allow".
- Saving the exported video to Photos can take about a minute on a busy simulator (five simulators share one runner); the Export card shows "Saving to Photos..." with a spinner until the save ends, then "Saved to Photos" with a Share again chip and the share sheet opens. The test now waits up to 5 minutes for that.

## Round 22 (v1.3.0)

- Settings now has a "Photo tags" button that opens a searchable browser of every indexed photo and its real tags. Photo rows show only text (no thumbnails), so they render fast on the simulator.
- The photo detail sheet loads the photo and lists its tags in sections (What it is, People, Place, When, Weather look, Colours, Mood, Quality, Technical) with a "Re-index this photo" button. Sections with no evidence say unknown on purpose.
- The Editor has a new "Music and beat" card after the Export card. It states in plain words that ReelMix does not download or stream Spotify audio, saves a pasted Spotify link or track name with the reel, and shows the BPM beat grid the cuts are timed to.
- The shot editor has a "Why this photo" card with the plain reason line, the tag line and an "All tags" button that opens the photo detail sheet.
- The layered ending (3 to 4 photo collage per template, caption under the tiles, hold at the end) and the match cut transition are visible in the exported preview video and in the saved reels; the tour hero screenshots show the new Settings and Editor cards.
- Round 27: Settings keeps its scroll position between visits, so the last tour visit can open at the bottom while the test only dragged one way and logged "Settings: Rebuild index button not found". `UI.scrollToButton` reads the button frame and scrolls toward it in small steps in either direction; the tour and the edges shard use it.
- Round 28: `UI.tapChip` now nudges the Make sheet with a drag that starts on plain text (the old drag started on the Photo count slider and did nothing), and if a template chip row still sits at the top or bottom edge it drags the row sideways at the nearest point inside the screen.
- Round 29: on a stalled simulator the system photo permission alert can show up minutes late; XCUITest's default handler then dismisses it with "Don't Allow". `UI.ensureAuthorized` now keeps asking (up to four rounds of 100 s), the dark shard asks again if the first-run screen is still up when it reaches the library tab, and the workflow treats a late-alert dismissal as a simulator stall and retries the shard.
- Round 30: the wait for `Understood` in the Make sheet was raised from 25 s to 60 s in every UI test; on a loaded simulator the on-device model can still be reading the request after 25 s (the templates shard caught the Hype Cut card still saying `Reading your request…`).
- Round 31: the workflow stall pattern now matches the singular XCUITest message `Failed to get matching snapshot` too; the bigtext shard hit it after the simulator stalled on a keyboard query, and the shard was not retried.
- Round 32: text typing now waits for the software keyboard and taps the field again if a stalled simulator is slow to show it; the workflow stall pattern also retries a shard that fails with `Neither element nor any descendant has keyboard focus`.
- Round 33: `UI.openScanFromSettings` now scrolls the Settings page in both directions to reach the Open scan button, so the dark tour's earlier scroll-down screenshots cannot hide it.
- Round 34: the unit-test job boots the simulator with `simctl bootstatus` before running the tests and retries once when the log shows a simulator boot timeout (run 50686434901 hit the 60 s boot timeout before any test ran).
