import XCTest

final class MakePromptTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testPromptsAndControls() {
        ev.begin("prompts")
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        if !UI.tab(app, "Library") { ev.issue("Tab bar: Library tab not found") }
        UI.sleep(0.8)
        if !UI.tapAny(app, "Make a reel", timeout: 4) { ev.issue("Home: Make a reel button not found") }
        UI.sleep(1.3)
        ev.shot("make-empty-top", app: app)
        UI.dragUp(app, fraction: 0.45)
        UI.sleep(0.3)
        ev.shot("make-empty-mid", app: app)
        UI.dragUp(app, fraction: 0.45)
        UI.sleep(0.3)
        ev.shot("make-empty-bottom", app: app)
        UI.reopenMake(app, context: "empty sheet")
        ev.shot("make-reopened-top", app: app)

        let prompts: [(String, String)] = [
            ("cozy-morning", "cozy morning at home"),
            ("city-walk", "city street walk"),
            ("8-cozy", "8 cozy photos"),
            ("2026-recap", "2026 recap"),
            ("only-landscapes", "only landscapes"),
            ("only-people", "only people"),
            ("no-faces", "no faces"),
            ("martinique", "from my Martinique trip"),
            ("nonsense", "asdfgh qwerty zxcv nonsense request"),
            ("best-trip", "best of my trip"),
            ("only-food", "only food"),
            ("only-pets", "only pets"),
            ("only-selfies", "only selfies"),
            ("no-people", "no people"),
            ("12-photos", "12 photos"),
            ("5-best", "5 best photos"),
            ("summer-2025", "summer 2025"),
            ("december-2026", "December 2026"),
            ("paris-trip", "from my Paris trip"),
            ("short-a", "a"),
            ("long", "make something nice with my photos from the weekend at the beach with friends and coffee and a very long description that keeps going to test wrapping inside the prompt field"),
            ("punctuation", "cozy 'morning' - 8 photos!"),
        ]
        for (index, pair) in prompts.enumerated() {
            let slug = pair.0
            let text = pair.1
            UI.setPrompt(app, text)
            UI.sleep(0.4)
            let understood = UI.waitLabel(app, "Understood", timeout: 60)
            if !understood {
                ev.shot("prompt-\(index + 1)-\(slug)-not-understood", app: app)
                ev.issue("Make: prompt '\(text)' was not understood within 25 s")
                continue
            }
            UI.sleep(0.3)
            ev.shot("prompt-\(index + 1)-\(slug)-top", app: app)
            if ["8-cozy", "2026-recap", "only-landscapes", "no-faces", "martinique", "nonsense", "long", "punctuation"].contains(slug) {
                let lines = UI.textsContaining(app, " · ").prefix(4).joined(separator: " || ")
                ev.note("Prompt '\(text)' → \(String(lines.prefix(320)))")
            }
            UI.dragUp(app, fraction: 0.46)
            UI.sleep(0.35)
            ev.shot("prompt-\(index + 1)-\(slug)-details", app: app)
            UI.dragUp(app, fraction: 0.46)
            UI.sleep(0.35)
            ev.shot("prompt-\(index + 1)-\(slug)-reference", app: app)
            if !UI.reopenMake(app, context: "prompt '\(slug)'") { break }
        }

        // Trip that is not in the library: clear state, disabled build, trip card.
        UI.setPrompt(app, "from my Martinique trip")
        UI.sleep(0.4)
        _ = UI.waitLabel(app, "Understood", timeout: 60)
        UI.sleep(0.3)
        ev.shot("martinique-top", app: app)
        UI.dragUp(app, fraction: 0.46)
        UI.sleep(0.35)
        ev.shot("martinique-trip-card", app: app)
        let tripFound = UI.waitLabelContains(app, "No trip found", timeout: 3)
        ev.note("Martinique trip shows 'No trip found': \(tripFound)")
        let buildForTrip = app.buttons["Build my reel"].firstMatch
        let tripBuildEnabled = buildForTrip.exists && buildForTrip.isEnabled
        ev.note("Build enabled for a missing trip: \(tripBuildEnabled)")
        if tripBuildEnabled { ev.issue("Make: Build my reel was enabled for a trip that is not in the library") }
        ev.shot("martinique-build-state", app: app)
        UI.reopenMake(app, context: "Martinique trip")

        // Count stepper, slider, template chips and date window on the 2026 recap intent.
        UI.setPrompt(app, "2026 recap")
        UI.sleep(0.4)
        _ = UI.waitLabel(app, "Understood", timeout: 60)
        UI.sleep(0.3)
        UI.dragUp(app, fraction: 0.46)
        UI.sleep(0.35)
        ev.shot("adjust-2026-top", app: app)
        UI.dragUp(app, fraction: 0.32)
        UI.sleep(0.35)
        ev.shot("adjust-2026-visible", app: app)
        // The adjust card sits below the template card. Bring each control into
        // view before using it, so a slightly different scroll distance cannot
        // leave a control behind the Build bar.
        func bring(_ element: XCUIElement) {
            if !element.exists { UI.dragUp(app, fraction: 0.3); UI.sleep(0.25) }
            if element.exists && !element.isHittable { UI.reveal(app, element) }
            if element.exists && !element.isHittable {
                UI.dragUp(app, fraction: 0.2)
                UI.sleep(0.25)
            }
        }
        bring(app.buttons["One more photo"].firstMatch)
        UI.sleep(0.3)
        ev.shot("adjust-2026-controls", app: app)
        for step in 1...3 {
            bring(app.buttons["One more photo"].firstMatch)
            if UI.tapAny(app, "One more photo", timeout: 2) {
                UI.sleep(0.5)
                ev.shot("adjust-2026-plus-\(step)", app: app)
            } else {
                ev.issue("Make adjust: One more photo button not found")
                break
            }
        }
        for step in 1...2 {
            bring(app.buttons["One fewer photo"].firstMatch)
            if UI.tapAny(app, "One fewer photo", timeout: 2) {
                UI.sleep(0.5)
                ev.shot("adjust-2026-minus-\(step)", app: app)
            } else {
                ev.issue("Make adjust: One fewer photo button not found")
                break
            }
        }
        let slider = app.sliders["Photo count"].firstMatch
        bring(slider)
        if slider.exists {
            if !slider.isHittable { UI.reveal(app, slider) }
            if slider.isHittable {
                slider.adjust(toNormalizedSliderPosition: 0.0)
                UI.sleep(0.5)
                ev.shot("adjust-2026-count-min", app: app)
                slider.adjust(toNormalizedSliderPosition: 1.0)
                UI.sleep(0.5)
                ev.shot("adjust-2026-count-max", app: app)
                slider.adjust(toNormalizedSliderPosition: 0.5)
                UI.sleep(0.5)
                ev.shot("adjust-2026-count-mid", app: app)
            } else {
                ev.issue("Make adjust: Photo count slider is not hittable")
            }
        } else {
            ev.issue("Make adjust: Photo count slider not found")
        }
        let countTexts = UI.textsContaining(app, " photos").prefix(3).joined(separator: " || ")
        ev.note("Count labels after slider moves: \(countTexts)")

        bring(app.buttons["Slow Living"].firstMatch)
        for name in ["Slow Living", "City Beat", "Golden Hour"] {
            if UI.tapChip(app, name) {
                UI.sleep(0.6)
                ev.shot("adjust-2026-template-\(UI.slug(name))", app: app)
            } else {
                ev.issue("Make adjust: template chip '\(name)' was not reachable")
            }
        }
        if UI.tapChip(app, "Wanderlust") {
            UI.sleep(0.6)
            ev.shot("adjust-2026-template-wanderlust", app: app)
        }
        if UI.tapChip(app, "Year in Review") {
            UI.sleep(0.6)
            ev.shot("adjust-2026-template-year-in-review", app: app)
        }

        let dateToggle = app.switches["Limit dates"].firstMatch.exists ? app.switches["Limit dates"].firstMatch : app.buttons["Limit dates"].firstMatch
        if dateToggle.exists {
            // Bring the switch well above the pinned Build bar first. It reports
            // hittable while it peeks out under the bar, and a plain tap then
            // scrolls the sheet and can land on Build my reel instead.
            if UI.scrollIntoView(app, dateToggle) {
                ev.shot("adjust-2026-date-before", app: app)
                if UI.tapInView(app, dateToggle) {
                    UI.sleep(0.6)
                    ev.shot("adjust-2026-date-off", app: app)
                    if UI.tapInView(app, dateToggle) {
                        UI.sleep(0.6)
                        ev.shot("adjust-2026-date-on", app: app)
                    } else {
                        ev.issue("Make adjust: date limit toggle was not hittable when turning it back on")
                    }
                } else {
                    ev.issue("Make adjust: date limit toggle is not hittable")
                }
            } else {
                ev.issue("Make adjust: date limit toggle could not be scrolled into view")
            }
        } else {
            ev.issue("Make adjust: date limit toggle not found")
        }
        let startDate = app.buttons["Start date"].firstMatch
        if startDate.exists {
            if UI.scrollIntoView(app, startDate) {
                UI.sleep(0.3)
                if UI.tapInView(app, startDate) {
                    UI.sleep(1.2)
                    ev.shot("adjust-2026-date-picker", app: app)
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.07)).tap()
                    UI.sleep(0.8)
                    ev.shot("adjust-2026-after-date-picker", app: app)
                }
            }
        }
        UI.reopenMake(app, context: "adjust controls")

        // No-match alert: synthetic photos have no faces, so "only selfies" cannot match.
        UI.setPrompt(app, "only selfies")
        UI.sleep(0.4)
        _ = UI.waitLabel(app, "Understood", timeout: 60)
        UI.sleep(0.3)
        ev.shot("only-selfies-top", app: app)
        let build = app.buttons["Build my reel"].firstMatch
        if build.exists && build.isEnabled && build.isHittable {
            build.tap()
            let alert = app.alerts.firstMatch
            var outcome = "none"
            let alertDeadline = Date().addingTimeInterval(30)
            while Date() < alertDeadline {
                if alert.exists { outcome = "alert"; break }
                if app.buttons["Close editor"].exists { outcome = "editor"; break }
                UI.sleep(0.5)
            }
            UI.sleep(0.4)
            ev.shot("only-selfies-build-\(outcome)", app: app)
            if outcome == "alert" {
                ev.note("No-match alert text: \(UI.alertText(alert))")
                _ = UI.tapAlertButton(app, "OK")
                UI.sleep(0.8)
                ev.shot("only-selfies-after-alert", app: app)
            } else if outcome == "editor" {
                ev.note("'only selfies' actually built a reel on this library")
                _ = UI.tapAny(app, "Close editor", timeout: 3)
                UI.sleep(1.0)
                ev.shot("only-selfies-editor-closed", app: app)
            } else {
                ev.issue("Make: no alert or editor appeared after building 'only selfies'")
            }
        } else {
            ev.issue("Make: Build my reel was not enabled for 'only selfies'")
        }

        // A quick-idea chip builds right away; cancel that build to test Cancel build.
        UI.reopenMake(app, context: "quick chip")
        if UI.tapAny(app, "2026 recap", timeout: 3) {
            var started = false
            let startDeadline = Date().addingTimeInterval(12)
            while Date() < startDeadline {
                if app.buttons["Cancel build"].exists { started = true; break }
                if app.buttons["Close editor"].exists { break }
                UI.sleep(0.25)
            }
            if started {
                // Tap Cancel build straight away, without a screenshot first: a quick
                // chip build can finish in a few seconds and then the editor opens.
                if UI.tapAny(app, "Cancel build", timeout: 2) {
                    UI.sleep(0.5)
                    ev.shot("chip-build-cancelled", app: app)
                    let gone = UI.waitGone(app, "Cancel build", timeout: 25)
                    ev.note("Cancel build dismissed the progress view: \(gone)")
                    UI.sleep(0.8)
                    ev.shot("chip-build-after-cancel", app: app)
                    if app.buttons["Close editor"].exists {
                        ev.note("The cancelled chip build still opened the editor")
                        _ = UI.tapAny(app, "Close editor", timeout: 3)
                        UI.sleep(0.8)
                    }
                } else if UI.waitLabel(app, "Editor", timeout: 4) || app.buttons["Close editor"].exists {
                    ev.note("Chip build finished before Cancel build could be tapped; the editor opened")
                    ev.shot("chip-build-editor-open", app: app)
                    if !UI.closeEditor(app) { ev.issue("Editor: Close editor button not found") }
                    UI.sleep(0.8)
                } else {
                    ev.shot("chip-build-start", app: app)
                    ev.issue("Make: Cancel build button was not tappable")
                }
            } else if app.buttons["Close editor"].exists {
                ev.note("Chip build finished before it could be cancelled")
                _ = UI.tapAny(app, "Close editor", timeout: 3)
                UI.sleep(0.8)
            } else {
                ev.issue("Make: tapping the 2026 recap quick chip did not start a build")
                ev.shot("chip-build-never-started", app: app)
            }
        } else {
            ev.issue("Make: 2026 recap quick chip not found")
        }

        // Reference video buttons open system pickers (tested last because the pickers are system UI).
        UI.reopenMake(app, context: "reference video")
        UI.dragUp(app, fraction: 0.46)
        UI.dragUp(app, fraction: 0.46)
        UI.dragUp(app, fraction: 0.46)
        ev.shot("reference-section", app: app)
        if UI.tapAny(app, "Photos", timeout: 2) {
            UI.sleep(2.5)
            ev.shot("reference-photos-picker", app: app)
            if !UI.tapAny(app, "Cancel", timeout: 2) {
                UI.dragDown(app, fraction: 0.5)
            }
            UI.sleep(1.0)
            ev.shot("after-reference-photos-picker", app: app)
        } else {
            ev.issue("Make: Reference Photos button not found")
        }
        if UI.tapAny(app, "Files", timeout: 2) {
            UI.sleep(2.5)
            ev.shot("reference-files-picker", app: app)
            if !UI.tapAny(app, "Cancel", timeout: 2) {
                UI.dragDown(app, fraction: 0.5)
            }
            UI.sleep(1.0)
            ev.shot("after-reference-files-picker", app: app)
        } else {
            ev.note("Make: Reference Files button was not reachable after the Photos picker")
        }
        ev.finish()
    }
}
