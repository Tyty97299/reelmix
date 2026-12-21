import XCTest

/// Empty library shard: no photos at all. The gate stays closed with a plain reason,
/// the AI album button never enables, and every screen has a real empty state.
final class EmptyLibraryTests: MediaPicsUITestCase {
    func testEmptyLibraryStates() {
        let app = openGallery(shard: "empty", arguments: ["-mediapics.emptyLibrary"], waitReady: false)
        UI.sleep(1.5)
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        if UI.waitLabel(app, "0 of 0 photos tagged", timeout: 10) {
            ev.shot("empty-gallery-zero", app: app)
        } else {
            ev.shot("empty-gallery-no-zero", app: app)
            ev.issue("empty: the 0 of 0 photos tagged line did not show")
        }
        _ = UI.waitLabelContains(app, "No photos are in your library yet", timeout: 4)
        ev.shot("empty-gate-reason", app: app)
        for step in 1...3 {
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("empty-gallery-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        // Typing a prompt cannot open the gate.
        UI.setPrompt(app, "make an album of 30-50 pictures of my 2026 year")
        UI.sleep(0.6)
        ev.shot("empty-prompt-typed", app: app)
        for chip in ["30 photos", "40 photos", "50 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) { UI.sleep(0.4); ev.shot("empty-quantity-\(UI.slug(chip))", app: app) }
        }
        for chip in ["Portrait", "Landscape", "Square", "Any"] {
            if UI.tapChip(app, chip) { UI.sleep(0.4); ev.shot("empty-orientation-\(UI.slug(chip))", app: app) }
        }
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        UI.sleep(0.4)
        if build.exists {
            if build.isEnabled {
                ev.shot("empty-button-wrongly-enabled", app: app)
                ev.issue("empty: AI album was enabled with no photos in the library")
            } else {
                ev.shot("empty-button-disabled", app: app)
            }
        } else {
            ev.issue("empty: AI album button not found")
        }
        UI.toTop(app, passes: 5)

        // The tagging sheet on an empty library.
        if UI.tapAny(app, "View tagging", timeout: 3) || UI.tap(app, "View tagging", timeout: 2) {
            UI.sleep(1.4)
            ev.shot("empty-tagging-sheet-top", app: app)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("empty-tagging-sheet-scrolled", app: app)
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("empty-tagging-sheet-bottom", app: app)
            UI.closeSheet(app)
            UI.sleep(0.9)
        } else {
            ev.issue("empty: View tagging button not found")
        }

        // Settings with 0 photos and 0 tagged.
        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            UI.toTop(app, passes: 5)
            ev.shot("empty-settings-top", app: app)
            UI.dragUp(app, fraction: 0.38)
            UI.sleep(0.35)
            ev.shot("empty-settings-library", app: app)
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("empty-settings-mid", app: app)
            UI.dragUp(app, fraction: 0.40)
            UI.sleep(0.35)
            ev.shot("empty-settings-bottom", app: app)
            // Photo tags browser with an empty index.
            if let hit = UI.scrollToButton(app, labels: ["Photo tags"]) {
                hit.tap()
                UI.sleep(1.2)
                ev.shot("empty-photo-tags", app: app)
                UI.closeSheet(app)
                UI.sleep(0.8)
            }
            // Rebuild index on an empty library: confirm then cancel.
            UI.toTop(app, passes: 5)
            if let hit = UI.scrollToButton(app, labels: ["Rebuild index"]) {
                hit.tap()
                UI.sleep(1.0)
                ev.shot("empty-rebuild-confirm", app: app)
                UI.dismissPopover(app)
                if app.buttons["Cancel"].firstMatch.exists && app.buttons["Cancel"].firstMatch.isHittable {
                    app.buttons["Cancel"].firstMatch.tap()
                }
                UI.sleep(0.8)
                ev.shot("empty-rebuild-cancelled", app: app)
            }
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
        }
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("empty-final-gallery", app: app)
        ev.finish()
    }
}
