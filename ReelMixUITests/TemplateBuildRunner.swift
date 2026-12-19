import XCTest

enum TemplateBuildRunner {
    static func run(_ names: [String], ev: Evidence) {
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        for (index, name) in names.enumerated() {
            let slug = UI.slug(name)
            if !UI.tab(app, "Library") {
                ev.issue("Tab bar: Library tab not found")
                break
            }
            UI.sleep(0.8)
            if let sheetClose = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                sheetClose.tap()
                UI.sleep(0.8)
            }
            if !UI.tapAny(app, "Make a reel", timeout: 4) {
                ev.issue("Home: Make a reel button not found for '\(name)'")
                break
            }
            UI.sleep(1.2)
            UI.setPrompt(app, name)
            UI.sleep(0.4)
            if !UI.waitLabel(app, "Understood", timeout: 25) {
                ev.shot("\(slug)-not-understood", app: app)
                ev.issue("Template build: '\(name)' was not understood within 25 s")
                _ = UI.tapAny(app, "Close", timeout: 2)
                UI.sleep(0.8)
                continue
            }
            UI.sleep(0.3)
            ev.shot("\(index + 1)-\(slug)-make-top", app: app)
            UI.dragUp(app, fraction: 0.46)
            UI.sleep(0.35)
            ev.shot("\(index + 1)-\(slug)-make-details", app: app)
            UI.dragUp(app, fraction: 0.46)
            UI.sleep(0.35)
            ev.shot("\(index + 1)-\(slug)-make-bottom", app: app)
            let build = app.buttons["Build my reel"].firstMatch
            if build.exists && !build.isHittable { UI.reveal(app, build) }
            guard build.exists && build.isHittable && build.isEnabled else {
                ev.shot("\(slug)-build-not-available", app: app)
                ev.issue("Template build: Build my reel was not enabled for '\(name)'")
                UI.closeSheet(app)
                UI.sleep(0.5)
                continue
            }
            build.tap()
            var progressShot = 0
            var lastShot = Date.distantPast
            var opened = false
            var taps = 1
            var lastTap = Date()
            let deadline = Date().addingTimeInterval(300)
            while Date() < deadline {
                if app.buttons["Close editor"].exists && app.staticTexts["Editor"].exists { opened = true; break }
                if app.alerts.firstMatch.exists { break }
                // On a loaded runner the first tap can be lost while the sheet settles:
                // if no progress view, alert or editor shows up, tap Build my reel again.
                if taps < 3, Date().timeIntervalSince(lastTap) > 12,
                   !app.buttons["Cancel build"].exists, !app.staticTexts["Making your reel"].exists {
                    let again = app.buttons["Build my reel"].firstMatch
                    if again.exists && again.isHittable && again.isEnabled {
                        again.tap()
                        taps += 1
                        lastTap = Date()
                        lastShot = Date()
                    }
                }
                if Date().timeIntervalSince(lastShot) > 1.0 && progressShot < 4 {
                    progressShot += 1
                    lastShot = Date()
                    ev.shot("\(index + 1)-\(slug)-progress-\(String(format: "%02d", progressShot))", app: app)
                }
                UI.sleep(0.35)
            }
            if !opened {
                ev.shot("\(slug)-no-editor", app: app)
                if app.alerts.firstMatch.exists {
                    ev.issue("Template build: '\(name)' showed an alert: \(UI.alertText(app.alerts.firstMatch))")
                    _ = UI.tapAlertButton(app, "OK")
                } else {
                    ev.issue("Template build: editor did not open for '\(name)'")
                }
                UI.sleep(0.8)
                // Close the Make sheet so the next template starts from the Home tab.
                UI.closeSheet(app)
                UI.sleep(0.6)
                continue
            }
            ev.note("Template build '\(name)' → editor subtitle: \(UI.editorSubtitle(app))")
            UI.sleep(2.2)
            ev.shot("\(index + 1)-\(slug)-editor-top", app: app)
            for second in 1...3 {
                UI.sleep(1.2)
                ev.shot("\(index + 1)-\(slug)-playback-\(String(format: "%02d", second))", app: app)
            }
            for step in 1...2 {
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.35)
                ev.shot("\(index + 1)-\(slug)-editor-scroll-\(step)", app: app)
            }
            UI.toTop(app, passes: 3)
            if !UI.tapAny(app, "Close editor", timeout: 3) {
                ev.issue("Template build: Close editor button not found after '\(name)'")
                app.terminate()
                _ = UI.launch([])
                UI.ensureAuthorized(app)
                _ = UI.waitForLibraryReady(app)
            }
            UI.sleep(1.4)
            ev.shot("\(index + 1)-\(slug)-after-close", app: app)
            if let close = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                close.tap()
                UI.sleep(0.8)
            }
        }
        if UI.tab(app, "Reels") {
            UI.sleep(1.2)
            ev.shot("reels-after-builds", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.35)
            ev.shot("reels-after-builds-scrolled", app: app)
        }
    }
}
