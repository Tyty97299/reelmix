import XCTest
import UIKit

/// Queries and gestures that stay safe when a control moves or is missing:
/// they record an issue instead of throwing an XCTest interaction failure.
struct UI {
    static var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    static var settingsApp: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.Preferences") }

    static func sleep(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    static func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    static func slug(_ text: String) -> String {
        var out = ""
        var lastDash = false
        for character in text.lowercased() {
            if character.isLetter || character.isNumber {
                out.append(character)
                lastDash = false
            } else if !lastDash {
                out.append("-")
                lastDash = true
            }
        }
        while out.hasPrefix("-") { out.removeFirst() }
        while out.hasSuffix("-") { out.removeLast() }
        return out
    }

    static func existsLabel(_ app: XCUIApplication, _ label: String) -> Bool {
        if app.staticTexts[label].exists { return true }
        return app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch.exists
    }

    static func waitLabel(_ app: XCUIApplication, _ label: String, timeout: TimeInterval) -> Bool {
        if app.staticTexts[label].waitForExistence(timeout: timeout) { return true }
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
        return element.waitForExistence(timeout: 1.0)
    }

    static func waitLabelContains(_ app: XCUIApplication, _ text: String, timeout: TimeInterval) -> Bool {
        let element = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        if element.waitForExistence(timeout: timeout) { return true }
        let any = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        return any.waitForExistence(timeout: 1.0)
    }

    static func waitGone(_ app: XCUIApplication, _ label: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !existsLabel(app, label) { return true }
            sleep(0.3)
        }
        return !existsLabel(app, label)
    }

    // MARK: - Scrolling

    static func mainScroll(_ app: XCUIApplication) -> XCUIElement {
        let all = app.scrollViews.allElementsBoundByIndex.filter { $0.exists && $0.frame.height > 120 }
        if let tallest = all.max(by: { $0.frame.height < $1.frame.height }) { return tallest }
        return app.scrollViews.firstMatch
    }

    /// Height of the visible area above the software keyboard (full height when no keyboard is up).
    static func keyboardTop(_ app: XCUIApplication) -> CGFloat {
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && keyboard.frame.height > 40 {
            return keyboard.frame.minY
        }
        return app.frame.height
    }

    static func dragUp(_ app: XCUIApplication, fraction: CGFloat = 0.5) {
        dismissKeyboard(app)
        let scroll = mainScroll(app)
        if scroll.exists && scroll.frame.height > 120 {
            let frame = scroll.frame
            let area = max(120, min(frame.maxY, keyboardTop(app) - 16) - frame.minY)
            let startY = frame.minY + area * 0.82
            let endY = frame.minY + area * max(0.06, 0.82 - fraction * 0.9)
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (startY - frame.minY) / frame.height))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (endY - frame.minY) / frame.height))
            start.press(forDuration: 0.05, thenDragTo: end)
        } else {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: max(0.12, 0.75 - fraction)))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        sleep(0.2)
    }

    static func dragDown(_ app: XCUIApplication, fraction: CGFloat = 0.6) {
        dismissKeyboard(app)
        let scroll = mainScroll(app)
        if scroll.exists && scroll.frame.height > 120 {
            let frame = scroll.frame
            let area = max(120, min(frame.maxY, keyboardTop(app) - 16) - frame.minY)
            let startOffset = min(area * 0.22, area - 20)
            let endOffset = min(area - 24, startOffset + fraction * 0.9 * area)
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startOffset / frame.height))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endOffset / frame.height))
            start.press(forDuration: 0.05, thenDragTo: end)
        } else {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: min(0.9, 0.3 + fraction)))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        sleep(0.25)
    }

    static func toTop(_ app: XCUIApplication, passes: Int = 6) {
        for _ in 0..<passes { dragDown(app, fraction: 0.55) }
    }

    static func dragLeft(_ app: XCUIApplication, atY y: CGFloat, fraction: CGFloat = 0.6) {
        let dy = min(max(y / max(1, app.frame.height), 0.08), 0.92)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: dy))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: max(0.08, 0.88 - fraction), dy: dy))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.25)
    }

    static func dragRight(_ app: XCUIApplication, atY y: CGFloat, fraction: CGFloat = 0.6) {
        let dy = min(max(y / max(1, app.frame.height), 0.08), 0.92)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: dy))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: min(0.92, 0.12 + fraction), dy: dy))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.25)
    }

    static func reveal(_ app: XCUIApplication, _ element: XCUIElement, maxSteps: Int = 10) {
        var steps = 0
        while element.exists && !element.isHittable && steps < maxSteps {
            let frame = element.frame
            let screen = app.frame
            if frame.width > 1 && (frame.maxX > screen.maxX + 2 || frame.minX < -2) {
                let y = min(max(frame.midY, 140), screen.height - 160)
                if frame.minX >= screen.maxX - 4 {
                    dragLeft(app, atY: y)
                } else {
                    dragRight(app, atY: y)
                }
            } else if frame.midY > screen.midY && frame.midY < screen.height + 600 {
                dragUp(app, fraction: 0.4)
            } else if frame.midY <= screen.midY && frame.maxY > 60 {
                dragDown(app, fraction: 0.4)
            } else {
                break
            }
            steps += 1
        }
    }

    // MARK: - Reading text

    static func textsContaining(_ app: XCUIApplication, _ text: String) -> [String] {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).allElementsBoundByIndex.map { $0.label }
    }

    static func editorSubtitle(_ app: XCUIApplication) -> String {
        let items = app.staticTexts.matching(NSPredicate(format: "label MATCHES '.+ · [0-9]+ shots?'")).allElementsBoundByIndex
        return items.first?.label ?? ""
    }

    static func alertText(_ alert: XCUIElement) -> String {
        alert.staticTexts.allElementsBoundByIndex.map { $0.label }.joined(separator: " | ")
    }

    static func tapAlertButton(_ app: XCUIApplication, _ label: String) -> Bool {
        let alert = app.alerts.firstMatch
        if alert.exists {
            let button = alert.buttons[label]
            if button.exists && button.isHittable {
                button.tap()
                return true
            }
        }
        return tap(app, label, timeout: 1.5, scroll: false)
    }

    static func hittableButton(_ app: XCUIApplication, labels: [String]) -> XCUIElement? {
        for label in labels {
            let matches = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).allElementsBoundByIndex
            if let hit = matches.first(where: { $0.exists && $0.isHittable }) { return hit }
        }
        return nil
    }

    /// Taps whichever scan banner action is showing on the Home screen.
    @discardableResult
    static func tapScanBanner(_ app: XCUIApplication) -> String {
        for _ in 0..<5 {
            if let hit = hittableButton(app, labels: ["Scan again", "View", "Scan now", "Continue scan"]) {
                let label = hit.label
                hit.tap()
                return label
            }
            dragDown(app, fraction: 0.4)
        }
        return ""
    }

    /// Opens the scan sheet from the Settings tab, scrolling to its button.
    @discardableResult
    static func openScanFromSettings(_ app: XCUIApplication) -> Bool {
        for _ in 0..<7 {
            if let hit = hittableButton(app, labels: ["Open scan", "View scan", "Open scan and indexing", "Open scan report"]) {
                hit.tap()
                return true
            }
            dragUp(app, fraction: 0.35)
        }
        return false
    }
}
