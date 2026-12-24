import XCTest

/// The main tour shard: every screen, every control and the whole album flow.
/// This shard keeps real Liquid Glass so the hero PNGs show the shipped look.
final class TourTests: MediaPicsUITestCase {
    func testAlbumsPromptAndAlbumTour() {
        let app = openGallery(shard: "tour", plainGlass: false)
        ev.hero("Albums")
        UI.toTop(app, passes: 3)
        UI.sleep(0.5)
        ev.shot("tour-gallery-top", app: app)
        for step in 1...2 {
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("tour-gallery-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 3)
        UI.sleep(0.4)

        // The gate card must be open and the AI album button locked without a prompt.
        if !UI.waitLabel(app, "All photos tagged", timeout: 10) {
            ev.issue("tour: the gate did not report All photos tagged")
        }
        let idleButton = app.buttons["mediapics.aiAlbum"].firstMatch
        if idleButton.exists && idleButton.isEnabled {
            ev.issue("tour: AI album was enabled with an empty prompt")
        }

        // The prompt box and its controls.
        let field = app.textFields["mediapics.prompt"].firstMatch
        if field.waitForExistence(timeout: 8) {
            UI.focusForTyping(app, field)
            UI.sleep(0.6)
            ev.shot("tour-prompt-keyboard-open", app: app)
            field.typeText("make an album of 30-50 pictures of my 2026 year")
            UI.sleep(0.8)
            ev.shot("tour-prompt-typed-keyboard", app: app)
            UI.dismissKeyboard(app)
            UI.sleep(0.5)
            ev.shot("tour-prompt-understood", app: app)
            ev.hero("Prompt")
        } else {
            ev.issue("tour: prompt field not found")
        }

        if UI.waitLabel(app, "Understood", timeout: 6) {
            ev.shot("tour-understood-visible", app: app)
        } else {
            ev.issue("tour: the Understood line did not show")
        }

        // Quantity chips.
        for chip in ["30 photos", "40 photos", "50 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.5)
                ev.shot("tour-quantity-\(UI.slug(chip))", app: app)
            } else {
                ev.issue("tour: quantity chip \(chip) not found")
            }
        }
        // Orientation chips.
        for chip in ["Portrait", "Landscape", "Square", "Any"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.5)
                ev.shot("tour-orientation-\(UI.slug(chip))", app: app)
            } else {
                ev.issue("tour: orientation chip \(chip) not found")
            }
        }

        // Typed controls win and the AI album button becomes ready.
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)
        ev.shot("tour-ready-to-build", app: app)
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        if build.exists && build.isHittable && build.isEnabled {
            build.tap()
        } else {
            ev.issue("tour: AI album button not enabled for the ready prompt")
        }
        let close = app.buttons["Close album"].firstMatch
        guard close.waitForExistence(timeout: 180) else {
            ev.shot("tour-album-not-opened", app: app)
            ev.issue("tour: the album did not open")
            ev.finish()
            return
        }
        UI.sleep(1.6)
        ev.shot("tour-album-opened", app: app)
        ev.hero("Album")

        // Scroll the album grid.
        for step in 1...3 {
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.4)
            ev.shot("tour-album-grid-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 3)

        // Open the viewer and move through the story.
        if openPhoto(app, number: 1, label: "tour") {
            ev.hero("Viewer")
            for step in 1...4 {
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("tour-viewer-swipe-\(step)", app: app)
            }
            app.swipeRight()
            UI.sleep(0.7)
            ev.shot("tour-viewer-swipe-back", app: app)
            closeViewer(app, label: "tour")
        }

        // Rename.
        _ = renameAlbum(app, to: "My 2026 Story", label: "tour")

        // Remix with a new prompt.
        _ = remixAlbum(app, prompt: "40 beach photos in landscape", label: "tour")
        if openPhoto(app, number: 1, label: "tour-remix") {
            app.swipeLeft()
            UI.sleep(0.7)
            ev.shot("tour-remixed-viewer-swipe", app: app)
            closeViewer(app, label: "tour-remix")
        }

        // Delete.
        _ = deleteAlbum(app, label: "tour")

        // The gallery is empty again.
        UI.sleep(1.0)
        ev.shot("tour-gallery-after-delete", app: app)

        // The tagging sheet.
        if UI.tapAny(app, "View tagging", timeout: 3) || UI.tap(app, "View tagging", timeout: 2) {
            UI.sleep(1.5)
            ev.shot("tour-tagging-sheet-top", app: app)
            ev.hero("Scan")
            for step in 1...3 {
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("tour-tagging-sheet-scroll-\(step)", app: app)
            }
            UI.closeSheet(app)
            UI.sleep(0.8)
        } else {
            // When tagging is complete there is no View tagging button; open it from Settings.
            if UI.tab(app, "Settings") {
                UI.sleep(0.8)
                if let hit = UI.scrollToButton(app, labels: ["Open tagging", "View tagging"]) {
                    hit.tap()
                    UI.sleep(1.4)
                    ev.shot("tour-tagging-sheet-top", app: app)
                    ev.hero("Scan")
                    UI.dragUp(app, fraction: 0.45)
                    UI.sleep(0.4)
                    ev.shot("tour-tagging-sheet-scrolled", app: app)
                    UI.closeSheet(app)
                    UI.sleep(0.8)
                } else {
                    ev.issue("tour: tagging sheet button not found in Settings")
                }
            }
        }

        // Settings.
        settingsShots(app, label: "tour")
        if UI.tab(app, "Settings") {
            UI.sleep(0.8)
            UI.toTop(app, passes: 3)
            UI.sleep(0.5)
            ev.hero("Settings")
            if let hit = UI.scrollToButton(app, labels: ["Photo tags"]) {
                hit.tap()
                UI.sleep(1.2)
                ev.shot("tour-photo-tags-top", app: app)
                UI.dragUp(app, fraction: 0.45)
                UI.sleep(0.4)
                ev.shot("tour-photo-tags-scrolled", app: app)
                let row = app.buttons.matching(identifier: "tagRow").firstMatch
                if row.waitForExistence(timeout: 6) {
                    if !row.isHittable { _ = UI.scrollIntoView(app, row) }
                    if row.isHittable {
                        row.tap()
                        UI.sleep(1.3)
                        ev.shot("tour-tag-detail", app: app)
                        UI.dragUp(app, fraction: 0.45)
                        UI.sleep(0.4)
                        ev.shot("tour-tag-detail-scrolled", app: app)
                        UI.closeSheet(app)
                        UI.sleep(0.8)
                    }
                }
                UI.closeSheet(app)
                UI.sleep(0.8)
            } else {
                ev.issue("tour: Photo tags button not found")
            }
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
        }
        ev.shot("tour-final-gallery", app: app)
        ev.finish()
    }
}
