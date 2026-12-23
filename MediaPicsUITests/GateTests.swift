import XCTest

/// Indexing gate shard: the AI album button stays disabled until every photo is tagged.
/// Launches with `-mediapics.pausedTagging`, so the first scan pauses after a few photos.
final class GateTests: MediaPicsUITestCase {
    func testIndexGateBlocksUntilEveryPhotoIsTagged() {
        let app = openGallery(shard: "gate", arguments: ["-mediapics.pausedTagging"], waitReady: false)
        UI.sleep(2.0)
        UI.toTop(app, passes: 5)

        // Wait for the paused partial state.
        let deadline = Date().addingTimeInterval(120)
        var sawPartial = false
        while Date() < deadline {
            let count = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9,]+ of [0-9,]+ photos tagged'")).firstMatch
            if app.staticTexts["Tagging photos"].exists && count.exists {
                let label = count.label
                let parts = label.components(separatedBy: " of ")
                if parts.count == 2, let tagged = Int(parts[0].replacingOccurrences(of: ",", with: "")) {
                    if tagged > 0 && !app.staticTexts["All photos tagged"].exists {
                        sawPartial = true
                        break
                    }
                }
            }
            if app.staticTexts["All photos tagged"].exists { break }
            UI.sleep(1.0)
        }
        if !sawPartial {
            ev.shot("gate-no-partial-state", app: app)
            ev.issue("gate: the paused tagging state was not seen")
        }
        UI.sleep(0.8)
        ev.shot("gate-partial-top", app: app)

        // The gate card shows the count, the time estimate and the plain block reason.
        let progressLine = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9,]+ of [0-9,]+ photos tagged'")).firstMatch
        if progressLine.exists {
            ev.shot("gate-progress-line", app: app)
        }
        _ = UI.waitLabelContains(app, "not finished yet", timeout: 4)
        ev.shot("gate-reason-visible", app: app)

        // A valid prompt is typed, yet the AI album button is still disabled.
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)
        ev.shot("gate-prompt-typed", app: app)
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        UI.sleep(0.4)
        ev.shot("gate-button-visible", app: app)
        if build.exists {
            if build.isEnabled {
                ev.shot("gate-button-wrongly-enabled", app: app)
                ev.issue("gate: AI album button was enabled while tagging was unfinished")
            } else {
                ev.shot("gate-button-disabled", app: app)
            }
        } else {
            ev.issue("gate: AI album button not found")
        }
        // Tapping a disabled button must not open an album.
        if build.exists && build.isHittable && !build.isEnabled {
            build.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            UI.sleep(1.0)
            if app.buttons["Close album"].firstMatch.exists {
                ev.issue("gate: an album opened while the gate was closed")
            } else {
                ev.shot("gate-tap-does-nothing", app: app)
            }
        }

        // Open the tagging sheet from the gate card.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if UI.tapAny(app, "View tagging", timeout: 4) || UI.tap(app, "View tagging", timeout: 3) {
            UI.sleep(1.4)
            ev.shot("gate-sheet-top", app: app)
            // The action button sits at the bottom of the sheet, under the three cards.
            // Scroll down until it is on screen; offscreen buttons are not in the tree yet.
            func findAction() -> XCUIElement? {
                for _ in 0..<8 {
                    for label in ["Continue tagging", "Tag again", "Pause tagging"] {
                        let button = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
                        if button.exists && button.isHittable { return button }
                    }
                    UI.dragUp(app, fraction: 0.40)
                    UI.sleep(0.4)
                }
                return nil
            }
            let action = findAction()
            if let action, action.label == "Pause tagging" {
                // The scan is still running; pause it, then continue.
                ev.shot("gate-sheet-scrolled-running", app: app)
                action.tap()
                UI.sleep(1.8)
                ev.shot("gate-sheet-paused", app: app)
            } else {
                ev.shot("gate-sheet-scrolled", app: app)
            }
            let resume = app.buttons["Continue tagging"].firstMatch
            let resumeAgain = app.buttons["Tag again"].firstMatch
            if resume.exists || resumeAgain.exists {
                if resume.exists {
                    if !resume.isHittable { _ = UI.scrollIntoView(app, resume) }
                    if resume.isHittable { resume.tap() }
                } else if resumeAgain.isHittable {
                    resumeAgain.tap()
                }
                // While tagging runs the bottom button says Pause tagging; it shows
                // Tag again once every photo is tagged.
                let doneDeadline = Date().addingTimeInterval(360)
                while Date() < doneDeadline {
                    let pause = app.buttons["Pause tagging"].firstMatch
                    if pause.exists && pause.isHittable { UI.sleep(1.0); continue }
                    if app.buttons["Tag again"].firstMatch.exists || app.buttons["Continue tagging"].firstMatch.exists { break }
                    UI.sleep(1.0)
                }
                // Do not drag the sheet down to scroll back: a downward drag on a sheet closes it.
                // "Tag again" at the bottom of the sheet means every photo is tagged.
                if app.buttons["Tag again"].firstMatch.waitForExistence(timeout: 20) {
                    ev.shot("gate-sheet-complete", app: app)
                } else {
                    ev.shot("gate-sheet-not-complete", app: app)
                    ev.issue("gate: tagging did not finish after Continue tagging")
                }
            } else {
                ev.shot("gate-sheet-no-resume", app: app)
                ev.issue("gate: Continue tagging button not found")
            }
            UI.closeSheet(app)
            UI.sleep(1.3)
        } else {
            ev.issue("gate: View tagging button not found")
        }

        // Back in the gallery: the gate is open and the AI album button is enabled.
        UI.toTop(app, passes: 5)
        UI.sleep(0.8)
        if UI.waitLabel(app, "All photos tagged", timeout: 10) {
            ev.shot("gate-open-gallery", app: app)
        } else {
            ev.shot("gate-still-closed", app: app)
            ev.issue("gate: the gallery did not report All photos tagged")
        }
        let ready = app.buttons["mediapics.aiAlbum"].firstMatch
        if !ready.isHittable { _ = UI.scrollIntoView(app, ready) }
        UI.sleep(0.4)
        if ready.exists && ready.isEnabled {
            ev.shot("gate-button-enabled", app: app)
            ready.tap()
            if app.buttons["Close album"].firstMatch.waitForExistence(timeout: 180) {
                UI.sleep(1.4)
                ev.shot("gate-album-opened", app: app)
                closeAlbum(app, label: "gate")
            } else {
                ev.shot("gate-album-not-opened", app: app)
                ev.issue("gate: the album did not open once the gate was open")
            }
        } else {
            ev.shot("gate-button-still-disabled", app: app)
            ev.issue("gate: AI album button was not enabled after tagging finished")
        }
        ev.finish()
    }
}
