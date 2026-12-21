# ReelMix

ReelMix turns the photos already on your iPhone into TikTok-ready videos. It uses Apple's Vision framework to understand your library, templates with real shot plans, and Apple Intelligence (when available) to understand a plain-language request. Everything runs on the iPhone. There are no accounts, no ads, and no network calls.

## What it does

- Scans every photo and video on device and stores a real tag set in the local index: what it is (landscape, person, group photo, selfie, food, animal, city, beach, indoor, night, document, screenshot, screen recording, video), people count, recurring face group, place (Photos location plus the offline gazetteer), date and time of day, season, weather look, dominant colours, mood, sharpness, exposure, orientation, duplicate fingerprint. Tags the AI is unsure about stay unknown. Every tag is visible in Settings, Photo tags, and one photo or the whole library can be re-indexed.
- Picks photos by their real tags against your words: a soft tag wish (for example beach, golden hour, sharp) ranks the photos, and the hard rules (no people, only landscapes, only food, trips, dates) are never relaxed. Every slot says why it was picked in one plain line such as "beach, golden hour, sharp, no people".
- Arranges the picked photos into a story: an opener that reads instantly, variety in subject and framing between neighbours, no near-identical neighbours, the best shot held longest and a warm matching shot before the ending.
- Ships 12 real templates, including Slow Living and City Beat, each 1080x1920 at 30 fps, H.264 MP4, with a fixed shot plan, motion, transitions (quick cut, flash, whip pan, slide, zoom punch, match cut), text safe zones, a Core Image color grade and its own ending design.
- Ends on a layered multi-photo finish instead of one still: the last 2 to 3 seconds build a 3 or 4 photo collage (grid, hero tiles, filmstrip or stacked cards) with the title and accent bar, then the last frame holds.
- Times cuts to a real beat grid: the template tempo (one default shot is one beat) or the tempo of a reference video. The Editor's Music card saves a Spotify link or track name with the reel; Spotify audio is never downloaded or streamed and the video file stays silent.
- Keeps a Saved reels tab on the iPhone: every built reel stores its plan and a local MP4 copy so it can be reopened, re-edited, shared again or deleted.
- Draws three caption type styles into the video: Bold, Clean and Editorial. Silent, no stickers and no sound.
- Builds from a reference video: shot cuts, cut rate, palette, brightness, labels, OCR and audio energy pick the closest template and pacing.
- Handles portrait and landscape photos with fill, fit, landscape card and portrait card framing. Drag and pinch to nudge any crop.
- Understands trips from photo locations with a bundled offline gazetteer. No online geocoder is used.
- Works on iOS 18 and later. Apple Intelligence (iOS 26, iPhone 15 Pro and later) makes request understanding richer. A rule-based fallback always works. Apple's cloud Foundation Models model (Private Cloud Compute) is iOS 27 only, so v1.3.0 uses the on-device model plus rules.

## Build and test

```sh
python3 Tools/make_icon.py
xcodebuild test -project ReelMix.xcodeproj -scheme ReelMix -destination 'platform=iOS Simulator,name=iPhone 16'
```

GitHub Actions builds an unsigned archive on every push and attaches `ReelMix_v1.4.0.ipa` to the `v1.4.0` release from `main`. Install it with Sideloadly or AltStore using your own Apple ID, then re-sign every 7 days.

## Deep UI test

Every push runs 14 XCUITest shards on iPhone simulators (small, regular and large screens, dark mode, accessibility text size, denied and empty photo library, and every tab, template, prompt, editor control, saved reel and export). Each step saves a screenshot and an accessibility tree (500+ screenshots per run). The release carries `UI-TEST-REPORT.md`, the contact sheets, six hero screenshots and `UI-Test-Evidence.zip`. The review notes are in `docs/UI-TEST-REVIEW.md`, and CI failures and the agent-device fallback are logged in `docs/CI-FAILURES.md`.

## Honest limits

- Apple Intelligence needs iOS 26 and Apple Intelligence turned on, on iPhone 15 Pro or later. Without it the app uses on-device keyword rules and works fully.
- Vision, scanning, Apple Intelligence output and video rendering need a real iPhone to test end to end. CI compiles every target, runs the pure unit tests and drives the app in the iPhone simulator.
- Rendered videos stay silent; add your own sound in TikTok or another editor. You can import your own audio file (a voice memo or a track you own) from Files: ReelMix copies it into its own folder, builds the beat grid from it, ducks the music under the voice and fades in and out, and the reel uses that plan. A Spotify link or track name is saved with the reel, but ReelMix never downloads or streams Spotify audio.
- Apple's cloud model (Foundation Models with Private Cloud Compute) needs iOS 27 and the Xcode 27 SDK. This build targets iOS 18 and ships with Xcode 26.6, so request understanding uses the on-device model when it is available and on-device rules otherwise.
- ReelMix is portrait-only on iPhone.

## Version 1.4.0 (build 5)

One goal: deeper video editing quality.

- Beat grid: every cut snaps to the nearest beat and every shot lasts whole or half beats, so the reel lands on the bar. Each slot reason line shows its beat position (for example "cut 3, beat 9").
- Still-image motion: every photo gets a gentle Ken Burns push or pull, alternating push and pull between neighbours, eased at both ends and anchored so faces stay in frame. No motion is added to photos that are already motion clips (video or screen recording).
- Speed ramps: short action bursts (2 shots at most, Hype Cut) ramp 1x to 0.5x and back so the action reads and the beat still lands.
- Colour: neighbouring photos are matched in exposure and white balance so the reel does not flicker; skin tones are protected; each template has its own subtle look (warm film, cool clean, high contrast, natural).
- Titles: template-driven title card and lower third on a real typography scale, kept inside the TikTok safe zones (no text under the caption bar or the right-side buttons).
- Transitions: whip pan, light leak and zoom blur added, and no flashy transition sits on the beat drop.
- Audio: import your own audio file (voice memo or owned track) from Files. The beat grid comes from that file, music ducks under the voice, and the fade in and out is kept. Spotify audio stays undownloaded and rendered reels stay silent, as before.
- Ending: the collage build lands its last tile on the final beat, then holds.
- Templates and Settings: template cards play a short real preview (a rendered clip per template), the Settings editing card explains the new rules, and an A/B toggle in the editor shows two arrangements of the same photos so you can pick.
- New unit tests: EditingV14Tests covers every rule above.
- Release: `ReelMix_v1.4.0.ipa` with the UI test report, contact sheets, hero screenshots and the full evidence archive.

## Version 1.3.0 (build 4)

- Photo index v2: real tags on every photo (subject and subjects, people count, recurring face group, place, time of day, season, weather look, colours, mood, sharpness, exposure, orientation, duplicate fingerprint, screen recording, video). Unsure tags stay unknown. Scanner version 2 re-indexes old photos. New "Photo tags" browser and photo detail screen in Settings, with re-index for one photo.
- Tag-based selection (TagWish) with hard filters untouched, plus tag wording in every slot reason line and a "best available" note when no photo matches the wish.
- Story arrangement (Arranger): instant-read opener, variety between neighbours, no near-identical neighbours, best shot held longest, warm closing shot, chronological order kept for recaps.
- Layered ending (EndingRecipe / EndingComposer): 3 to 4 photo collage per template (grid, heroTiles, filmstrip, stack) built over the last 2.2 to 2.8 seconds, caption in the band under the tiles, last frame holds.
- Match cut transition added and used across templates; template beat grid and reference-video tempo snapped cuts (BeatGrid); Editor "Music and beat" card with Spotify link parsing and honest silent-audio wording.
- New unit tests: TaggingTests, SelectionV2Tests, ArrangementTests, EndingRecipeTests, BeatGridTests.
- Release: `ReelMix_v1.3.0.ipa` with the UI test report, contact sheets, hero screenshots and the full evidence archive.

## Version 1.2.0 (build 3)

- Deep UI test: 14 XCUITest shards take 500+ screenshots across every tab, all 12 templates, 22 prompts, editor and shot editor controls, saved reels, export, dark mode, small and large screens, accessibility text size, permission states and the empty library.
- Accessibility: the Make prompt, "Change it with words" and lower caption text fields now have accessibility labels.
- Release: `ReelMix_v1.2.0.ipa` comes with the UI test report, contact sheets, hero screenshots and the full evidence archive.

## Version 1.1.0 (build 2)

- Saved reels with a local project store: reopen, re-edit, share again or delete.
- Three caption styles (Bold, Clean, Editorial) drawn into the hook, shot captions and end card.
- Two new templates, Slow Living and City Beat, with rule fallback keywords and prompt counts that allow descriptive words such as `8 cozy photos`.
