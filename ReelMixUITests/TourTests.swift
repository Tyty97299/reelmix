import XCTest

final class TourTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testFirstRunAndAllTabs() {
        ev.begin("tour")
        // The tour keeps real Liquid Glass: it takes the 6 hero PNGs and is the glass smoke path.
        let app = UI.launch([], plainGlass: false)
        UI.sleep(2.5)
        ev.shot("home-first-run-top", app: app)
        UI.dragUp(app, fraction: 0.22)
        ev.shot("home-first-run-scrolled", app: app)
        UI.toTop(app, passes: 3)

        if UI.tab(app, "Templates") {
            UI.sleep(1.0)
            ev.shot("templates-top", app: app)
            for index in 1...6 {
                UI.dragUp(app, fraction: 0.55)
                UI.sleep(0.3)
                ev.shot("templates-scroll-\(index)", app: app)
            }
            UI.toTop(app, passes: 5)
        } else {
            ev.issue("Tab bar: Templates tab not found")
        }

        // The Reels tab is visited after the first scan (reels-empty-after-scan):
        // on a fresh, busy runner its first cold render after Templates stalled
        // the app for minutes, so the tour does not open it before the library exists.
        if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            ev.shot("settings-top", app: app)
            for index in 1...3 {
                UI.dragUp(app, fraction: 0.45)
                ev.shot("settings-scroll-\(index)", app: app)
            }
            UI.toTop(app, passes: 4)
            if UI.tap(app, "Dark", timeout: 2) {
                UI.sleep(1.2)
                ev.shot("settings-dark", app: app)
                _ = UI.tap(app, "Light", timeout: 2)
                UI.sleep(1.0)
                ev.shot("settings-light", app: app)
                _ = UI.tap(app, "System", timeout: 2)
                UI.sleep(0.8)
            } else {
                ev.issue("Settings: Dark appearance chip not found")
            }
            if UI.tap(app, "Open scan", timeout: 2) {
                UI.sleep(1.3)
                ev.shot("scan-sheet-not-determined", app: app)
                if !UI.tap(app, "Done", timeout: 2) { ev.issue("Scan sheet: Done button not found") }
                UI.sleep(0.8)
            } else {
                ev.issue("Settings: Open scan button not found")
            }
        } else {
            ev.issue("Tab bar: Settings tab not found")
        }

        if !UI.tab(app, "Library") { ev.issue("Tab bar: Library tab not found") }
        UI.sleep(0.9)
        ev.shot("home-before-permission", app: app)
        let allow = app.buttons["Allow Photo Access"].firstMatch
        if allow.waitForExistence(timeout: 4) {
            allow.tap()
            UI.sleep(1.2)
            ev.shot("permission-alert", app: app, treeApp: UI.springboard)
            let tapped = UI.answerPhotoAlert(allow: true, app: app)
            ev.note("Permission alert button tapped: \(tapped.isEmpty ? "NONE" : tapped)")
            if tapped.isEmpty { ev.issue("System photo permission alert did not show a Full Access button") }
        } else {
            ev.note("Allow Photo Access button was not shown; access may already be granted")
        }

        var scanningShots = 0
        var ready = false
        // The first scan of 42 photos can take over two minutes on a busy CI runner, and
        // every screenshot in the loop slows it down, so the budget is generous.
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            if app.staticTexts["Scanning your library"].exists {
                if scanningShots < 24 {
                    scanningShots += 1
                    ev.shot("scanning-\(scanningShots)", app: app)
                }
                UI.sleep(0.5)
                continue
            }
            let readyText = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ photos ready'")).firstMatch
            if readyText.exists || app.staticTexts["No photos in your library"].exists {
                ready = true
                break
            }
            UI.sleep(0.5)
        }
        ev.note("Scan finished: \(ready), scanning screenshots: \(scanningShots)")
        if !ready { ev.issue("Library scan did not finish within 300 seconds") }
        UI.sleep(1.8)
        ev.shot("home-authorized-top", app: app)
        ev.hero("Home")
        for index in 1...3 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.4)
            ev.shot("home-scroll-\(index)", app: app)
        }
        UI.toTop(app, passes: 4)

        let scanAgain = app.buttons["Scan again"].firstMatch
        let viewScan = app.buttons["View"].firstMatch
        let scanNow = app.buttons["Scan now"].firstMatch
        let scanChip = scanAgain.exists ? scanAgain : (viewScan.exists ? viewScan : scanNow)
        if scanChip.exists && scanChip.isHittable {
            scanChip.tap()
            UI.sleep(1.6)
            ev.shot("scan-sheet-top", app: app)
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.3)
            ev.shot("scan-sheet-details", app: app)
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.3)
            ev.shot("scan-sheet-privacy", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            ev.shot("scan-sheet-bottom", app: app)
            // Do not drag down inside the sheet: that closes it. Use Done instead.
            if UI.tap(app, "Done", timeout: 2) {
                UI.sleep(0.8)
            } else {
                ev.issue("Scan sheet: Done button not found after details")
                UI.closeSheet(app)
            }
            ev.shot("home-after-scan-sheet", app: app)
            if !UI.tapScanBanner(app).isEmpty {
                UI.sleep(1.6)
                var guardCount = 0
                while app.buttons["Cancel scan"].exists && guardCount < 80 {
                    UI.sleep(0.5)
                    guardCount += 1
                }
                UI.sleep(0.7)
                ev.shot("scan-sheet-reopened", app: app)
                ev.hero("Scan")
                if !UI.tap(app, "Done", timeout: 3) {
                    ev.issue("Scan sheet: Done button not found on reopen")
                    UI.closeSheet(app)
                }
                UI.sleep(0.8)
                ev.shot("home-after-scan-hero", app: app)
            } else {
                ev.issue("Home: scan banner action not found for the Scan hero shot")
            }
        } else {
            ev.issue("Home: scan banner action not found")
        }

        if UI.tab(app, "Templates") {
            UI.sleep(1.0)
            ev.hero("Templates")
            ev.shot("templates-top-after-scan", app: app)
        }

        if UI.tab(app, "Reels") {
            UI.sleep(0.8)
            ev.hero("Reels")
            ev.shot("reels-empty-after-scan", app: app)
            if UI.tap(app, "Make a reel", timeout: 2) {
                UI.sleep(1.5)
                ev.shot("make-empty-from-reels", app: app)
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.3)
                ev.shot("make-empty-hints", app: app)
                UI.closeSheet(app)
                UI.sleep(0.5)
                ev.shot("reels-after-make-close", app: app)
            } else {
                ev.issue("Reels empty state: Make a reel button not found")
            }
        }

        if UI.tab(app, "Library") {
            UI.sleep(0.8)
            if UI.tap(app, "2026 recap", timeout: 2) {
                UI.sleep(1.5)
                _ = UI.waitLabel(app, "Understood", timeout: 25)
                UI.sleep(0.4)
                ev.shot("make-from-home-chip", app: app)
                ev.hero("Make")
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.3)
                ev.shot("make-from-home-chip-details", app: app)
                UI.closeSheet(app)
                UI.sleep(0.5)
                ev.shot("home-after-make-chip", app: app)
            } else {
                ev.issue("Home hero: 2026 recap quick chip not found")
            }
        }

        if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            var rebuildTapped = false
            for _ in 0..<6 {
                if let hit = UI.hittableButton(app, labels: ["Rebuild index"]) {
                    hit.tap()
                    rebuildTapped = true
                    break
                }
                UI.dragUp(app, fraction: 0.35)
                UI.sleep(0.3)
            }
            if rebuildTapped {
                UI.sleep(1.0)
                ev.shot("settings-rebuild-confirm", app: app)
                // iOS 26 shows a popover bubble with only the destructive action. Tap outside it to cancel.
                UI.dismissPopover(app)
                ev.shot("settings-after-cancel", app: app)
            } else {
                ev.issue("Settings: Rebuild index button not found")
            }
            UI.toTop(app, passes: 5)
            UI.sleep(0.5)
            ev.hero("Settings")
            ev.shot("settings-final", app: app)
        }
        ev.finish()
    }
}
