import XCTest

extension UI {
    // MARK: - Tapping

    @discardableResult
    static func safeTap(_ element: XCUIElement) -> Bool {
        guard element.exists && element.isHittable else { return false }
        element.tap()
        return true
    }

    /// Scrolls an element into the comfortable middle of the screen, clear of the
    /// pinned bottom action bar (about 190 pt at the bottom) and of the top edge.
    /// A control that peeks out under the bottom bar reports hittable, and a plain
    /// tap on it then scrolls the sheet and can land on Build my reel instead.
    @discardableResult
    static func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement, maxSteps: Int = 8) -> Bool {
        let screen = app.frame
        let lowLimit = screen.height - 190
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

    /// Taps an element by its own centre point only after scrollIntoView puts it
    /// clear of the screen edges, so XCUITest does not scroll-and-tap on its own.
    @discardableResult
    static func tapInView(_ app: XCUIApplication, _ element: XCUIElement, timeout: TimeInterval = 8.0) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if scrollIntoView(app, element, maxSteps: 4) {
                let screen = app.frame
                let frame = element.frame
                if frame.width > 0 && frame.maxY <= screen.height - 170 && frame.minY >= 80 && element.isHittable {
                    element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    return true
                }
            }
            sleep(0.4)
        }
        return false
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
    static func tapChip(_ app: XCUIApplication, _ label: String, maxSwipes: Int = 9) -> Bool {
        let button = app.buttons[label].firstMatch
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
                // A chip in a horizontal row can sit off screen sideways, and the whole row
                // can sit at the top or bottom edge of the screen (clipped by the sheet or
                // the tab bar). Move the sheet first so the row is fully on screen; the drag
                // starts on plain text, because a drag that starts on a control such as the
                // photo count slider does nothing. If that does not move the row, drag the
                // row itself sideways at the nearest point inside the screen.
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

    /// Taps a text field and waits for the software keyboard. A stalled simulator can
    /// take many seconds to show the keyboard after a tap, and typing before it shows
    /// fails with "Neither element nor any descendant has keyboard focus".
    @discardableResult
    static func focusForTyping(_ app: XCUIApplication, _ field: XCUIElement) -> Bool {
        for _ in 0..<3 {
            if app.keyboards.firstMatch.exists { return true }
            field.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 8) { return true }
            sleep(1.0)
        }
        return app.keyboards.firstMatch.exists
    }

    @discardableResult
    static func typeInto(_ app: XCUIApplication, text: String) -> Bool {
        let field = input(app)
        if !field.waitForExistence(timeout: 4) {
            return false
        }
        if !field.isHittable { reveal(app, field) }
        guard field.exists && field.isHittable else { return false }
        guard focusForTyping(app, field) else {
            Evidence.shared.issue("Keyboard did not appear for a text field")
            return false
        }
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
            if !text.isEmpty {
                if focusForTyping(app, field) {
                    field.typeText(text)
                } else {
                    Evidence.shared.issue("Make prompt keyboard did not appear")
                }
            }
        }
        sleep(0.25)
        dismissKeyboard(app)
    }

    /// Hides the software keyboard quickly. The multi-line prompt fields keep the
    /// keyboard's own Done key as a newline key, so the wait is bounded: one toolbar
    /// Done tap if it is showing, then one short drag above the keyboard. Make, Editor
    /// and the Shot editor use .scrollDismissesKeyboard(.immediately), so that drag
    /// also puts the keyboard away.
    static func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        let keyboard = app.keyboards.firstMatch.frame
        // Only a Done button that belongs to the keyboard's own toolbar, just above
        // the keys. A sheet can have its own Done button in its header (the shot
        // editor does), and tapping that one closes the whole sheet.
        let doneButtons = app.buttons.matching(NSPredicate(format: "label ==[c] 'Done'")).allElementsBoundByIndex
        for button in doneButtons where button.exists && button.isHittable && button.isEnabled
            && button.frame.minY >= keyboard.minY - 110 && button.frame.maxY <= keyboard.minY + 4 {
            button.tap()
            sleep(0.35)
            break
        }
        guard app.keyboards.firstMatch.exists else { return }
        let height = max(1, app.frame.height)
        // Start the drag well above the keyboard. Make, Editor and the shot editor
        // keep their bottom action bar just above the keyboard, and a drag that
        // starts on that bar never reaches the scroll view. About 40 percent of
        // the screen height is always inside the scrollable content.
        let y = max(0.12, min(0.42, (keyboard.minY - 240) / height))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: max(0.05, y - 0.18)))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.4)
    }

    // MARK: - Permissions

    static func findAlertButton(allow: Bool, app: XCUIApplication) -> XCUIElement? {
        // One filtered query per board: enumerating every button on SpringBoard
        // (icons, status bar) took many seconds per pass on a slow simulator.
        let predicate = NSPredicate(format: "label CONTAINS[c] 'access' OR label CONTAINS[c] 'photos' OR label CONTAINS[c] 'now' OR label CONTAINS[c] 'deny' OR label CONTAINS[c] 'allow' OR label CONTAINS[c] 'keep current' OR label CONTAINS[c] 'limit'")
        for board in [springboard, app] {
            let buttons = board.buttons.matching(predicate).allElementsBoundByIndex
            for button in buttons {
                // iOS writes "Don\u{2019}t Allow" with a typographic apostrophe (U+2019).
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

    /// Waits until the photo permission alert shows one of its buttons.
    static func waitForPhotoAlert(allow: Bool, app: XCUIApplication, timeout: TimeInterval = 15.0) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if findAlertButton(allow: allow, app: app) != nil { return true }
            sleep(0.3)
        }
        return false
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

    static func ensureAuthorized(_ app: XCUIApplication, rounds: Int = 4) {
        sleep(1.2)
        if app.staticTexts["Make a new reel"].exists || app.staticTexts["No photos in your library"].exists { return }
        let allow = app.buttons["Allow Photo Access"].firstMatch
        guard allow.waitForExistence(timeout: 8) else { return }
        // The system photo permission alert can take minutes to show up on a slow, loaded
        // simulator. Tap the app button again whenever the first-run screen is still up,
        // and wait a long time for the alert's own button before touching the app again:
        // a tap on the app while the alert is still on screen makes XCUITest's default
        // handler dismiss the alert with "Don’t Allow".
        var tapped = ""
        for _ in 0..<rounds {
            if allow.exists { allow.tap() }
            tapped = answerPhotoAlert(allow: true, app: app, timeout: 100)
            if !tapped.isEmpty { break }
            sleep(0.8)
            if !allow.exists { break }
        }
        Evidence.shared.log("Permission alert button tapped: \(tapped.isEmpty ? "NONE" : tapped)")
        sleep(0.8)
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

    /// Closes the current sheet and opens the Make sheet again from Home.
    @discardableResult
    static func reopenMake(_ app: XCUIApplication, context: String = "") -> Bool {
        for _ in 0..<3 {
            // A build that is still running takes over the screen with its own
            // Cancel build button. Cancel it so the sheet can be closed.
            let cancel = app.buttons["Cancel build"].firstMatch
            if cancel.exists && cancel.isHittable {
                cancel.tap()
                _ = waitGone(app, "Cancel build", timeout: 20)
                sleep(0.8)
            }
            // A build that finished opens the editor instead of the Make sheet.
            // Close the editor first, even when its own Close button is scrolled
            // off screen (closeEditor scrolls back up to it).
            if app.buttons["Close editor"].exists {
                _ = closeEditor(app)
                sleep(1.0)
            }
            closeSheet(app)
            sleep(0.5)
            if app.buttons["Close editor"].exists {
                _ = closeEditor(app)
                sleep(1.0)
            }
            // The floating action button on Home also carries the label "Make a
            // reel". A tap on it behind an open sheet does nothing, so pick the
            // wide Home button and confirm the Make sheet really opened.
            let homeButtons = app.buttons.matching(NSPredicate(format: "label ==[c] 'Make a reel'")).allElementsBoundByIndex
            if let home = homeButtons.first(where: { $0.exists && $0.isHittable && $0.frame.width > 150 }) {
                home.tap()
                let field = input(app)
                if field.waitForExistence(timeout: 10) {
                    sleep(0.8)
                    return true
                }
            } else {
                sleep(0.8)
            }
        }
        Evidence.shared.issue("Make: Make a reel button not found after closing the sheet\(context.isEmpty ? "" : " (\(context))")")
        return false
    }

    /// Closes a sheet: taps its Close or Done button when it is on screen, otherwise
    /// scrolls the sheet back to the top (a drag down only scrolls a long sheet) until
    /// the button is hittable, and drags the sheet down only as a last resort.
    static func closeSheet(_ app: XCUIApplication) {
        // A running build shows Cancel build instead of Close.
        let cancel = app.buttons["Cancel build"].firstMatch
        if cancel.exists && cancel.isHittable {
            cancel.tap()
            _ = waitGone(app, "Cancel build", timeout: 20)
            sleep(0.6)
        }
        // The editor is a sheet with its own Close editor button, which scrolls
        // off screen when the editor is scrolled down. closeEditor scrolls back.
        if app.buttons["Close editor"].exists {
            _ = closeEditor(app)
            sleep(1.0)
            // If the editor closed over the Make sheet, that sheet is still open
            // and still has a Close button: only return when the prompt field is
            // gone too (we are back on Home).
            if !app.buttons["Close editor"].exists && !input(app).exists { return }
        }
        // A scrolled sheet can push its Close button out of the accessibility tree,
        // so try Close/Done before each scroll-to-top pass instead of giving up
        // when the button cannot be found yet. A "Done" button in the lower half
        // of the screen while a keyboard is up is the keyboard toolbar pill or its
        // return key: it does not close a sheet.
        for attempt in 0..<8 {
            let keyboardUp = app.keyboards.firstMatch.exists
            for label in ["Close", "Done"] {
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
            guard attempt < 7 else { break }
            // Scroll the sheet back up by dragging in the left screen margin (the
            // sheets inset their cards 20 pt). A drag that starts on the photo count
            // slider, a switch or a chip row does not scroll the sheet: the Make
            // sheet puts the slider right in the middle of the screen for some
            // requests, and a drag there left the Close button out of reach.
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

    /// The editor's Close button sits at the top of its scroll view, so it scrolls
    /// off screen when the editor is scrolled down to the export card. Scroll back
    /// to the top first, then tap it.
    @discardableResult
    static func closeEditor(_ app: XCUIApplication) -> Bool {
        let close = app.buttons["Close editor"].firstMatch
        for _ in 0..<8 {
            if close.exists && close.isHittable {
                close.tap()
                sleep(0.8)
                return true
            }
            dragDown(app, fraction: 0.6)
            sleep(0.25)
        }
        if close.exists && close.isHittable {
            close.tap()
            sleep(0.8)
            return true
        }
        return false
    }

    /// iOS 26 shows a confirmation as a popover bubble with only the destructive
    /// action inside. Its buttons are not exposed as separate accessibility
    /// elements, so tap the middle of the bubble.
    static func tapPopoverDestructive(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        sleep(0.9)
    }

    /// Dismisses a popover confirmation by tapping outside it.
    static func dismissPopover(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        sleep(0.9)
    }
}
