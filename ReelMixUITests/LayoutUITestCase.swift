import XCTest

class LayoutUITestCase: XCTestCase {
    let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func runLayoutTour(shard: String, arguments: [String], rotate: Bool, label: String) {
        ev.begin(shard)
        let app = UI.launch(arguments)
        UI.sleep(2.2)
        ev.shot("\(label)-home-first-run", app: app)
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        UI.sleep(1.5)
        ev.shot("\(label)-home-top", app: app)
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.35)
        ev.shot("\(label)-home-scrolled", app: app)
        UI.toTop(app, passes: 6)

        if UI.tab(app, "Templates") {
            UI.sleep(1.0)
            ev.shot("\(label)-templates-top", app: app)
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.3)
            ev.shot("\(label)-templates-scrolled", app: app)
        }
        if UI.tab(app, "Reels") {
            UI.sleep(0.9)
            ev.shot("\(label)-reels", app: app)
        }
        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            ev.shot("\(label)-settings-top", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            ev.shot("\(label)-settings-scrolled", app: app)
        }
        if UI.tab(app, "Library") {
            UI.sleep(0.8)
            if UI.tapAny(app, "Make a reel", timeout: 4) {
                UI.sleep(1.3)
                ev.shot("\(label)-make-empty", app: app)
                UI.setPrompt(app, "cozy morning at home")
                UI.sleep(0.4)
                if UI.waitLabel(app, "Understood", timeout: 60) {
                    UI.sleep(0.3)
                    ev.shot("\(label)-make-prompt-top", app: app)
                    UI.dragUp(app, fraction: 0.46)
                    UI.sleep(0.35)
                    ev.shot("\(label)-make-prompt-details", app: app)
                    UI.dragUp(app, fraction: 0.46)
                    UI.sleep(0.35)
                    ev.shot("\(label)-make-prompt-reference", app: app)
                } else {
                    ev.shot("\(label)-make-prompt-not-understood", app: app)
                    ev.issue("\(label): 'cozy morning at home' was not understood within 25 s")
                }
                // Close and reopen the Make sheet instead of dragging down, which would dismiss it.
                UI.closeSheet(app)
                UI.sleep(0.6)
                if !UI.tapAny(app, "Make a reel", timeout: 4) {
                    ev.issue("\(label): Make a reel not found after closing the sheet")
                }
                UI.sleep(1.2)
                UI.setPrompt(app, "2026 recap")
                UI.sleep(0.4)
                _ = UI.waitLabel(app, "Understood", timeout: 60)
                UI.sleep(0.3)
                ev.shot("\(label)-make-2026-top", app: app)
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
                        if Date().timeIntervalSince(lastShot) > 1.1 && progressShot < 12 {
                            progressShot += 1
                            lastShot = Date()
                            ev.shot("\(label)-build-progress-\(String(format: "%02d", progressShot))", app: app)
                        }
                        UI.sleep(0.35)
                    }
                    if opened {
                        UI.sleep(2.2)
                        ev.shot("\(label)-editor-top", app: app)
                        for second in 1...3 {
                            UI.sleep(1.0)
                            ev.shot("\(label)-editor-playback-\(second)", app: app)
                        }
                        for step in 1...4 {
                            UI.dragUp(app, fraction: 0.42)
                            UI.sleep(0.35)
                            ev.shot("\(label)-editor-scroll-\(step)", app: app)
                        }
                        UI.toTop(app, passes: 4)
                        _ = UI.tapAny(app, "Close editor", timeout: 3)
                        UI.sleep(1.4)
                        if let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                            close.tap()
                            UI.sleep(0.8)
                        }
                        ev.shot("\(label)-after-editor-close", app: app)
                    } else {
                        ev.shot("\(label)-no-editor", app: app)
                        ev.issue("\(label): build did not open the editor")
                    }
                } else {
                    ev.shot("\(label)-build-disabled", app: app)
                    ev.issue("\(label): Build my reel was not enabled for 2026 recap")
                }
            } else {
                ev.issue("\(label): Make a reel button not found")
            }
        }

        if rotate {
            XCUIDevice.shared.orientation = .landscapeLeft
            UI.sleep(1.6)
            ev.shot("\(label)-home-landscape", app: app)
            if UI.tab(app, "Templates") {
                UI.sleep(0.9)
                ev.shot("\(label)-templates-landscape", app: app)
                UI.dragUp(app, fraction: 0.4)
                UI.sleep(0.3)
                ev.shot("\(label)-templates-landscape-scrolled", app: app)
            } else {
                ev.issue("\(label): Templates tab not reachable in landscape")
            }
            if UI.tab(app, "Settings") {
                UI.sleep(0.9)
                ev.shot("\(label)-settings-landscape", app: app)
            }
            if UI.tab(app, "Library") {
                UI.sleep(0.9)
                ev.shot("\(label)-home-landscape-again", app: app)
            }
            XCUIDevice.shared.orientation = .portrait
            UI.sleep(1.3)
            ev.shot("\(label)-home-portrait-restored", app: app)
        }
        ev.finish()
    }
}
