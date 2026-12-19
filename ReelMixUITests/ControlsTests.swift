import XCTest

final class ControlsTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testControls() {
        ev.begin("edges")
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        UI.sleep(1.3)
        ev.shot("home-top", app: app)

        let bannerLabel = UI.tapScanBanner(app)
        ev.note("Scan banner action tapped: \(bannerLabel.isEmpty ? "NONE" : bannerLabel)")
        if bannerLabel.isEmpty { ev.issue("Home: no scan banner action was tappable") }
        UI.sleep(1.5)
        ev.shot("scan-sheet-top", app: app)
        UI.dragUp(app, fraction: 0.5)
        UI.sleep(0.3)
        ev.shot("scan-sheet-mid", app: app)
        if let cancel = UI.hittableButton(app, labels: ["Cancel scan"]) {
            cancel.tap()
            UI.sleep(0.7)
            ev.shot("scan-cancelled", app: app)
        }
        UI.sleep(0.6)
        if let cont = UI.hittableButton(app, labels: ["Continue scan"]) {
            cont.tap()
            UI.sleep(1.2)
            ev.shot("scan-continued", app: app)
        }
        _ = UI.tapAny(app, "Done", timeout: 3)
        UI.sleep(0.9)
        ev.shot("home-after-scan-sheet", app: app)

        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            ev.shot("settings-top", app: app)
            if UI.tapAny(app, "Light", timeout: 2) {
                UI.sleep(1.2)
                ev.shot("settings-light", app: app)
            } else {
                ev.note("Settings: Light appearance chip not found at top")
            }
            if UI.tapAny(app, "Dark", timeout: 2) {
                UI.sleep(1.4)
                ev.shot("settings-dark", app: app)
                if UI.tab(app, "Library") {
                    UI.sleep(1.0)
                    ev.shot("home-dark", app: app)
                }
                if UI.tab(app, "Templates") {
                    UI.sleep(0.9)
                    ev.shot("templates-dark", app: app)
                }
                if UI.tab(app, "Settings") {
                    UI.sleep(0.8)
                    ev.shot("settings-dark-again", app: app)
                }
            }
            if UI.tapAny(app, "System", timeout: 2) {
                UI.sleep(1.2)
                ev.shot("settings-system-restored", app: app)
            } else {
                ev.issue("Settings: System appearance chip not found")
            }
            _ = UI.tab(app, "Library")
            UI.sleep(0.9)
            ev.shot("home-after-appearance", app: app)
            _ = UI.tab(app, "Settings")
            UI.sleep(0.8)
            var scrolled = false
            for _ in 0..<8 {
                if let hit = UI.hittableButton(app, labels: ["Rebuild index"]) {
                    ev.shot("settings-bottom", app: app)
                    hit.tap()
                    scrolled = true
                    break
                }
                UI.dragUp(app, fraction: 0.42)
            }
            if scrolled {
                UI.sleep(1.0)
                ev.shot("rebuild-confirm", app: app)
                let dialogText = UI.textsContaining(app, "Rebuild photo index").prefix(2).joined(separator: " | ")
                ev.note("Rebuild dialog text: \(dialogText)")
                if UI.tapAny(app, "Cancel", timeout: 2) {
                    UI.sleep(0.8)
                    ev.shot("rebuild-cancelled", app: app)
                } else {
                    ev.issue("Rebuild index dialog: Cancel not found")
                }
                if let hit = UI.hittableButton(app, labels: ["Rebuild index"]) {
                    hit.tap()
                    UI.sleep(1.0)
                    ev.shot("rebuild-confirm-again", app: app)
                    if let confirm = UI.hittableButton(app, labels: ["Rebuild index"]) {
                        confirm.tap()
                        UI.sleep(1.2)
                        ev.shot("rebuild-started", app: app)
                        for step in 1...3 {
                            UI.sleep(1.1)
                            ev.shot("rebuild-progress-\(String(format: "%02d", step))", app: app)
                        }
                    } else {
                        ev.issue("Rebuild index dialog: confirm button not found")
                    }
                }
            } else {
                ev.issue("Settings: Rebuild index button not reachable")
                ev.shot("settings-rebuild-missing", app: app)
            }
            _ = UI.tab(app, "Library")
            UI.sleep(1.0)
            ev.shot("home-rebuild-start", app: app)
            let rebuilt = UI.waitForLibraryReady(app)
            ev.note("Library ready after rebuilding the index: \(rebuilt)")
            if !rebuilt { ev.issue("Controls: library did not become ready after Rebuild index") }
            UI.sleep(1.2)
            ev.shot("home-after-rebuild-ready", app: app)
        }

        // Build then cancel.
        if UI.tab(app, "Library") { UI.sleep(0.8) }
        if UI.tapAny(app, "Make a reel", timeout: 4) {
            UI.sleep(1.2)
            UI.setPrompt(app, "2026 recap")
            UI.sleep(0.4)
            _ = UI.waitLabel(app, "Understood", timeout: 25)
            UI.sleep(0.3)
            ev.shot("make-before-build", app: app)
            let build = app.buttons["Build my reel"].firstMatch
            if build.exists && !build.isHittable { UI.reveal(app, build) }
            if build.exists && build.isHittable && build.isEnabled {
                build.tap()
                _ = app.buttons["Cancel build"].firstMatch.waitForExistence(timeout: 15)
                ev.shot("build-progress-first", app: app)
                UI.sleep(1.6)
                ev.shot("build-progress-second", app: app)
                if let cancel = UI.hittableButton(app, labels: ["Cancel build"]) {
                    cancel.tap()
                    UI.sleep(0.5)
                    ev.shot("build-cancel-tapped", app: app)
                    let gone = UI.waitGone(app, "Cancel build", timeout: 25)
                    ev.note("Cancel build dismissed the progress view: \(gone)")
                    UI.sleep(0.9)
                    ev.shot("build-after-cancel", app: app)
                    if app.buttons["Close editor"].exists {
                        ev.note("The cancelled build still opened the editor")
                        _ = UI.tapAny(app, "Close editor", timeout: 3)
                        UI.sleep(1.0)
                        ev.shot("build-after-cancel-editor-closed", app: app)
                    }
                } else {
                    ev.note("Cancel build was no longer available (build finished quickly)")
                }
            } else {
                ev.issue("Controls: Build my reel was not enabled for 2026 recap")
            }
            UI.toTop(app, passes: 7)
            if let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                close.tap()
                UI.sleep(0.8)
            }
        } else {
            ev.issue("Controls: Make a reel button not found")
        }

        // Portrait and landscape.
        _ = UI.tab(app, "Library")
        UI.sleep(0.9)
        UI.toTop(app, passes: 5)
        XCUIDevice.shared.orientation = .landscapeLeft
        UI.sleep(1.7)
        ev.shot("home-landscape", app: app)
        UI.dragUp(app, fraction: 0.4)
        UI.sleep(0.3)
        ev.shot("home-landscape-scrolled", app: app)
        if UI.tab(app, "Templates") {
            UI.sleep(0.9)
            ev.shot("templates-landscape", app: app)
        }
        if UI.tab(app, "Library") {
            UI.sleep(0.9)
            if UI.tapAny(app, "Make a reel", timeout: 3) {
                UI.sleep(1.3)
                ev.shot("make-landscape", app: app)
                _ = UI.tapAny(app, "Close", timeout: 2)
                UI.sleep(0.8)
            } else {
                ev.note("Controls: Make a reel was not reachable in landscape")
                ev.shot("home-landscape-no-make", app: app)
            }
            ev.shot("home-landscape-again", app: app)
        }
        XCUIDevice.shared.orientation = .portrait
        UI.sleep(1.4)
        ev.shot("home-portrait-restored", app: app)
        ev.finish()
    }
}
