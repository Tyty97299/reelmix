# ReelMix

ReelMix turns the photos already on your iPhone into TikTok-ready videos. It uses Apple's Vision framework to understand your library, templates with real shot plans, and Apple Intelligence (when available) to understand a plain-language request. Everything runs on the iPhone. There are no accounts, no ads, and no network calls.

## What it does

- Scans every photo and video with Vision: scene labels, faces, people, animals, text, attention focus, aesthetics score and utility flag. Feature prints and metadata stay in a local index.
- Picks photos for you with hard rules, quality ranking and duplicate suppression. Every slot says why it was picked in one plain line.
- Ships 12 real templates, including Slow Living and City Beat, each 1080x1920 at 30 fps, H.264 MP4, with a fixed shot plan, motion, transitions, text safe zones and a Core Image color grade.
- Keeps a Saved reels tab on the iPhone: every built reel stores its plan and a local MP4 copy so it can be reopened, re-edited, shared again or deleted.
- Draws three caption type styles into the video: Bold, Clean and Editorial. Silent, no stickers and no sound.
- Builds from a reference video: shot cuts, cut rate, palette, brightness, labels, OCR and audio energy pick the closest template and pacing.
- Handles portrait and landscape photos with fill, fit, landscape card and portrait card framing. Drag and pinch to nudge any crop.
- Understands trips from photo locations with a bundled offline gazetteer. No online geocoder is used.
- Works on iOS 18 and later. Apple Intelligence (iOS 26, iPhone 15 Pro and later) makes request understanding richer. A rule-based fallback always works.

## Build and test

```sh
python3 Tools/make_icon.py
xcodebuild test -project ReelMix.xcodeproj -scheme ReelMix -destination 'platform=iOS Simulator,name=iPhone 16'
```

GitHub Actions builds an unsigned archive on every push and attaches `ReelMix_v1.2.0.ipa` to the `v1.2.0` release from `main`. Install it with Sideloadly or AltStore using your own Apple ID, then re-sign every 7 days.

## Deep UI test

Every push runs 14 XCUITest shards on iPhone simulators (small, regular and large screens, dark mode, accessibility text size, denied and empty photo library, and every tab, template, prompt, editor control, saved reel and export). Each step saves a screenshot and an accessibility tree (500+ screenshots per run). The release carries `UI-TEST-REPORT.md`, the contact sheets, six hero screenshots and `UI-Test-Evidence.zip`. The review notes are in `docs/UI-TEST-REVIEW.md`, and CI failures and the agent-device fallback are logged in `docs/CI-FAILURES.md`.

## Honest limits

- Apple Intelligence needs iOS 26 and Apple Intelligence turned on, on iPhone 15 Pro or later. Without it the app uses on-device keyword rules and works fully.
- Vision, scanning, Apple Intelligence output and video rendering need a real iPhone to test end to end. CI compiles every target, runs the pure unit tests and drives the app in the iPhone simulator.
- Rendered videos are silent. Add your own sound in TikTok or another editor.
- ReelMix is portrait-only on iPhone.

## Version 1.2.0 (build 3)

- Deep UI test: 14 XCUITest shards take 500+ screenshots across every tab, all 12 templates, 22 prompts, editor and shot editor controls, saved reels, export, dark mode, small and large screens, accessibility text size, permission states and the empty library.
- Accessibility: the Make prompt, "Change it with words" and lower caption text fields now have accessibility labels.
- Release: `ReelMix_v1.2.0.ipa` comes with the UI test report, contact sheets, hero screenshots and the full evidence archive.

## Version 1.1.0 (build 2)

- Saved reels with a local project store: reopen, re-edit, share again or delete.
- Three caption styles (Bold, Clean, Editorial) drawn into the hook, shot captions and end card.
- Two new templates, Slow Living and City Beat, with rule fallback keywords and prompt counts that allow descriptive words such as `8 cozy photos`.
