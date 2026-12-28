import XCTest

/// Shared steps for the Media Pics UI shards: open the gallery, make an album, rename,
/// remix and delete it. Every step records a screenshot and logs an issue instead of
/// stopping the shard, so one missing control does not hide the rest of the screen.
class MediaPicsUITestCase: XCTestCase {
    let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    /// Launches the app, answers the photo permission alert and waits for every photo to be tagged.
    func openGallery(shard: String, arguments: [String] = [], plainGlass: Bool = true, waitReady: Bool = true, timeout: TimeInterval = 480) -> XCUIApplication {
        ev.begin(shard)
        let app = UI.launch(arguments, plainGlass: plainGlass)
        // Let the simulator settle before the first permission tap: a loaded CI runner can
        // stall a tap that lands during app launch. The first-run shot is taken afterwards
        // so a screenshot query cannot add load to the launch window.
        UI.sleep(3.5)
        UI.ensureAuthorized(app)
        ev.shot("\(shard)-first-run", app: app)
        if waitReady {
            let ready = UI.waitForTaggingReady(app, timeout: timeout)
            UI.sleep(1.0)
            if !ready {
                ev.shot("\(shard)-tagging-not-ready", app: app)
                ev.issue("\(shard): tagging did not finish within \(Int(timeout)) s")
            }
        }
        ev.shot("\(shard)-gallery-ready", app: app)
        return app
    }

    /// Types a prompt and taps the gated AI album button. Returns true when the album opened.
    @discardableResult
    func makeAlbum(_ app: XCUIApplication, prompt: String, label: String, identifier: String = "mediapics.prompt") -> Bool {
        UI.setPrompt(app, prompt, identifier: identifier)
        UI.sleep(0.5)
        ev.shot("\(label)-prompt-typed", app: app)
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        guard build.exists else {
            ev.issue("\(label): AI album button not found")
            return false
        }
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        guard build.exists && build.isHittable && build.isEnabled else {
            ev.shot("\(label)-ai-album-disabled", app: app)
            ev.issue("\(label): AI album button was not enabled")
            return false
        }
        ev.shot("\(label)-before-ai-album", app: app)
        build.tap()
        let close = app.buttons["Close album"].firstMatch
        if close.waitForExistence(timeout: 180) {
            UI.sleep(1.4)
            ev.shot("\(label)-album-opened", app: app)
            return true
        }
        ev.shot("\(label)-album-not-opened", app: app)
        ev.issue("\(label): AI album did not open the album")
        return false
    }

    func closeAlbum(_ app: XCUIApplication, label: String) {
        let close = app.buttons["Close album"].firstMatch
        if close.exists && close.isHittable {
            close.tap()
        } else if let hit = UI.scrollToButton(app, labels: ["Close album"]) {
            hit.tap()
        } else {
            UI.dragDown(app, fraction: 0.75)
        }
        UI.sleep(1.0)
        ev.shot("\(label)-after-close-album", app: app)
    }

    /// Waits for the album grid to be on screen before any tile is queried.
    @discardableResult
    func waitForAlbumGrid(_ app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
        let firstTile = app.buttons["mediapics.albumPhoto.1"].firstMatch
        if firstTile.waitForExistence(timeout: timeout) { return true }
        let gridTitle = app.staticTexts["Date and place order"].firstMatch
        return gridTitle.waitForExistence(timeout: 5)
    }

    /// Waits until the gallery reads the same album count on two checks in a row.
    /// The gallery reloads from the store after an album closes, so a fixed sleep is
    /// never enough on a slow simulator.
    @discardableResult
    func waitForAlbumCount(_ app: XCUIApplication, _ expected: Int, timeout: TimeInterval = 18) -> Bool {
        let element = app.descendants(matching: .any)["mediapics.albumCount"].firstMatch
        let target = "\(expected) albums"
        let targetLive = "\(expected) live albums"
        let deadline = Date().addingTimeInterval(timeout)
        var stable = 0
        while Date() < deadline {
            if element.exists {
                let value = (element.value as? String) ?? ""
                let label = element.label
                let matches = value.contains(target) || value.contains(targetLive) || label.contains(targetLive) || label.contains(target)
                if matches {
                    stable += 1
                    if stable >= 2 { return true }
                } else {
                    stable = 0
                }
            } else {
                stable = 0
            }
            UI.sleep(0.25)
        }
        return false
    }

    /// Opens a photo tile by its accessibility identifier, never by screen position.
    @discardableResult
    func openPhoto(_ app: XCUIApplication, number: Int, label: String) -> Bool {
        _ = waitForAlbumGrid(app)
        let button = app.buttons["mediapics.albumPhoto.\(number)"].firstMatch
        guard button.waitForExistence(timeout: 10) else {
            ev.shot("\(label)-photo-\(number)-missing", app: app)
            ev.issue("\(label): photo tile \(number) not found by accessibility identifier")
            return false
        }
        if !button.isHittable { _ = UI.scrollIntoView(app, button) }
        if button.exists && button.isHittable {
            button.tap()
        } else {
            _ = UI.tapInView(app, button)
        }
        let close = app.buttons["Close viewer"].firstMatch
        if close.waitForExistence(timeout: 20) {
            UI.sleep(1.2)
            ev.shot("\(label)-viewer-open", app: app)
            return true
        }
        ev.shot("\(label)-viewer-not-open", app: app)
        ev.issue("\(label): the full-screen viewer did not open")
        return false
    }

    /// Closes the full-screen viewer with its Close button. No swipe fallback.
    func closeViewer(_ app: XCUIApplication, label: String) {
        let close = app.buttons["Close viewer"].firstMatch
        if !close.waitForExistence(timeout: 10) {
            ev.shot("\(label)-viewer-close-missing", app: app)
            ev.issue("\(label): the viewer Close button was not found")
            return
        }
        if !close.isHittable { _ = UI.scrollIntoView(app, close) }
        if close.exists && close.isHittable {
            close.tap()
            UI.sleep(0.9)
        } else {
            ev.shot("\(label)-viewer-close-not-hittable", app: app)
            ev.issue("\(label): the viewer Close button was not tappable")
        }
        ev.shot("\(label)-viewer-closed", app: app)
    }

    /// Opens the rename sheet, types a new name and saves it.
    @discardableResult
    func renameAlbum(_ app: XCUIApplication, to name: String, label: String) -> Bool {
        guard UI.tapAny(app, "Rename", timeout: 4) || UI.tap(app, "Rename", timeout: 3) else {
            ev.issue("\(label): Rename button not found")
            return false
        }
        let field = app.textFields["mediapics.renameField"].firstMatch
        guard field.waitForExistence(timeout: 10) else {
            ev.shot("\(label)-rename-sheet-missing", app: app)
            ev.issue("\(label): rename field not found")
            return false
        }
        UI.sleep(0.7)
        ev.shot("\(label)-rename-sheet", app: app)
        UI.replaceText(app, identifier: "mediapics.renameField", text: name)
        ev.shot("\(label)-rename-typed", app: app)
        let save = app.buttons["Save name"].firstMatch
        if !save.isHittable { _ = UI.scrollIntoView(app, save) }
        guard save.exists && save.isHittable else {
            ev.issue("\(label): Save name button not found")
            return false
        }
        save.tap()
        UI.sleep(1.2)
        let renamed = UI.waitLabelContains(app, name, timeout: 6)
        if renamed {
            ev.shot("\(label)-renamed", app: app)
        } else {
            ev.shot("\(label)-rename-failed", app: app)
            ev.issue("\(label): the new album name '\(name)' did not show")
        }
        return renamed
    }

    /// Opens the remix sheet, writes a new prompt and taps Remix album.
    @discardableResult
    func remixAlbum(_ app: XCUIApplication, prompt: String, label: String) -> Bool {
        guard UI.tapAny(app, "Remix", timeout: 4) || UI.tap(app, "Remix", timeout: 3) else {
            ev.issue("\(label): Remix button not found")
            return false
        }
        let field = app.textFields["mediapics.remixPrompt"].firstMatch
        guard field.waitForExistence(timeout: 10) else {
            ev.shot("\(label)-remix-sheet-missing", app: app)
            ev.issue("\(label): remix prompt field not found")
            return false
        }
        UI.sleep(0.8)
        ev.shot("\(label)-remix-sheet", app: app)
        UI.replaceText(app, identifier: "mediapics.remixPrompt", text: prompt)
        ev.shot("\(label)-remix-typed", app: app)
        let remix = app.buttons["Remix album"].firstMatch
        if !remix.isHittable { _ = UI.scrollIntoView(app, remix) }
        guard remix.exists && remix.isHittable && remix.isEnabled else {
            ev.issue("\(label): Remix album button not found or disabled")
            return false
        }
        remix.tap()
        let sheetGone = UI.waitGone(app, "Remix album", timeout: 25)
        UI.sleep(1.2)
        ev.shot("\(label)-after-remix", app: app)
        if !sheetGone {
            ev.issue("\(label): the remix sheet did not close")
        }
        return sheetGone
    }

    /// Deletes the open album through the confirmation dialog.
    @discardableResult
    func deleteAlbum(_ app: XCUIApplication, label: String) -> Bool {
        guard UI.tapAny(app, "Delete", timeout: 4) || UI.tap(app, "Delete", timeout: 3) else {
            ev.issue("\(label): Delete button not found")
            return false
        }
        UI.sleep(0.9)
        ev.shot("\(label)-delete-confirm", app: app)
        if let button = app.buttons["Delete album"].firstMatch as XCUIElement?, button.exists && button.isHittable {
            button.tap()
        } else {
            UI.tapPopoverDestructive(app)
        }
        UI.sleep(1.4)
        let back = UI.waitGone(app, "Close album", timeout: 8)
        ev.shot("\(label)-after-delete", app: app)
        if !back {
            ev.shot("\(label)-delete-still-open", app: app)
            ev.issue("\(label): the album did not close after Delete")
        }
        return back
    }

    /// Changes the appearance chip in Settings and returns to the gallery.
    func setAppearanceChip(_ app: XCUIApplication, _ title: String, label: String) {
        if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            if !UI.tapChip(app, title) {
                ev.issue("\(label): appearance chip \(title) not found")
            }
            UI.sleep(0.6)
            ev.shot("\(label)-appearance-\(UI.slug(title))", app: app)
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
        }
    }

    /// Scrolls the gallery and takes shots at each step.
    func galleryScrollShots(_ app: XCUIApplication, label: String, steps: Int = 3) {
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("\(label)-gallery-top", app: app)
        for step in 1...steps {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("\(label)-gallery-scroll-\(step)", app: app)
        }
    }

    /// A short tour of the Settings tab with shots at each section.
    func settingsShots(_ app: XCUIApplication, label: String) {
        guard UI.tab(app, "Settings") else {
            ev.issue("\(label): Settings tab not found")
            return
        }
        UI.sleep(1.0)
        ev.shot("\(label)-settings-top", app: app)
        for step in 1...6 {
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("\(label)-settings-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 5)
        _ = UI.tab(app, "Albums")
        UI.sleep(0.8)
    }
}

extension UI {
    /// Replaces the text in a field: deletes what is there, then types the new text.
    static func replaceText(_ app: XCUIApplication, identifier: String, text: String) {
        let field = input(app, identifier: identifier)
        if !field.waitForExistence(timeout: 5) {
            Evidence.shared.issue("Text field \(identifier) was not found")
            return
        }
        if !field.isHittable { reveal(app, field) }
        guard field.exists && field.isHittable else {
            Evidence.shared.issue("Text field \(identifier) was not hittable")
            return
        }
        guard focusForTyping(app, field) else {
            Evidence.shared.issue("Keyboard did not appear for \(identifier)")
            return
        }
        if let current = field.value as? String, !current.isEmpty {
            let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2)
            field.typeText(deletes)
        }
        field.typeText(text)
        sleep(0.3)
        dismissKeyboard(app)
    }
}
