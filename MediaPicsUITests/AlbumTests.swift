import XCTest

/// Albums gallery, album grid, rename, delete and remix shard.
final class AlbumTests: MediaPicsUITestCase {
    private let prompts: [(String, String)] = [
        ("make an album of 30-50 pictures of my 2026 year", "year"),
        ("30 photos of my 2026 year", "year30"),
        ("20 portrait photos", "portrait"),
        ("20 landscape orientation photos", "landscape"),
        ("20 square photos", "square"),
        ("40 photos, no people", "nopeople"),
        ("30 photos of only people", "people"),
        ("30 food photos", "food"),
        ("50 photos in portrait", "range"),
        ("10 photos of my trip to Martinique", "trip")
    ]

    func testAlbumsGalleryAndControls() {
        let app = openGallery(shard: "albums")
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        // Make every album from a different prompt. Each album opens as a live view.
        for (index, item) in prompts.enumerated() {
            let label = "a\(String(format: "%02d", index + 1))-\(item.1)"
            UI.toTop(app, passes: 4)
            if makeAlbum(app, prompt: item.0, label: label) {
                ev.shot("\(label)-header", app: app)
                // The album header shows the prompt, the understood line, the count and the chips.
                for step in 1...5 {
                    UI.dragUp(app, fraction: 0.45)
                    UI.sleep(0.35)
                    ev.shot("\(label)-grid-scroll-\(step)", app: app)
                }
                UI.toTop(app, passes: 4)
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
            UI.toTop(app, passes: 4)
            UI.sleep(0.4)
            ev.shot("\(label)-gallery-card", app: app)
            UI.dragUp(app, fraction: 0.45)
            UI.sleep(0.35)
            ev.shot("\(label)-gallery-albums", app: app)
        }

        // Gallery scrolled through all cards.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        for step in 1...6 {
            UI.dragUp(app, fraction: 0.42)
            UI.sleep(0.35)
            ev.shot("albums-gallery-scroll-\(step)", app: app)
        }
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        ev.shot("albums-gallery-all-cards", app: app)

        // Open the newest album, rename it, remix it, then delete it.
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'photos' AND label CONTAINS[c] 'in Photos'")).firstMatch
        if card.exists {
            if !card.isHittable { _ = UI.scrollIntoView(app, card) }
            if card.isHittable { card.tap() }
            UI.sleep(1.4)
            if app.buttons["Close album"].firstMatch.waitForExistence(timeout: 12) {
                ev.shot("albums-reopened-oldest", app: app)
                _ = renameAlbum(app, to: "My Best Photos", label: "albums-rename")
                UI.toTop(app, passes: 4)
                ev.shot("albums-renamed-header", app: app)
                _ = remixAlbum(app, prompt: "30 photos from 2026 in portrait", label: "albums-remix")
                UI.toTop(app, passes: 4)
                UI.sleep(0.5)
                ev.shot("albums-remixed-header", app: app)
                _ = remixAlbum(app, prompt: "50 photos, no people", label: "albums-remix2")
                UI.toTop(app, passes: 4)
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
        UI.toTop(app, passes: 5)
        UI.sleep(0.5)
        let second = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'photos'")).firstMatch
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
                closeAlbum(app, label: "albums-second")
            }
        }
        ev.finish()
    }
}
