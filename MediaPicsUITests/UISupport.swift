import XCTest
import UIKit

/// Queries and gestures that stay safe when a control moves or is missing:
/// they record an issue instead of throwing an XCTest interaction failure.
struct UI {
    static var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    static func sleep(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// A file-name-safe form of a label, for screenshot names.
    static func slug(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let allowed = CharacterSet.alphanumerics
        var out = ""
        var lastDash = false
        for scalar in folded.unicodeScalars {
            if allowed.contains(scalar) {
                out.unicodeScalars.append(scalar)
                lastDash = false
            } else if !lastDash && !out.isEmpty {
                out.append("-")
                lastDash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out.isEmpty ? "item" : out
    }

    /// Launches the app. Most shards pass `-mediapics.plainGlass`: the opaque surface keeps
    /// busy CI simulators responsive. The tour keeps real Liquid Glass for the hero PNGs.
    static func launch(_ arguments: [String] = [], plainGlass: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (plainGlass ? ["-mediapics.plainGlass"] : []) + arguments
        app.launch()
        return app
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

    static func dragUp(_ app: XCUIApplication, fraction: CGFloat = 0.5) {
        dismissKeyboard(app)
        let height = max(1, app.frame.height)
        let keyboard = app.keyboards.firstMatch
        var bottom: CGFloat = 0.84
        if keyboard.exists && keyboard.frame.height > 40 {
            bottom = min(0.84, max(0.30, (keyboard.frame.minY - 120) / height))
        }
        let startY = bottom
        let endY = max(0.16, startY - fraction * 0.85)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
        sleep(0.25)
    }

    static func dragDown(_ app: XCUIApplication, fraction: CGFloat = 0.6, from startFraction: CGFloat = 0.22) {
        dismissKeyboard(app)
        let startY: CGFloat = startFraction
        let endY = min(0.92, startY + fraction * 0.9)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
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

    static func alertText(_ alert: XCUIElement) -> String {
        alert.staticTexts.allElementsBoundByIndex.map { $0.label }.joined(separator: " | ")
    }

    static func hittableButton(_ app: XCUIApplication, labels: [String]) -> XCUIElement? {
        for label in labels {
            let matches = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).allElementsBoundByIndex
            if let hit = matches.first(where: { $0.exists && $0.isHittable }) { return hit }
        }
        return nil
    }

    /// Scrolls the current screen until a button with one of the labels is hittable.
    static func scrollToButton(_ app: XCUIApplication, labels: [String], maxSteps: Int = 12) -> XCUIElement? {
        let height = max(1, app.frame.height)
        for _ in 0..<maxSteps {
            for label in labels {
                let match = app.buttons.matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
                if !match.exists { continue }
                let frame = match.frame
                if match.isHittable { return match }
                let midY = frame.midY
                if midY > height * 0.80 {
                    dragUp(app, fraction: 0.30)
                } else if midY < height * 0.18 {
                    dragDown(app, fraction: 0.30)
                } else {
                    sleep(0.5)
                    if match.isHittable { return match }
                    if midY > height * 0.62 { dragUp(app, fraction: 0.12) } else { dragDown(app, fraction: 0.12) }
                }
            }
        }
        return hittableButton(app, labels: labels)
    }
}
