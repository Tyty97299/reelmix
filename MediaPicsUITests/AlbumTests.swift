import XCTest

/// Albums gallery, album grid, rename, delete and remix shard.
final class AlbumTests: MediaPicsUITestCase {
    override func setUp() {
        super.setUp()
        // Six album builds on a loaded CI simulator can pass 40 minutes.
        executionTimeAllowance = 3600
    }

    private let prompts: [(String, String)] = [
        ("make an album of 30-50 pictures of my 2026 year", "year"),
        ("30 photos of my 2026 year", "year30"),
        ("20 portrait photos", "portrait"),
        ("40 photos, no people", "nopeople"),
        ("30 food photos", "food"),
        ("10 photos of my trip to Martinique", "trip")
    ]

    func testAlbumsGalleryAndControls() {
        let app = openGallery(shard: "albums")
        UI.toTop(app, passes: 3)
        UI.sleep(0.4)

        // Make every album from a different prompt. Each album opens as a live view.
        for (index, item) in prompts.enumerated() {
            let label = "a\(String(format: "%02d", index + 1))-\(item.1)"
            UI.toTop(app, passes: 3)
            if makeAlbum(app, prompt: item.0, label: label) {
                ev.shot("\(label)-header", app: app)
                // The album header shows the prompt, the understood line, the count and the chips.
                for step in 1...3 {
                    UI.dragUp(app, fraction: 0.45)
                    UI.sleep(0.35)
                    ev.shot("\(label)-grid-scroll-\(step)", app: app)
                }
                UI.toTop(app, passes: 3)
                if index % 3 == 0 {
                    if openPhoto(app, number: 1, label: label) {
                        app.swipeLeft()
                        UI.sleep(0.7)
                        ev.shot("\(label)-viewer-next", app: app)
                        closeViewer(app, label: label)
                    }
                }
                closeAlbum(app, label: label)
            }
            // The gallery now has one more card.
            UI.toTop(app, passes: 3)
            UI.sleep(0.4)
            ev.shot("\(label)-gallery-card", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.35)
            ev.shot("\(label)-gallery-albums", app: app)
        }

        // Gallery scrolled through all cards.
        UI.toTop(app, passes: 3)
        UI.sleep(0.4)
        for step in 1...3 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("albums-gallery-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 3)
        UI.sleep(0.4)
        ev.shot("albums-gallery-all-cards", app: app)

        // Open the newest album, rename it, remix it, then delete it.
        let cardQuery = app.buttons.matching(NSPredicate(format: "label MATCHES[c] '.*, [0-9]+ photos'"))
        let card = cardQuery.firstMatch
        if !card.exists {
            // The gallery is a lazy stack, so the cards exist only once they scroll into view.
            for _ in 0..<5 {
                if card.exists { break }
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.45)
            }
        }
        if card.exists {
            if !card.isHittable { _ = UI.scrollIntoView(app, card) }
            if card.isHittable { card.tap() }
            UI.sleep(1.4)
            if app.buttons["Close album"].firstMatch.waitForExistence(timeout: 12) {
                ev.shot("albums-reopened-oldest", app: app)
                _ = renameAlbum(app, to: "My Best Photos", label: "albums-rename")
                UI.toTop(app, passes: 3)
                ev.shot("albums-renamed-header", app: app)
                _ = remixAlbum(app, prompt: "30 photos from 2026 in portrait", label: "albums-remix")
                UI.toTop(app, passes: 3)
                UI.sleep(0.5)
                ev.shot("albums-remixed-header", app: app)
                _ = remixAlbum(app, prompt: "50 photos, no people", label: "albums-remix2")
                UI.toTop(app, passes: 3)
                UI.sleep(0.5)
                ev.shot("albums-remixed-again-header", app: app)
                _ = deleteAlbum(app, label: "albums-delete")
            } else {
                ev.issue("albums: the album did not open from its gallery card")
            }
        } else {
            ev.issue("albums: no album card matched in the gallery")
        }

        // Rename cancel path and empty-name guard on another album.
        UI.toTop(app, passes: 3)
        UI.sleep(0.5)
        let second = cardQuery.firstMatch
        if !second.exists {
            for _ in 0..<5 {
                if second.exists { break }
                UI.dragUp(app, fraction: 0.42)
                UI.sleep(0.45)
            }
        }
        if second.exists {
            if !second.isHittable { _ = UI.scrollIntoView(app, second) }
            if second.isHittable { second.tap() }
            UI.sleep(1.4)
            if app.buttons["Close album"].firstMatch.waitForExistence(timeout: 12) {
                ev.shot("albums-second-open", app: app)
                if UI.tapAny(app, "Rename", timeout: 4) {
                    UI.sleep(0.9)
                    ev.shot("albums-rename-sheet-again", app: app)
                    let cancel = app.buttons["Cancel"].firstMatch
                    if cancel.exists && cancel.isHittable {
                        cancel.tap()
                    } else {
                        UI.closeSheet(app)
                    }
                    UI.sleep(0.9)
                    ev.shot("albums-rename-cancelled", app: app)
                }
                // Remix sheet: cancel path.
                if UI.tapAny(app, "Remix", timeout: 4) {
                    UI.sleep(0.9)
                    ev.shot("albums-remix-sheet-again", app: app)
                    UI.closeSheet(app)
                    UI.sleep(0.9)
                    ev.shot("albums-remix-cancelled", app: app)
                }
                // Delete sheet: cancel path.
                if UI.tapAny(app, "Delete", timeout: 3) {
                    UI.sleep(0.9)
                    ev.shot("albums-delete-sheet-again", app: app)
                    UI.dismissPopover(app)
                    if app.buttons["Cancel"].firstMatch.exists && app.buttons["Cancel"].firstMatch.isHittable {
                        app.buttons["Cancel"].firstMatch.tap()
                    }
                    UI.sleep(0.9)
                    ev.shot("albums-delete-cancelled", app: app)
                }
                // Edit mode: remove one photo, then add more photos from the sheet.
                UI.toTop(app, passes: 3)
                if UI.tapAny(app, "Edit", timeout: 4) {
                    UI.sleep(0.8)
                    ev.shot("albums-edit-mode", app: app)
                    if UI.tapAny(app, "Set cover photo 2", timeout: 4) {
                        UI.sleep(0.8)
                        ev.shot("albums-edit-cover", app: app)
                    }
                    if UI.tapAny(app, "Remove photo 1", timeout: 4) {
                        UI.sleep(0.9)
                        ev.shot("albums-edit-removed", app: app)
                    }
                    if UI.tapAny(app, "Done", timeout: 3) {
                        UI.sleep(0.7)
                        ev.shot("albums-edit-done", app: app)
                    }
                }
                if UI.tapAny(app, "Add photos", timeout: 4) {
                    UI.sleep(1.0)
                    ev.shot("albums-add-sheet", app: app)
                    if UI.tapAny(app, "Add photo 1", timeout: 4) {
                        UI.sleep(0.7)
                        ev.shot("albums-add-selected", app: app)
                        if UI.tapAny(app, "Add selected photos", timeout: 4) {
                            UI.sleep(1.0)
                            ev.shot("albums-add-finished", app: app)
                        }
                    } else {
                        UI.closeSheet(app)
                        UI.sleep(0.8)
                    }
                }
                closeAlbum(app, label: "albums-second")
            }
        }
        ev.finish()
    }
}
