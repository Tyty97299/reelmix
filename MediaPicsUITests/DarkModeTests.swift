import XCTest

/// Dark mode shard: the same screens and controls on a dark simulator appearance.
final class DarkModeTests: MediaPicsUITestCase {
    func testDarkTour() {
        let app = openGallery(shard: "dark")
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("dark-gallery-top", app: app)
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.35)
        ev.shot("dark-gallery-scrolled", app: app)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        // Prompt states.
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)
        ev.shot("dark-prompt-year", app: app)
        let field = app.textFields["mediapics.prompt"].firstMatch
        if field.exists {
            UI.focusForTyping(app, field)
            UI.sleep(0.5)
            ev.shot("dark-prompt-keyboard", app: app)
            UI.dismissKeyboard(app)
            UI.sleep(0.4)
        }
        for chip in ["40 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) { UI.sleep(0.4); ev.shot("dark-quantity-\(UI.slug(chip))", app: app) }
        }
        for chip in ["Portrait", "Landscape", "Square", "Any"] {
            if UI.tapChip(app, chip) { UI.sleep(0.4); ev.shot("dark-orientation-\(UI.slug(chip))", app: app) }
        }
        UI.setPrompt(app, "30 beach photos from summer 2026")
        UI.sleep(0.5)
        ev.shot("dark-prompt-beach", app: app)
        UI.setPrompt(app, "30 photos of my 2026 year")
        UI.sleep(0.5)

        // Build an album and tour the grid, viewer, rename, remix and delete sheets.
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        if build.exists && build.isHittable && build.isEnabled { build.tap() }
        if app.buttons["Close album"].firstMatch.waitForExistence(timeout: 180) {
            UI.sleep(1.5)
            ev.shot("dark-album-open", app: app)
            for step in 1...4 {
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("dark-album-grid-scroll-\(step)", app: app)
            }
            UI.toTop(app, passes: 4)
            if openPhoto(app, number: 1, label: "dark") {
                ev.shot("dark-viewer-first", app: app)
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("dark-viewer-second", app: app)
                for step in 3...5 {
                    app.swipeLeft()
                    UI.sleep(0.7)
                    ev.shot("dark-viewer-\(step)", app: app)
                }
                closeViewer(app, label: "dark")
            }
            UI.toTop(app, passes: 4)
            if UI.tapAny(app, "Rename", timeout: 4) {
                UI.sleep(0.9)
                ev.shot("dark-rename-sheet", app: app)
                UI.closeSheet(app)
                UI.sleep(0.9)
            }
            if UI.tapAny(app, "Remix", timeout: 4) {
                UI.sleep(0.9)
                ev.shot("dark-remix-sheet", app: app)
                UI.dragUp(app, fraction: 0.4)
                UI.sleep(0.4)
                ev.shot("dark-remix-sheet-scrolled", app: app)
                UI.closeSheet(app)
                UI.sleep(0.9)
            }
            UI.toTop(app, passes: 4)
            if UI.tapAny(app, "Delete", timeout: 3) {
                UI.sleep(0.9)
                ev.shot("dark-delete-confirm", app: app)
                UI.dismissPopover(app)
                if app.buttons["Cancel"].firstMatch.exists && app.buttons["Cancel"].firstMatch.isHittable {
                    app.buttons["Cancel"].firstMatch.tap()
                }
                UI.sleep(0.9)
                ev.shot("dark-delete-cancelled", app: app)
            }
            closeAlbum(app, label: "dark")
        } else {
            ev.shot("dark-album-not-opened", app: app)
            ev.issue("dark: the album did not open")
        }

        // Tagging sheet.
        if UI.tapAny(app, "View tagging", timeout: 3) || UI.tap(app, "View tagging", timeout: 2) {
            UI.sleep(1.4)
            ev.shot("dark-tagging-sheet-top", app: app)
            for step in 1...3 {
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("dark-tagging-sheet-scroll-\(step)", app: app)
            }
            UI.closeSheet(app)
            UI.sleep(0.8)
        } else if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            if let hit = UI.scrollToButton(app, labels: ["Open tagging", "View tagging"]) {
                hit.tap()
                UI.sleep(1.4)
                ev.shot("dark-tagging-sheet-top", app: app)
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("dark-tagging-sheet-scrolled", app: app)
                UI.closeSheet(app)
                UI.sleep(0.8)
            }
        }

        // Settings sections and the appearance chips.
        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            UI.toTop(app, passes: 5)
            UI.sleep(0.4)
            ev.shot("dark-settings-top", app: app)
            for step in 1...6 {
                UI.dragUp(app, fraction: 0.40)
                UI.sleep(0.35)
                ev.shot("dark-settings-scroll-\(step)", app: app)
            }
            UI.toTop(app, passes: 5)
            UI.sleep(0.4)
            if UI.tapChip(app, "Light") {
                UI.sleep(0.8)
                ev.shot("dark-appearance-light", app: app)
                if UI.tab(app, "Albums") {
                    UI.sleep(0.8)
                    ev.shot("dark-light-gallery", app: app)
                }
                _ = UI.tab(app, "Settings")
                UI.sleep(0.7)
                UI.toTop(app, passes: 4)
                if UI.tapChip(app, "Dark") {
                    UI.sleep(0.8)
                    ev.shot("dark-appearance-dark", app: app)
                }
                if UI.tapChip(app, "System") {
                    UI.sleep(0.8)
                    ev.shot("dark-appearance-system", app: app)
                }
            }
            // Photo tags in dark mode.
            if let hit = UI.scrollToButton(app, labels: ["Photo tags"]) {
                hit.tap()
                UI.sleep(1.2)
                ev.shot("dark-photo-tags-top", app: app)
                for step in 1...3 {
                    UI.dragUp(app, fraction: 0.45)
                    UI.sleep(0.4)
                    ev.shot("dark-photo-tags-scroll-\(step)", app: app)
                }
                let row = app.buttons.matching(identifier: "tagRow").firstMatch
                if row.waitForExistence(timeout: 6) {
                    if !row.isHittable { _ = UI.scrollIntoView(app, row) }
                    if row.isHittable {
                        row.tap()
                        UI.sleep(1.2)
                        ev.shot("dark-tag-detail", app: app)
                        for step in 1...3 {
                            UI.dragUp(app, fraction: 0.45)
                            UI.sleep(0.4)
                            ev.shot("dark-tag-detail-scroll-\(step)", app: app)
                        }
                        UI.closeSheet(app)
                        UI.sleep(0.8)
                    }
                }
                UI.closeSheet(app)
                UI.sleep(0.8)
            }
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
            ev.shot("dark-final-gallery", app: app)
        }
        ev.finish()
    }
}
