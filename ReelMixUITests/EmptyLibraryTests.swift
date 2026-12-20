import XCTest

final class EmptyLibraryTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testEmptyLibraryStates() {
        ev.begin("empty")
        // A fresh iOS simulator ships with built-in sample photos; the app hides
        // them for this shard so the real empty-library states are exercised.
        let app = UI.launch(["-reelmix.emptyLibrary"])
        UI.ensureAuthorized(app)
        UI.sleep(2.5)
        ev.shot("empty-home-top", app: app)
        if !UI.waitLabelContains(app, "No photos in your library", timeout: 20) {
            UI.sleep(2.0)
            ev.shot("empty-home-wait", app: app)
            if !UI.waitLabelContains(app, "No photos in your library", timeout: 15) {
                ev.issue("Empty library: 'No photos in your library' was not shown")
            }
        }
        ev.shot("empty-home-state", app: app)
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.35)
        ev.shot("empty-home-scrolled", app: app)
        UI.toTop(app, passes: 5)

        if UI.tab(app, "Templates") {
            UI.sleep(1.0)
            ev.shot("empty-templates-top", app: app)
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.3)
            ev.shot("empty-templates-scrolled", app: app)
        }
        if UI.tab(app, "Settings") {
            UI.sleep(1.2)
            ev.shot("empty-settings-top", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            ev.shot("empty-settings-scrolled", app: app)
            if UI.openScanFromSettings(app) {
                UI.sleep(1.5)
                ev.shot("empty-scan-sheet-top", app: app)
                UI.closeSheet(app)
                UI.sleep(0.5)
            } else {
                ev.note("Empty library Settings: no scan sheet button")
            }
            UI.toTop(app, passes: 6)
        }

        if UI.tab(app, "Library") {
            UI.sleep(0.8)
            ev.shot("empty-home-with-scan-sheet-done", app: app)
            if UI.tapAny(app, "Make a reel", timeout: 4) {
                UI.sleep(1.3)
                ev.shot("empty-make-sheet-top", app: app)
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.3)
                ev.shot("empty-make-sheet-scrolled", app: app)
                UI.reopenMake(app, context: "empty library")
                UI.setPrompt(app, "cozy morning at home")
                UI.sleep(0.4)
                let understood = UI.waitLabel(app, "Understood", timeout: 60)
                UI.sleep(0.3)
                ev.shot("empty-make-prompt", app: app)
                UI.dragUp(app, fraction: 0.46)
                UI.sleep(0.35)
                ev.shot("empty-make-prompt-details", app: app)
                if !understood { ev.issue("Empty library: prompt was not understood within 25 s") }
                let build = app.buttons["Build my reel"].firstMatch
                if build.exists && !build.isHittable { UI.reveal(app, build) }
                let enabled = build.exists && build.isEnabled
                ev.note("Empty library: Build my reel enabled=\(enabled), hittable=\(build.exists && build.isHittable)")
                ev.shot("empty-make-build-button", app: app)
                if enabled && build.isHittable {
                    build.tap()
                    var outcome = "none"
                    let deadline = Date().addingTimeInterval(45)
                    while Date() < deadline {
                        if app.alerts.firstMatch.exists { outcome = "alert"; break }
                        if app.buttons["Close editor"].exists { outcome = "editor"; break }
                        UI.sleep(0.4)
                    }
                    UI.sleep(0.4)
                    ev.shot("empty-make-build-outcome-\(outcome)", app: app)
                    if outcome == "alert" {
                        ev.note("Empty library alert: \(UI.alertText(app.alerts.firstMatch))")
                        _ = UI.tapAlertButton(app, "OK")
                        UI.sleep(0.8)
                        ev.shot("empty-make-after-alert", app: app)
                    } else if outcome == "editor" {
                        ev.issue("Empty library: Build my reel opened the editor with no photos")
                        _ = UI.tapAny(app, "Close editor", timeout: 3)
                        UI.sleep(0.8)
                    } else {
                        ev.issue("Empty library: Build my reel did nothing and showed no alert within 45 s")
                    }
                } else {
                    ev.note("Empty library: Build my reel is disabled (nothing to build from)")
                }
                UI.closeSheet(app)
                UI.sleep(0.5)
                ev.shot("empty-home-final", app: app)
            } else {
                ev.issue("Empty library: Make a reel button not found")
            }
        }
        // The Reels tab is visited last. On a fresh, busy runner a fast run of tab
        // switches (Templates, then Reels, then Settings right after launch) stalled
        // the app's accessibility snapshots for minutes; this is the same stall
        // TourTests saw and avoided by opening Reels later in the tour.
        if UI.tab(app, "Reels") {
            UI.sleep(1.5)
            ev.shot("empty-reels", app: app)
            UI.sleep(0.4)
        }
        ev.finish()
    }
}
