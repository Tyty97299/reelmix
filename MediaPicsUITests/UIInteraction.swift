import XCTest

extension UI {
    // MARK: - Tapping

    @discardableResult
    static func safeTap(_ element: XCUIElement) -> Bool {
        guard element.exists && element.isHittable else { return false }
        element.tap()
        return true
    }

    /// Scrolls an element into the comfortable middle of the screen, clear of the screen edges.
    @discardableResult
    static func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement, maxSteps: Int = 8) -> Bool {
        let screen = app.frame
        let lowLimit = screen.height - 200
        let highLimit: CGFloat = 90
        for _ in 0..<maxSteps {
            guard element.exists else { return false }
            let frame = element.frame
            if frame.width > 0 && frame.maxY <= lowLimit && frame.minY >= highLimit && element.isHittable { return true }
            if frame.midY > lowLimit {
                dragUp(app, fraction: 0.22)
            } else if frame.maxY < highLimit {
                dragDown(app, fraction: 0.25, from: 0.45)
            } else {
                dragUp(app, fraction: 0.12)
            }
            sleep(0.3)
        }
        return element.exists && element.isHittable
    }

    /// Taps an element by its own centre point only after scrollIntoView puts it clear of the edges.
    @discardableResult
    static func tapInView(_ app: XCUIApplication, _ element: XCUIElement, timeout: TimeInterval = 8.0) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if scrollIntoView(app, element, maxSteps: 4) {
                let screen = app.frame
                let frame = element.frame
                if frame.width > 0 && frame.maxY <= screen.height - 120 && frame.minY >= 70 && element.isHittable {
                    element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    return true
                }
            }
            sleep(0.4)
        }
        return false
    }

    /// Taps the first hittable button with this exact label.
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

    /// Taps a glass chip or any button that can sit in a horizontal row.
    @discardableResult
    static func tapChip(_ app: XCUIApplication, _ label: String, maxSwipes: Int = 9) -> Bool {
        let button = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
        var tries = 0
        var nudged = false
        while tries < maxSwipes {
            if button.exists {
                if button.isHittable {
                    button.tap()
                    return true
                }
                let frame = button.frame
                let screen = app.frame
                let offLeft = frame.minX < screen.minX + 4
                let offRight = frame.maxX > screen.maxX - 4
                if frame.midY < 150 || frame.midY > screen.height - 190 {
                    let atTop = frame.midY < 150
                    if !nudged {
                        if atTop { dragDown(app, fraction: 0.3, from: 0.36) } else { dragUp(app, fraction: 0.3) }
                        nudged = true
                    } else {
                        let y = atTop ? max(frame.midY, 76) : min(frame.midY, screen.height - 150)
                        if offLeft { dragRight(app, atY: y) } else { dragLeft(app, atY: y) }
                    }
                } else if offLeft {
                    dragRight(app, atY: frame.midY)
                } else {
                    dragLeft(app, atY: frame.midY)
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

    // MARK: - Text fields

    static func input(_ app: XCUIApplication, identifier: String? = nil) -> XCUIElement {
        if let identifier {
            let match = app.textFields[identifier]
            if match.exists { return match }
            let view = app.textViews[identifier]
            if view.exists { return view }
        }
        let fields = app.textFields.allElementsBoundByIndex.filter { $0.exists }
        if let hit = fields.first(where: { $0.isHittable }) { return hit }
        if let first = fields.first { return first }
        let views = app.textViews.allElementsBoundByIndex.filter { $0.exists }
        if let hit = views.first(where: { $0.isHittable }) { return hit }
        if let first = views.first { return first }
        return app.textFields.firstMatch
    }

    @discardableResult
    static func focusForTyping(_ app: XCUIApplication, _ field: XCUIElement) -> Bool {
        for _ in 0..<5 {
            if app.keyboards.firstMatch.exists { return true }
            field.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 10) { return true }
            sleep(1.5)
        }
        return app.keyboards.firstMatch.exists
    }

    /// Types text into the album prompt box after clearing it.
    static func setPrompt(_ app: XCUIApplication, _ text: String, identifier: String = "mediapics.prompt") {
        let clear = app.buttons["Clear prompt"].firstMatch
        if clear.exists && clear.isHittable {
            clear.tap()
            sleep(0.25)
        }
        let field = input(app, identifier: identifier)
        if !field.waitForExistence(timeout: 4) {
            Evidence.shared.issue("Prompt field \(identifier) was not found")
            return
        }
        if !field.isHittable { reveal(app, field) }
        if field.exists && field.isHittable {
            if focusForTyping(app, field) {
                if let current = field.value as? String, !current.isEmpty, current != "Make an album of 30-50 pictures of my 2026 year" {
                    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
                }
                if !text.isEmpty {
                    field.typeText(text)
                }
            } else {
                Evidence.shared.issue("Prompt keyboard did not appear")
            }
        }
        sleep(0.3)
        dismissKeyboard(app)
    }

    /// Hides the software keyboard with one short drag above it.
    static func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        let keyboard = app.keyboards.firstMatch.frame
        let doneButtons = app.buttons.matching(NSPredicate(format: "label ==[c] 'Done'")).allElementsBoundByIndex
        for button in doneButtons where button.exists && button.isHittable && button.isEnabled
            && button.frame.minY >= keyboard.minY - 110 && button.frame.maxY <= keyboard.minY + 4 {
            button.tap()
            sleep(0.35)
            break
        }
        guard app.keyboards.firstMatch.exists else { return }
        let height = max(1, app.frame.height)
        let y = max(0.12, min(0.42, (keyboard.minY - 200) / height))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: max(0.05, y - 0.18)))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.4)
    }

    // MARK: - Permissions

    static func findAlertButton(allow: Bool, app: XCUIApplication) -> XCUIElement? {
        let predicate = NSPredicate(format: "label CONTAINS[c] 'access' OR label CONTAINS[c] 'photos' OR label CONTAINS[c] 'now' OR label CONTAINS[c] 'deny' OR label CONTAINS[c] 'allow' OR label CONTAINS[c] 'keep current' OR label CONTAINS[c] 'limit'")
        for board in [springboard, app] {
            let buttons = board.buttons.matching(predicate).allElementsBoundByIndex
            for button in buttons {
                let label = button.label.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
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

    static func answerPhotoAlert(allow: Bool, app: XCUIApplication, timeout: TimeInterval = 25.0) -> String {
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

    /// Answers the first-run photo permission alert. Does nothing when access is already decided.
    static func ensureAuthorized(_ app: XCUIApplication, rounds: Int = 4) {
        sleep(1.0)
        let allow = app.buttons["Allow Photo Access"].firstMatch
        guard allow.waitForExistence(timeout: 20) else { return }
        // Give the app a moment to finish its first frame before the tap is synthesized.
        if !app.keyboards.firstMatch.exists { sleep(0.6) }
        var tapped = ""
        for _ in 0..<rounds {
            if allow.exists && allow.isHittable { allow.tap() } else if allow.exists { reveal(app, allow); if allow.isHittable { allow.tap() } }
            tapped = answerPhotoAlert(allow: true, app: app, timeout: 90)
            if !tapped.isEmpty { break }
            sleep(0.8)
            if !allow.exists { break }
        }
        Evidence.shared.log("Permission alert button tapped: \(tapped.isEmpty ? "NONE" : tapped)")
        sleep(0.8)
    }

    /// Waits until every photo is tagged (or the library is empty).
    static func waitForTaggingReady(_ app: XCUIApplication, timeout: TimeInterval = 480) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if app.staticTexts["All photos tagged"].exists { return true }
            if app.staticTexts["0 of 0 photos tagged"].exists { return true }
            if app.buttons["Allow Photo Access"].exists { ensureAuthorized(app) }
            sleep(0.6)
        }
        return app.staticTexts["All photos tagged"].exists || app.staticTexts["0 of 0 photos tagged"].exists
    }

    // MARK: - Sheets

    /// Closes a sheet: taps Close, Done or Cancel when hittable, otherwise drags the sheet down.
    static func closeSheet(_ app: XCUIApplication) {
        for attempt in 0..<6 {
            let keyboardUp = app.keyboards.firstMatch.exists
            for label in ["Close", "Done", "Cancel"] {
                let matches = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).allElementsBoundByIndex
                if let hit = matches.first(where: { element in
                    guard element.exists && element.isHittable else { return false }
                    if label == "Done" && keyboardUp && element.frame.midY > app.frame.midY { return false }
                    return true
                }) {
                    hit.tap()
                    sleep(0.8)
                    return
                }
            }
            guard attempt < 5 else { break }
            if !app.keyboards.firstMatch.exists {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.30))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.77))
                start.press(forDuration: 0.05, thenDragTo: end)
            } else {
                dragDown(app, fraction: 0.55)
            }
            sleep(0.25)
        }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.8)
    }

    /// iOS 26 shows a confirmation as a popover bubble with only the destructive action inside.
    static func tapPopoverDestructive(_ app: XCUIApplication) {
        let button = app.buttons["Delete album"].firstMatch
        if button.exists && button.isHittable {
            button.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        }
        sleep(0.9)
    }

    /// Dismisses a popover confirmation by tapping outside it.
    static func dismissPopover(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        sleep(0.9)
    }
}
