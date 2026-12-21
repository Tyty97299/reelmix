import XCTest

final class BuildEditTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    private func waitForBuildEnd(_ app: XCUIApplication, label: String, maxShots: Int, maxSeconds: TimeInterval = 260) -> Bool {
        var shots = 0
        var lastShot = Date.distantPast
        let deadline = Date().addingTimeInterval(maxSeconds)
        var taps = 1
        var lastTap = Date()
        while Date() < deadline {
            if app.buttons["Close editor"].exists && app.staticTexts["Editor"].exists { return true }
            if app.alerts.firstMatch.exists {
                ev.note("Build alert: \(UI.alertText(app.alerts.firstMatch))")
                _ = UI.tapAlertButton(app, "OK")
                return false
            }
            // On a loaded runner the first tap can be lost: if no progress view, alert
            // or editor shows up, tap Build my reel again.
            if taps < 3, Date().timeIntervalSince(lastTap) > 12,
               !app.buttons["Cancel build"].exists, !app.staticTexts["Making your reel"].exists {
                let again = app.buttons["Build my reel"].firstMatch
                if again.exists && again.isHittable && again.isEnabled {
                    again.tap()
                    taps += 1
                    lastTap = Date()
                }
            }
            if Date().timeIntervalSince(lastShot) > 0.9 && shots < maxShots {
                shots += 1
                lastShot = Date()
                ev.shot("\(label)-progress-\(String(format: "%02d", shots))", app: app)
            }
            UI.sleep(0.35)
        }
        return false
    }

    func testBuildAndEdit() {
        ev.begin("editor")
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        if !UI.tab(app, "Library") { ev.issue("Tab bar: Library tab not found") }
        UI.sleep(0.8)
        if !UI.tapAny(app, "Make a reel", timeout: 4) { ev.issue("Home: Make a reel button not found") }
        UI.sleep(1.3)
        UI.setPrompt(app, "2026 recap")
        UI.sleep(0.4)
        if UI.waitLabel(app, "Understood", timeout: 60) {
            UI.sleep(0.4)
            ev.shot("make-2026-top", app: app)
            UI.dragUp(app, fraction: 0.46)
            UI.sleep(0.35)
            ev.shot("make-2026-details", app: app)
            UI.dragUp(app, fraction: 0.4)
            UI.sleep(0.35)
            ev.shot("make-2026-dates", app: app)
        } else {
            ev.issue("Editor flow: '2026 recap' was not understood within 25 s")
        }
        let build = app.buttons["Build my reel"].firstMatch
        if build.exists && build.isEnabled && build.isHittable {
            build.tap()
        } else {
            ev.issue("Editor flow: Build my reel button was not enabled")
            ev.shot("editor-flow-build-disabled", app: app)
            ev.finish()
            return
        }
        let opened = waitForBuildEnd(app, label: "build", maxShots: 12)
        if !opened {
            ev.issue("Editor flow: the editor did not open after Build my reel")
            ev.shot("editor-flow-no-editor", app: app)
            ev.finish()
            return
        }
        ev.note("First build opened the editor; subtitle: \(UI.editorSubtitle(app))")
        UI.sleep(2.5)
        ev.shot("editor-top", app: app)
        for second in 1...6 {
            UI.sleep(1.0)
            ev.shot("editor-playback-\(String(format: "%02d", second))", app: app)
        }
        for step in 1...3 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("editor-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 4)

        // Shot editor for the first shot.
        UI.dragUp(app, fraction: 0.4)
        UI.sleep(0.4)
        let firstShot = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Shot 1.'")).firstMatch
        if firstShot.exists && !firstShot.isHittable { UI.reveal(app, firstShot) }
        if UI.safeTap(firstShot) {
            if UI.waitLabel(app, "Framing", timeout: 8) {
                UI.sleep(2.5)
                ev.shot("slot-top", app: app)
                // Drag on the canvas while it is at the top of the sheet. A downward drag in the
                // sheet's scroll view instead would dismiss the shot editor.
                let canvas = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Framing canvas'")).firstMatch
                if canvas.exists && canvas.isHittable {
                    let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.64, dy: 0.58))
                    start.press(forDuration: 0.05, thenDragTo: end)
                    UI.sleep(0.5)
                    ev.shot("slot-cropped-by-drag", app: app)
                } else {
                    ev.note("Shot editor: framing canvas was not hittable for a drag")
                }
                UI.dragUp(app, fraction: 0.38)
                UI.sleep(0.4)
                ev.shot("slot-framing-chips", app: app)
                for style in ["Fill", "Fit", "Landscape card", "Portrait card", "Auto"] {
                    if UI.tapChip(app, style) {
                        UI.sleep(0.6)
                        ev.shot("slot-frame-\(UI.slug(style))", app: app)
                    } else {
                        ev.issue("Shot editor: framing chip '\(style)' was not reachable")
                    }
                }
                let zoom = app.sliders["Zoom"].firstMatch
                if zoom.exists && !zoom.isHittable { UI.reveal(app, zoom) }
                if zoom.exists && zoom.isHittable {
                    zoom.adjust(toNormalizedSliderPosition: 0.4)
                    UI.sleep(0.5)
                    ev.shot("slot-zoom-in", app: app)
                    zoom.adjust(toNormalizedSliderPosition: 0.0)
                    UI.sleep(0.5)
                    ev.shot("slot-zoom-reset-by-slider", app: app)
                } else {
                    ev.issue("Shot editor: Zoom slider not found or not hittable")
                }
                let resetButton = app.buttons["Reset framing"].firstMatch
                if resetButton.exists && !resetButton.isHittable { UI.reveal(app, resetButton) }
                if resetButton.exists && resetButton.isHittable {
                    resetButton.tap()
                    UI.sleep(0.5)
                    ev.shot("slot-framing-reset", app: app)
                } else {
                    ev.issue("Shot editor: Reset framing button not found")
                }
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.35)
                ev.shot("slot-caption-card", app: app)
                if UI.typeInto(app, text: "hello from ReelMix") {
                    UI.sleep(0.5)
                    ev.shot("slot-caption-typed", app: app)
                    UI.dismissKeyboard(app)
                    UI.sleep(0.4)
                    ev.shot("slot-caption-after-keyboard", app: app)
                } else {
                    ev.issue("Shot editor: caption field not usable")
                }
                for _ in 0..<3 {
                    UI.dragUp(app, fraction: 0.42)
                    UI.sleep(0.4)
                    if app.buttons["Use"].firstMatch.exists { break }
                }
                let useButton = app.buttons["Use"].firstMatch
                _ = useButton.waitForExistence(timeout: 8)
                ev.shot("slot-swap-card", app: app)
                if UI.tapAny(app, "Use", timeout: 8) {
                    UI.sleep(0.8)
                    ev.shot("slot-swapped", app: app)
                } else {
                    ev.note("Shot editor: no swap alternative 'Use' button was available: \(UI.textsContaining(app, "No other photos").first ?? "")")
                }
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.35)
                ev.shot("slot-bottom", app: app)
                let removeButton = app.buttons["Remove shot"].firstMatch
                if removeButton.exists && !removeButton.isEnabled {
                    // A reel needs at least one shot: the button is shown disabled.
                    ev.note("Shot editor: Remove shot is disabled with one shot (as designed)")
                    ev.shot("slot-remove-disabled", app: app)
                    if UI.tapAny(app, "Done", timeout: 2) {
                        UI.sleep(1.0)
                    } else {
                        ev.issue("Shot editor: Done button not found")
                    }
                } else if UI.tapAny(app, "Remove shot", timeout: 2) {
                    _ = UI.waitLabel(app, "Editor", timeout: 6)
                    UI.sleep(1.2)
                    ev.shot("editor-after-remove", app: app)
                    ev.note("After removing a shot: \(UI.editorSubtitle(app))")
                } else {
                    ev.issue("Shot editor: Remove shot button not found")
                    if !UI.tapAny(app, "Done", timeout: 2) { ev.issue("Shot editor: Done button not found") }
                    UI.sleep(0.8)
                }
            } else {
                ev.issue("Shot editor: tapping Shot 1 did not open the shot editor")
                ev.shot("slot-not-opened", app: app)
            }
        } else {
            ev.issue("Editor: Shot 1 cell not found or not hittable")
            ev.shot("editor-shot1-missing", app: app)
        }

        // Add a photo.
        UI.toTop(app, passes: 4)
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.4)
        let addButton = app.buttons["Add a photo"].firstMatch
        if addButton.exists && !addButton.isHittable { UI.reveal(app, addButton) }
        if UI.safeTap(addButton) {
            UI.sleep(1.2)
            _ = UI.waitLabel(app, "Add a photo", timeout: 5)
            ev.shot("addshot-opening", app: app)
            _ = app.buttons["Add"].firstMatch.waitForExistence(timeout: 10)
            UI.sleep(0.4)
            ev.shot("addshot-list", app: app)
            UI.dragUp(app, fraction: 0.4)
            UI.sleep(0.35)
            ev.shot("addshot-scrolled", app: app)
            if UI.tapAny(app, "Add", timeout: 4) {
                UI.sleep(1.6)
                ev.shot("editor-after-add", app: app)
                ev.note("After adding a photo: \(UI.editorSubtitle(app))")
            } else {
                ev.note("Add a photo: no more matching photos were available")
                if !UI.tapAny(app, "Done", timeout: 2) { ev.issue("Add a photo: Done button not found") }
                UI.sleep(0.8)
            }
        } else {
            ev.issue("Editor: Add a photo tile not found")
            ev.shot("editor-add-missing", app: app)
        }

        // v1.4.0 Arrangement A/B: pick B and apply it.
        UI.toTop(app, passes: 5)
        if let bChip = UI.scrollToButton(app, labels: ["B · alternate"], maxSteps: 12) {
            ev.shot("editor-arrangement-a", app: app)
            bChip.tap()
            UI.sleep(0.6)
            ev.shot("editor-arrangement-b", app: app)
            if let useB = UI.scrollToButton(app, labels: ["Use arrangement B"], maxSteps: 8) {
                ev.shot("editor-arrangement-b-use", app: app)
                useB.tap()
                UI.sleep(0.7)
                ev.shot("editor-arrangement-b-applied", app: app)
                ev.note("Arrangement B applied; the preview shows 'Preview needs update' as designed")
            } else {
                ev.note("Editor: Use arrangement B button was not reachable")
            }
        } else {
            ev.note("Editor: Arrangement B chip was not reachable")
        }

        UI.toTop(app, passes: 5)

        // Close the editor and check the saved reel appears on the Reels tab.
        if !UI.closeEditor(app) {
            ev.issue("Editor: Close editor button not found")
            app.terminate()
            _ = UI.launch([])
        }
        UI.sleep(1.2)
        ev.shot("editor-closed", app: app)
        if !UI.tab(app, "Reels") { ev.issue("Tab bar: Reels tab not found") }
        UI.sleep(1.5)
        ev.shot("reels-with-saved", app: app)
        let openButtons = app.buttons.matching(NSPredicate(format: "label == 'Open & edit'")).allElementsBoundByIndex
        ev.note("Saved reels visible on the Reels tab: \(openButtons.filter { $0.exists }.count)")
        UI.dragUp(app, fraction: 0.45)
        UI.sleep(0.4)
        ev.shot("reels-saved-scrolled", app: app)
        UI.toTop(app, passes: 5)

        // v1.4.0 your own audio: reopen the saved reel, open the Files picker from the
        // Music and beat card and cancel it. This is the last step of the shard, so a
        // picker that cannot be dismissed on a new iOS version cannot fail the build.
        if UI.tapAny(app, "Open & edit", timeout: 4) {
            UI.sleep(1.5)
            if UI.waitLabel(app, "Editor", timeout: 10) {
                UI.sleep(1.2)
                if let importButton = UI.scrollToButton(app, labels: ["Import audio from Files"], maxSteps: 24) {
                    ev.shot("editor-music-audio-card", app: app)
                    importButton.tap()
                    UI.sleep(2.4)
                    ev.shot("editor-audio-picker", app: app)
                    var cancelled = UI.tapAny(app, "Cancel", timeout: 6)
                    if !cancelled { cancelled = UI.tapAny(app, "Close", timeout: 2) }
                    UI.sleep(1.0)
                    ev.note("Audio picker opened from Files; cancel tapped: \(cancelled)")
                    ev.shot("editor-after-audio-picker", app: app)
                } else {
                    ev.note("Editor: Import audio from Files button was not reachable")
                }
            } else {
                ev.note("Editor: reopened saved reel did not show the editor")
            }
        } else {
            ev.note("Reels: Open & edit button was not reachable")
        }
        ev.finish()
    }
}
