import XCTest

final class DarkModeTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testDarkTour() {
        ev.begin("dark")
        let app = UI.launch([])
        UI.sleep(2.2)
        ev.shot("dark-home-first-run", app: app)
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        UI.sleep(1.6)
        ev.shot("dark-home-top", app: app)
        for index in 1...2 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("dark-home-scroll-\(index)", app: app)
        }
        UI.toTop(app, passes: 6)

        if UI.tab(app, "Templates") {
            UI.sleep(1.0)
            ev.shot("dark-templates-top", app: app)
            for index in 1...3 {
                UI.dragUp(app, fraction: 0.5)
                UI.sleep(0.3)
                ev.shot("dark-templates-scroll-\(index)", app: app)
            }
        }
        if UI.tab(app, "Reels") {
            UI.sleep(1.0)
            ev.shot("dark-reels-top", app: app)
        }
        if UI.tab(app, "Settings") {
            UI.sleep(1.0)
            ev.shot("dark-settings-top", app: app)
            for index in 1...2 {
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.3)
                ev.shot("dark-settings-scroll-\(index)", app: app)
            }
            if UI.openScanFromSettings(app) {
                UI.sleep(1.6)
                ev.shot("dark-scan-sheet", app: app)
                UI.dragUp(app, fraction: 0.5)
                UI.sleep(0.3)
                ev.shot("dark-scan-sheet-scrolled", app: app)
                UI.closeSheet(app)
                UI.sleep(0.5)
                ev.shot("dark-after-scan-sheet", app: app)
            } else {
                ev.issue("Dark: Open scan not found in Settings")
                UI.toTop(app, passes: 6)
            }
        }

        if UI.tab(app, "Library") {
            UI.sleep(0.8)
            if app.buttons["Allow Photo Access"].firstMatch.exists {
                // The first-run permission step is still on screen (a slow simulator showed
                // the system alert very late). Ask again before looking for Make a reel.
                UI.ensureAuthorized(app)
                _ = UI.waitForLibraryReady(app)
                UI.sleep(1.0)
            }
            if UI.tapAny(app, "Make a reel", timeout: 4) {
                UI.sleep(1.3)
                ev.shot("dark-make-empty", app: app)
                UI.setPrompt(app, "cozy morning at home")
                UI.sleep(0.4)
                let understoodCozy = UI.waitLabel(app, "Understood", timeout: 25)
                if !understoodCozy { ev.issue("Dark: 'cozy morning at home' was not understood within 25 s") }
                UI.sleep(0.3)
                ev.shot("dark-make-prompt-top", app: app)
                UI.dragUp(app, fraction: 0.46)
                UI.sleep(0.35)
                ev.shot("dark-make-prompt-details", app: app)
                UI.dragUp(app, fraction: 0.46)
                UI.sleep(0.35)
                ev.shot("dark-make-prompt-reference", app: app)
                // Close and reopen the sheet instead of dragging down, which would dismiss it.
                UI.closeSheet(app)
                UI.sleep(0.6)
                if !UI.tapAny(app, "Make a reel", timeout: 4) {
                    ev.issue("Dark: Make a reel not found after closing the sheet")
                }
                UI.sleep(1.3)
                UI.setPrompt(app, "Golden Hour")
                UI.sleep(0.4)
                let understoodGolden = UI.waitLabel(app, "Understood", timeout: 25)
                if !understoodGolden { ev.issue("Dark: 'Golden Hour' was not understood within 25 s") }
                UI.sleep(0.3)
                ev.shot("dark-make-golden-top", app: app)
                let build = app.buttons["Build my reel"].firstMatch
                if build.exists && !build.isHittable { UI.reveal(app, build) }
                if build.exists && build.isHittable && build.isEnabled {
                    build.tap()
                    var progressShot = 0
                    var lastShot = Date.distantPast
                    var opened = false
                    let deadline = Date().addingTimeInterval(240)
                    while Date() < deadline {
                        if app.buttons["Close editor"].exists && app.staticTexts["Editor"].exists { opened = true; break }
                        if app.alerts.firstMatch.exists { break }
                        if Date().timeIntervalSince(lastShot) > 1.1 && progressShot < 35 {
                            progressShot += 1
                            lastShot = Date()
                            ev.shot("dark-build-progress-\(String(format: "%02d", progressShot))", app: app)
                        }
                        UI.sleep(0.35)
                    }
                    if opened {
                        UI.sleep(2.2)
                        ev.shot("dark-editor-top", app: app)
                        for second in 1...6 {
                            UI.sleep(1.0)
                            ev.shot("dark-playback-\(second)", app: app)
                        }
                        for step in 1...3 {
                            UI.dragUp(app, fraction: 0.42)
                            UI.sleep(0.35)
                            ev.shot("dark-editor-scroll-\(step)", app: app)
                        }
                        UI.toTop(app, passes: 4)
                        _ = UI.tapAny(app, "Close editor", timeout: 3)
                        UI.sleep(1.4)
                        ev.shot("dark-after-editor-close", app: app)
                    } else {
                        ev.shot("dark-build-no-editor", app: app)
                        ev.issue("Dark: dark build did not open the editor")
                    }
                } else {
                    ev.shot("dark-build-disabled", app: app)
                    ev.issue("Dark: Build my reel was not enabled for Golden Hour")
                    _ = UI.tapAny(app, "Close", timeout: 2)
                }
            } else {
                ev.issue("Dark: Make a reel not found")
            }
        }
        if UI.tab(app, "Reels") {
            UI.sleep(1.0)
            ev.shot("dark-reels-with-saved", app: app)
            UI.dragUp(app, fraction: 0.4)
            UI.sleep(0.3)
            ev.shot("dark-reels-with-saved-scrolled", app: app)
        }
        ev.finish()
    }
}
