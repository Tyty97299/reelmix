import XCTest

/// Shared layout tour for the small, large and big-text shards. It visits every screen,
/// every control state and every sheet on the chosen simulator size.
class LayoutUITestCase: MediaPicsUITestCase {
    func runLayoutTour(shard: String, label: String) {
        let app = openGallery(shard: shard)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("\(label)-gallery-top", app: app)
        for step in 1...6 {
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("\(label)-gallery-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        // The prompt box, keyboard and every control state.
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)
        ev.shot("\(label)-prompt-typed", app: app)
        let field = app.textFields["mediapics.prompt"].firstMatch
        if field.exists && field.isHittable {
            UI.focusForTyping(app, field)
            UI.sleep(0.6)
            ev.shot("\(label)-prompt-keyboard", app: app)
            UI.dismissKeyboard(app)
            UI.sleep(0.4)
        }
        for chip in ["30 photos", "40 photos", "50 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.4)
                ev.shot("\(label)-quantity-\(UI.slug(chip))", app: app)
            } else {
                ev.issue("\(label): quantity chip \(chip) not found")
            }
        }
        for chip in ["Portrait", "Landscape", "Square", "Any"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.4)
                ev.shot("\(label)-orientation-\(UI.slug(chip))", app: app)
            } else {
                ev.issue("\(label): orientation chip \(chip) not found")
            }
        }
        UI.dragUp(app, fraction: 0.38)
        UI.sleep(0.35)
        ev.shot("\(label)-prompt-controls-bottom", app: app)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        // A second prompt with a different count and a place shows the parsed line changing.
        UI.setPrompt(app, "40 beach photos from summer 2026")
        UI.sleep(0.6)
        ev.shot("\(label)-prompt-second", app: app)
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)

        // The tagging sheet and its scrolled content.
        if UI.tapAny(app, "View tagging", timeout: 3) || UI.tap(app, "View tagging", timeout: 2) {
            UI.sleep(1.4)
            ev.shot("\(label)-tagging-sheet-top", app: app)
            for step in 1...4 {
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.35)
                ev.shot("\(label)-tagging-sheet-scroll-\(step)", app: app)
            }
            UI.closeSheet(app)
            UI.sleep(0.9)
        } else if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            if let hit = UI.scrollToButton(app, labels: ["Open tagging", "View tagging"]) {
                hit.tap()
                UI.sleep(1.4)
                ev.shot("\(label)-tagging-sheet-top", app: app)
                for step in 1...2 {
                    UI.dragUp(app, fraction: 0.42)
                    UI.sleep(0.35)
                    ev.shot("\(label)-tagging-sheet-scroll-\(step)", app: app)
                }
                UI.closeSheet(app)
                UI.sleep(0.9)
            }
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
        }

        // Make an album and tour the grid, viewer, rename, remix and delete sheets.
        UI.toTop(app, passes: 5)
        if makeAlbum(app, prompt: "make an album of 30-50 pictures of my 2026 year", label: label) {
            ev.shot("\(label)-album-header", app: app)
            for step in 1...8 {
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.35)
                ev.shot("\(label)-album-grid-scroll-\(step)", app: app)
            }
            UI.toTop(app, passes: 5)
            if openPhoto(app, number: 1, label: label) {
                ev.shot("\(label)-viewer-photo-1", app: app)
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("\(label)-viewer-photo-2", app: app)
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("\(label)-viewer-photo-3", app: app)
                for step in 4...7 {
                    app.swipeLeft()
                    UI.sleep(0.7)
                    ev.shot("\(label)-viewer-photo-\(step)", app: app)
                }
                closeViewer(app, label: label)
            }
            UI.toTop(app, passes: 5)
            _ = renameAlbum(app, to: "Layout Album", label: label)
            _ = remixAlbum(app, prompt: "40 photos in landscape", label: label)
            UI.toTop(app, passes: 5)
            UI.sleep(0.5)
            ev.shot("\(label)-album-after-remix-top", app: app)
            _ = deleteAlbum(app, label: label)
        }
        UI.toTop(app, passes: 5)
        UI.sleep(0.5)
        ev.shot("\(label)-gallery-after-album", app: app)

        // Settings.
        guard UI.tab(app, "Settings") else {
            ev.issue("\(label): Settings tab not found")
            ev.finish()
            return
        }
        UI.sleep(0.9)
        UI.toTop(app, passes: 5)
        ev.shot("\(label)-settings-top", app: app)
        for step in 1...8 {
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("\(label)-settings-scroll-\(step)", app: app)
        }
        // Photo tags browser and one detail screen.
        if let hit = UI.scrollToButton(app, labels: ["Photo tags"]) {
            hit.tap()
            UI.sleep(1.2)
            ev.shot("\(label)-photo-tags-top", app: app)
            for step in 1...3 {
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("\(label)-photo-tags-scroll-\(step)", app: app)
            }
            let row = app.buttons.matching(identifier: "tagRow").firstMatch
            if row.waitForExistence(timeout: 6) {
                if !row.isHittable { _ = UI.scrollIntoView(app, row) }
                if row.isHittable {
                    row.tap()
                    UI.sleep(1.2)
                    ev.shot("\(label)-tag-detail-top", app: app)
                    for step in 1...6 {
                        UI.dragUp(app, fraction: 0.42)
                        UI.sleep(0.35)
                        ev.shot("\(label)-tag-detail-scroll-\(step)", app: app)
                    }
                    UI.closeSheet(app)
                    UI.sleep(0.8)
                }
            }
            UI.closeSheet(app)
            UI.sleep(0.8)
        }
        // Rebuild confirmation, then cancel.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if let hit = UI.scrollToButton(app, labels: ["Rebuild index"]) {
            hit.tap()
            UI.sleep(1.0)
            ev.shot("\(label)-rebuild-confirm", app: app)
            UI.dismissPopover(app)
            if app.buttons["Cancel"].firstMatch.exists && app.buttons["Cancel"].firstMatch.isHittable {
                app.buttons["Cancel"].firstMatch.tap()
            }
            UI.sleep(0.9)
            ev.shot("\(label)-rebuild-cancelled", app: app)
        }
        _ = UI.tab(app, "Albums")
        UI.sleep(0.8)
        ev.shot("\(label)-final-gallery", app: app)
        ev.finish()
    }
}
