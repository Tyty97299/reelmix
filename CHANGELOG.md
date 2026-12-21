# Changelog

All notable changes to ReelMix. Builds are unsigned IPAs on the GitHub releases page.

## 1.4.0 (build 5) - 2026-12-21

One goal: deeper video editing quality. The liquid glass UI and the plain, honest wording stay.

### Editing

- **Beat grid**: every cut snaps to the nearest beat and every shot lasts a whole beat or a half beat, so the reel lands on the bar. Each shot reason line shows its beat position, for example "cut 3, beat 9". The beat drop is the first beat of the final bar.
- **Still-image motion**: every photo gets a gentle Ken Burns push or pull, alternating between neighbours, eased at both ends, and anchored so faces stay in frame. Photos that are already motion clips (video or screen recording) get no extra motion.
- **Speed ramps**: short action bursts (2 shots at most, Hype Cut) ramp 1x to 0.5x and back, so the action reads and the beat still lands.
- **Colour**: exposure and white balance are matched across neighbouring photos so the reel does not flicker; skin tones are protected; every template has its own subtle look (warm film, cool clean, high contrast, natural).
- **Titles**: a template-driven title card and lower third on a real typography scale, kept inside the TikTok safe zones: no text under the caption bar or the right-side buttons.
- **Transitions**: whip pan, light leak and zoom blur added. No flashy transition sits on the beat drop.
- **Audio**: import your own audio file (voice memo or a track you own) from Files. The beat grid is built from that file, music ducks under the voice and fades in and out. Spotify audio is never downloaded and rendered reels stay silent.
- **Ending**: the collage build lands its last tile on the final beat, then holds.
- **Previews and A/B**: template cards play a short real preview instead of a still, and the editor has an Arrangement A/B card that shows two arrangements of the same photos so you can pick. Settings has a new Editing card that lists these rules.

### Tests and release

- `EditingV14Tests` unit tests cover every new rule: beat grid and bar landing, reason lines, Ken Burns alternation and easing, no motion on motion clips, speed ramp shape and placement, colour matching with skin protection and template looks, safe zones, transitions and the beat-drop rule, imported-audio files and beat detection, ducking and fades, the ending landing beat, template previews and arrangement B.
- Zoom blur always fills the full 1080x1920 frame at every point of the transition, so its edges never show a gap.
- Light leak composites its gradient over the full 1080x1920 canvas, so the warm sweep never stops short of the edges.
- UI tests: the Make sheet tests scroll the `Limit dates` switch and the `Start date` button clear of the Build bar before tapping them, and reopening the Make sheet cancels a stray build, closes the Editor even when scrolled down and waits for the prompt field to open.
- 14 XCUITest shards, 500 to 10,000 screenshots, every screen and control, with `-reelmix.plainGlass` on the shards that need it, longer waits and erase-then-retry so a simulator stall retries instead of failing the build.
- Release `v1.4.0`: `ReelMix_v1.4.0.ipa` with the UI test report, contact sheets, hero screenshots and the UI evidence archive.
- Housekeeping: `docs/CI-FAILURES-2026-12-20.md` merged into `docs/CI-FAILURES.md` under 2026-12-20 (newest first) and the section file deleted. From now on every failed run is logged in `docs/CI-FAILURES.md` directly.

## 1.3.0 (build 4) - 2026-12-21

- Photo index v2 with real tags and a Photo tags browser; tag-based selection with tag wording in reason lines.
- Story arrangement (instant-read opener, variety, chronological recaps) and layered 3 to 4 photo collage endings.
- Match cut transition, template beat grid snapped to the tempo, Editor "Music and beat" card with honest silent-audio wording.
- New unit tests: TaggingTests, SelectionV2Tests, ArrangementTests, EndingRecipeTests, BeatGridTests. Release `ReelMix_v1.3.0.ipa`.

## 1.2.0 (build 3) - 2026-12-20

- Deep UI test: 14 XCUITest shards, 500+ screenshots. Accessibility labels for text fields; Home and Settings layout fixes.
- Release `ReelMix_v1.2.0.ipa` with contact sheets, hero screenshots and evidence archive.

## 1.1.0 (build 2) - 2026-12-20

- Saved reels: reopen, re-edit, share again or delete.
- Three caption styles (Bold, Clean, Editorial) drawn into the hook, captions and end card.
- Two new templates, Slow Living and City Beat, with keyword fallback rules.

## 1.0.0 (build 1) - 2026-12-19

- First release: photo scan, prompt understanding, template library, plan builder, editor preview and export.
