import XCTest

extension UI {
    // MARK: - Tapping

    @discardableResult
    static func safeTap(_ element: XCUIElement) -> Bool {
        guard element.exists && element.isHittable else { return false }
        element.tap()
        return true
    }

    /// Taps the first hittable button with this exact label. Use it when the same
    /// label exists on a background screen behind a sheet.
    @discardableResult
    static func tapAny(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 3.0) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).allElementsBoundByIndex
            if let hit = matches.first(where: { $0.exists && $0.isHittable }) {
                hit.tap()
                return true
            }
            sleep(0.25)
        }
        return false
    }

    @discardableResult
    static func tap(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 3.0, scroll: Bool = true) -> Bool {
        let button = app.buttons[label].firstMatch
        if button.waitForExistence(timeout: min(timeout, 1.5)) {
            if !button.isHittable && scroll { reveal(app, button) }
            if button.exists && button.isHittable {
                button.tap()
                return true
            }
        }
        if timeout > 1.5 {
            let any = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
            if any.waitForExistence(timeout: timeout - 1.5) {
                if !any.isHittable && scroll { reveal(app, any) }
                if any.exists && any.isHittable {
                    any.tap()
                    return true
                }
            }
        }
        return false
    }

    @discardableResult
    static func tapChip(_ app: XCUIApplication, _ label: String, maxSwipes: Int = 7) -> Bool {
        let button = app.buttons[label].firstMatch
        var tries = 0
        while tries < maxSwipes {
            if button.exists {
                if button.isHittable {
                    button.tap()
                    return true
                }
                let frame = button.frame
                let y = min(max(frame.midY, 150), app.frame.height - 170)
                if frame.minX < app.frame.minX {
                    dragRight(app, atY: y)
                } else {
                    dragLeft(app, atY: y)
                }
            } else {
                dragUp(app, fraction: 0.2)
            }
            tries += 1
        }
        if button.exists && button.isHittable {
            button.tap()
            return true
        }
        return false
    }

    @discardableResult
    static func tab(_ app: XCUIApplication, _ name: String) -> Bool {
        let bar = app.tabBars.firstMatch
        if bar.exists {
            let button = bar.buttons[name]
            if button.exists && button.isHittable {
                button.tap()
                return true
            }
        }
        return tap(app, name, timeout: 2.0, scroll: false)
    }

    @discardableResult
    static func scrollToButton(_ app: XCUIApplication, prefix: String, maxSwipes: Int = 16) -> Bool {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", prefix)).firstMatch
        for _ in 0..<maxSwipes {
            if button.exists {
                if button.isHittable { return true }
                reveal(app, button, maxSteps: 3)
                if button.exists && button.isHittable { return true }
            }
            dragUp(app, fraction: 0.45)
        }
        return button.exists && button.isHittable
    }

    // MARK: - Text fields

    /// The first text field or text view on the current screen. Every ReelMix screen
    /// has at most one text input, so the tests do not need private identifiers.
    static func input(_ app: XCUIApplication) -> XCUIElement {
        let fields = app.textFields.allElementsBoundByIndex.filter { $0.exists }
        if let hit = fields.first(where: { $0.isHittable }) { return hit }
        if let first = fields.first { return first }
        let views = app.textViews.allElementsBoundByIndex.filter { $0.exists }
        if let hit = views.first(where: { $0.isHittable }) { return hit }
        if let first = views.first { return first }
        return app.textFields.firstMatch
    }

    @discardableResult
    static func typeInto(_ app: XCUIApplication, text: String) -> Bool {
        let field = input(app)
        if !field.waitForExistence(timeout: 4) {
            return false
        }
        if !field.isHittable { reveal(app, field) }
        guard field.exists && field.isHittable else { return false }
        field.tap()
        sleep(0.35)
        field.typeText(text)
        sleep(0.2)
        return true
    }

    static func setPrompt(_ app: XCUIApplication, _ text: String) {
        let clear = app.buttons["Clear request"].firstMatch
        if clear.exists && clear.isHittable {
            clear.tap()
            sleep(0.25)
        }
        let field = input(app)
        if !field.waitForExistence(timeout: 4) {
            Evidence.shared.issue("Make prompt field was not found")
            return
        }
        if !field.isHittable { reveal(app, field) }
        if field.exists && field.isHittable {
            field.tap()
            sleep(0.3)
        }
        if !text.isEmpty {
            field.typeText(text)
        }
        sleep(0.25)
    }

    static func dismissKeyboard(_ app: XCUIApplication) {
        if app.keyboards.firstMatch.exists {
            dragUp(app, fraction: 0.12)
            sleep(0.35)
        }
    }

    // MARK: - Permissions

    static func findAlertButton(allow: Bool, app: XCUIApplication) -> XCUIElement? {
        for board in [springboard, app] {
            let buttons = board.buttons.allElementsBoundByIndex.filter { $0.exists }
            for button in buttons {
                let label = button.label.lowercased()
                if allow {
                    if label.contains("full access") || label.contains("all photos") { return button }
                } else {
                    if label.contains("don't allow") || label.contains("dont allow") || label.contains("not now")
                        || label == "deny" || label.contains("keep current") {
                        return button
                    }
                }
            }
        }
        return nil
    }

    static func answerPhotoAlert(allow: Bool, app: XCUIApplication, timeout: TimeInterval = 8.0) -> String {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let button = findAlertButton(allow: allow, app: app) {
                let label = button.label
                button.tap()
                return label
            }
            sleep(0.3)
        }
        return ""
    }

    static func ensureAuthorized(_ app: XCUIApplication) {
        sleep(1.2)
        if app.staticTexts["Make a new reel"].exists || app.staticTexts["No photos in your library"].exists { return }
        let allow = app.buttons["Allow Photo Access"].firstMatch
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
            sleep(0.9)
            let tapped = answerPhotoAlert(allow: true, app: app)
            Evidence.shared.log("Permission alert button tapped: \(tapped.isEmpty ? "NONE" : tapped)")
            sleep(0.8)
        }
    }

    static func waitForLibraryReady(_ app: XCUIApplication, timeout: TimeInterval = 150) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        let scanning = app.staticTexts["Scanning your library"]
        let ready = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ photos ready'")).firstMatch
        while Date() < deadline {
            if app.staticTexts["No photos in your library"].exists { return true }
            if ready.exists && !scanning.exists {
                sleep(0.6)
                return true
            }
            if app.staticTexts["Scan your library"].exists {
                let scanNow = app.buttons["Scan now"].firstMatch
                if scanNow.exists && scanNow.isHittable { scanNow.tap(); sleep(0.4) }
            }
            sleep(0.5)
        }
        return app.staticTexts["Make a new reel"].exists || app.staticTexts["No photos in your library"].exists
    }
}
