import XCTest

final class PermissionTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testNotDeterminedDeniedAndAlerts() {
        ev.begin("perm")
        let app = UI.launch([])
        UI.sleep(2.6)
        ev.shot("home-not-determined-top", app: app)
        if UI.tab(app, "Templates") {
            UI.sleep(0.9)
            ev.shot("templates-not-determined", app: app)
        }
        if UI.tab(app, "Reels") {
            UI.sleep(0.9)
            ev.shot("reels-not-determined", app: app)
        }
        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            ev.shot("settings-not-determined-top", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            ev.shot("settings-not-determined-scrolled", app: app)
        }
        if UI.tab(app, "Library") { ev.shot("home-not-determined-before-allow", app: app) }
        UI.sleep(0.6)
        if !UI.tapAny(app, "Allow Photo Access", timeout: 4) {
            ev.issue("Permission: Allow Photo Access button not shown on first run")
            ev.shot("no-allow-button", app: app)
            ev.finish()
            return
        }
        // The system alert can take several seconds to show on a busy runner.
        let alertShown = UI.waitForPhotoAlert(allow: false, app: app, timeout: 15)
        ev.shot("permission-alert", app: app, treeApp: UI.springboard)
        var denied = UI.answerPhotoAlert(allow: false, app: app, timeout: alertShown ? 6 : 20)
        if denied.isEmpty {
            let again = app.buttons["Allow Photo Access"].firstMatch
            if again.exists && again.isHittable {
                again.tap()
                UI.sleep(1.0)
            }
            denied = UI.answerPhotoAlert(allow: false, app: app, timeout: 25)
        }
        ev.note("Denied permission with alert button: \(denied.isEmpty ? "NONE" : denied)")
        if denied.isEmpty { ev.issue("Permission alert did not show a deny button") }
        UI.sleep(1.5)
        ev.shot("home-denied-top", app: app)
        let openSettings = app.buttons["Open Settings"].firstMatch
        let allowAgain = app.buttons["Allow Photo Access"].firstMatch
        ev.note("Denied Home: Open Settings visible=\(openSettings.exists), Allow Photo Access visible=\(allowAgain.exists)")
        if !openSettings.exists && !allowAgain.exists { ev.issue("Home denied state: no Open Settings or Allow Photo Access button") }
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.35)
        ev.shot("home-denied-scrolled", app: app)
        UI.toTop(app, passes: 5)
        ev.shot("home-denied-top-again", app: app)
        UI.dragDown(app, fraction: 0.5)
        UI.sleep(0.5)
        ev.shot("home-pull-down-1", app: app)
        UI.dragDown(app, fraction: 0.6)
        UI.sleep(0.5)
        ev.shot("home-pull-down-2", app: app)
        UI.dragDown(app, fraction: 0.6)
        UI.sleep(0.5)
        ev.shot("home-pull-down-3", app: app)
        UI.dragUp(app, fraction: 0.5)
        UI.sleep(0.4)

        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            ev.shot("settings-denied-top", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.3)
            ev.shot("settings-denied-scrolled", app: app)
            if UI.openScanFromSettings(app) {
                UI.sleep(1.4)
                ev.shot("scan-sheet-denied", app: app)
                UI.closeSheet(app)
                UI.sleep(0.5)
            } else {
                ev.note("Denied Settings: no scan sheet button")
            }
            UI.toTop(app, passes: 6)
        }

        if UI.tab(app, "Library") {
            UI.sleep(0.8)
            if UI.tapAny(app, "Open Settings", timeout: 4) {
                UI.sleep(2.8)
                ev.shot("opened-settings-app", app: app)
                let settingsRunning = UI.settingsApp.state == .runningForeground
                ev.note("Open Settings opened the Settings app: \(settingsRunning)")
                if !settingsRunning { ev.issue("Home denied state: Open Settings did not open the Settings app") }
                app.activate()
                UI.sleep(1.6)
                ev.shot("back-in-reelmix", app: app)
            } else {
                ev.note("Denied Home: Open Settings button not tappable")
            }
        }

        // Relaunch to reach the permission alert again; iOS shows it again for notDetermined.
        app.terminate()
        let second = UI.launch([])
        UI.sleep(2.4)
        ev.shot("relaunch-top", app: second)
        if let allow = UI.hittableButton(second, labels: ["Allow Photo Access"]) {
            allow.tap()
            let secondShown = UI.waitForPhotoAlert(allow: true, app: second, timeout: 15)
            ev.shot("permission-alert-second", app: second, treeApp: UI.springboard)
            var allowed = UI.answerPhotoAlert(allow: true, app: second, timeout: secondShown ? 6 : 20)
            if allowed.isEmpty {
                let again = second.buttons["Allow Photo Access"].firstMatch
                if again.exists && again.isHittable {
                    again.tap()
                    UI.sleep(1.0)
                }
                allowed = UI.answerPhotoAlert(allow: true, app: second, timeout: 25)
            }
            ev.note("Second alert answered with: \(allowed.isEmpty ? "NONE" : allowed)")
            if allowed.isEmpty { ev.issue("Second permission alert did not show an allow button") }
            UI.sleep(1.0)
            var scanningShots = 0
            var ready = false
            let deadline = Date().addingTimeInterval(150)
            while Date() < deadline {
                if second.staticTexts["Scanning your library"].exists {
                    if scanningShots < 6 {
                        scanningShots += 1
                        ev.shot("allowed-scanning-\(scanningShots)", app: second)
                    }
                    UI.sleep(0.5)
                    continue
                }
                let readyText = second.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ photos ready'")).firstMatch
                if readyText.exists {
                    ready = true
                    break
                }
                UI.sleep(0.5)
            }
            ev.note("Library ready after allowing: \(ready)")
            if !ready { ev.issue("Permission: library did not become ready after allowing access") }
            UI.sleep(1.6)
            ev.shot("home-allowed-top", app: second)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("home-allowed-scrolled", app: second)
            UI.toTop(second, passes: 6)
        } else if second.buttons["Open Settings"].exists {
            ev.note("After relaunch the app stayed denied (iOS remembered the deny), as expected on iOS 18+")
            ev.shot("relaunch-denied", app: second)
        } else {
            ev.issue("Permission: after relaunch neither Allow Photo Access nor Open Settings was shown")
            ev.shot("relaunch-unknown", app: second)
        }
        ev.finish()
    }
}
