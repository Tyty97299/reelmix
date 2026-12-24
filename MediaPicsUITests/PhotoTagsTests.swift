import XCTest

/// Photo index shard: the Photo tags browser, search, one photo detail screen,
/// re-indexing one photo, the rebuild prompt and the tagging sheet.
final class PhotoTagsTests: MediaPicsUITestCase {
    func testPhotoTagsBrowserAndDetail() {
        let app = openGallery(shard: "tags")
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("tags-gallery-top", app: app)

        guard UI.tab(app, "Settings") else {
            ev.issue("tags: Settings tab not found")
            ev.finish()
            return
        }
        UI.sleep(1.0)
        UI.toTop(app, passes: 5)
        ev.shot("tags-settings-top", app: app)

        // The tagging sheet from Settings.
        if let hit = UI.scrollToButton(app, labels: ["Open tagging", "View tagging"]) {
            hit.tap()
            UI.sleep(1.4)
            ev.shot("tags-tagging-sheet-top", app: app)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("tags-tagging-sheet-scroll-1", app: app)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("tags-tagging-sheet-scroll-2", app: app)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("tags-tagging-sheet-scroll-3", app: app)
            UI.closeSheet(app)
            UI.sleep(0.9)
        } else {
            ev.issue("tags: tagging sheet button not found in Settings")
        }

        // Open Photo tags and browse the index.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        guard let openTags = UI.scrollToButton(app, labels: ["Photo tags"]) else {
            ev.shot("tags-photo-tags-missing", app: app)
            ev.issue("tags: Photo tags button not found")
            ev.finish()
            return
        }
        openTags.tap()
        UI.sleep(1.3)
        ev.shot("tags-browser-top", app: app)
        for step in 1...5 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("tags-browser-scroll-\(step)", app: app)
        }
        // Close the browser sheet and open a fresh one from Settings, so the search
        // field sits at the top without a downward drag inside the sheet (that drag
        // closes the sheet and makes the field un-hittable).
        UI.closeSheet(app)
        UI.sleep(1.0)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if let reopen = UI.scrollToButton(app, labels: ["Photo tags"]) {
            reopen.tap()
            UI.sleep(1.3)
        }
        ev.shot("tags-browser-fresh-top", app: app)

        // Search with real words from the index, then a word that matches nothing.
        let search = app.textFields["Search tags"].firstMatch
        if search.waitForExistence(timeout: 6) {
            if !search.isHittable { _ = UI.scrollIntoView(app, search) }
            if search.isHittable && UI.focusForTyping(app, search) {
                search.typeText("beach")
                UI.sleep(0.8)
                ev.shot("tags-search-beach-keyboard", app: app)
                UI.dismissKeyboard(app)
                UI.sleep(0.6)
                ev.shot("tags-search-beach", app: app)
                // Clear and search again with a word that matches nothing.
                if let current = search.value as? String, !current.isEmpty {
                    search.tap()
                    if UI.focusForTyping(app, search) {
                        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
                        search.typeText("zzzz")
                        UI.sleep(0.8)
                        UI.dismissKeyboard(app)
                        UI.sleep(0.5)
                        ev.shot("tags-search-none", app: app)
                    }
                }
                // Clear the search field and show the whole list again.
                let clearText = search.value as? String ?? ""
                if !clearText.isEmpty {
                    search.tap()
                    if UI.focusForTyping(app, search) {
                        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: clearText.count + 2))
                        UI.dismissKeyboard(app)
                        UI.sleep(0.5)
                    }
                }
                ev.shot("tags-search-cleared", app: app)
            } else {
                ev.issue("tags: search field could not be focused")
            }
        } else {
            ev.issue("tags: search field not found")
        }

        // Search left the list scrolled down with the keyboard up, so the first row can
        // sit under the header. Close the sheet, reopen it and take the top row.
        UI.closeSheet(app)
        UI.sleep(1.0)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if let reopenForDetail = UI.scrollToButton(app, labels: ["Photo tags"]) {
            reopenForDetail.tap()
            UI.sleep(1.3)
        }
        ev.shot("tags-browser-detail-list", app: app)

        // Open the first photo detail and re-index it.
        let row = app.buttons.matching(identifier: "tagRow").firstMatch
        if row.waitForExistence(timeout: 8) {
            if !row.isHittable { _ = UI.scrollIntoView(app, row) }
            if row.isHittable {
                row.tap()
                UI.sleep(1.3)
                ev.shot("tags-detail-top", app: app)
                for step in 1...6 {
                    UI.dragUp(app, fraction: 0.42)
                    UI.sleep(0.35)
                    ev.shot("tags-detail-scroll-\(step)", app: app)
                }
                // Re-index the photo and watch the button state.
                if let reindex = UI.scrollToButton(app, labels: ["Re-index this photo", "Re-indexing..."]) {
                    ev.shot("tags-detail-reindex-button", app: app)
                    if reindex.isEnabled {
                        reindex.tap()
                        UI.sleep(1.0)
                        ev.shot("tags-detail-reindexing", app: app)
                        let deadline = Date().addingTimeInterval(60)
                        while Date() < deadline {
                            let button = app.buttons["Re-index this photo"].firstMatch
                            if button.exists && button.isEnabled { break }
                            UI.sleep(0.8)
                        }
                        ev.shot("tags-detail-reindexed", app: app)
                    }
                } else {
                    ev.shot("tags-detail-no-reindex", app: app)
                    ev.issue("tags: Re-index this photo button not found")
                }
                UI.closeSheet(app)
                UI.sleep(1.0)
                // Close the Photo tags browser sheet too, back to Settings. The keyboard can
                // come back after the detail closes, so repeat until the search field is gone.
                for _ in 0..<4 {
                    if app.textFields["Search tags"].firstMatch.exists {
                        UI.closeSheet(app)
                        UI.sleep(0.9)
                    } else {
                        break
                    }
                }
            } else {
                ev.issue("tags: the first tag row was not hittable")
            }
        } else {
            ev.issue("tags: no tag row found in the browser")
        }

        // Back in Settings: the rebuild confirmation and its cancel path.
        if UI.hittableButton(app, labels: ["Rebuild index"]) == nil {
            _ = UI.tab(app, "Settings")
            UI.sleep(0.8)
        }
        ev.shot("tags-after-detail", app: app)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if let hit = UI.scrollToButton(app, labels: ["Rebuild index"]) {
            hit.tap()
            UI.sleep(1.0)
            ev.shot("tags-rebuild-confirm", app: app)
            UI.dismissPopover(app)
            if app.buttons["Cancel"].firstMatch.exists && app.buttons["Cancel"].firstMatch.isHittable {
                app.buttons["Cancel"].firstMatch.tap()
            }
            UI.sleep(0.9)
            ev.shot("tags-rebuild-cancelled", app: app)
        } else {
            ev.issue("tags: Rebuild index button not found")
        }

        // Appearance chips from Settings.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        for chip in ["Dark", "Light", "System"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.6)
                ev.shot("tags-appearance-\(UI.slug(chip))", app: app)
            }
        }
        _ = UI.tab(app, "Albums")
        UI.sleep(0.9)
        ev.shot("tags-final-gallery", app: app)
        ev.finish()
    }
}
