import XCTest

/// Full-screen viewer shard: open the viewer, swipe through the story, swipe back,
/// close it, reopen at another photo and use the viewer info.
final class ViewerTests: MediaPicsUITestCase {
    func testFullScreenViewer() {
        let app = openGallery(shard: "viewer")
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        guard makeAlbum(app, prompt: "30 photos of my 2026 year", label: "viewer") else {
            ev.finish()
            return
        }
        ev.shot("viewer-album-open", app: app)
        UI.toTop(app, passes: 4)
        _ = waitForAlbumGrid(app)
        ev.shot("viewer-grid-ready", app: app)

        if openPhoto(app, number: 1, label: "viewer") {
            ev.shot("viewer-photo-1", app: app)
            for step in 1...12 {
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("viewer-swipe-left-\(step)", app: app)
                if step % 3 == 0 {
                    ev.shot("viewer-info-\(step)", app: app)
                }
            }
            for step in 1...3 {
                app.swipeRight()
                UI.sleep(0.8)
                ev.shot("viewer-swipe-right-\(step)", app: app)
            }
            // Tap the photo area does nothing harmful; swipe down is not a close gesture.
            closeViewer(app, label: "viewer")
        }

        // Reopen from another photo in the grid.
        UI.toTop(app, passes: 4)
        if openPhoto(app, number: 3, label: "viewer-reopen") {
            ev.shot("viewer-reopen-photo-3", app: app)
            app.swipeLeft()
            UI.sleep(0.8)
            ev.shot("viewer-reopen-next", app: app)
            closeViewer(app, label: "viewer-reopen")
        }

        // Reopen from a photo further down the grid after scrolling.
        UI.dragUp(app, fraction: 0.5)
        UI.sleep(0.5)
        ev.shot("viewer-grid-scrolled", app: app)
        // Pick a photo tile by accessibility identifier (never by screen position) that is
        // visible inside the grid, away from the header and the tab bar.
        let screen = app.frame
        let tileQuery = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mediapics.albumPhoto.'"))
        let later = tileQuery.allElementsBoundByIndex
            .filter { $0.exists && $0.isHittable && $0.frame.minY > 170 && $0.frame.maxY < screen.height - 150 }
        if let hit = later.first {
            hit.tap()
            let close = app.buttons["Close viewer"].firstMatch
            if close.waitForExistence(timeout: 15) {
                UI.sleep(1.1)
                ev.shot("viewer-later-photo-open", app: app)
                app.swipeLeft()
                UI.sleep(0.8)
                ev.shot("viewer-later-photo-next", app: app)
                closeViewer(app, label: "viewer-later")
            } else {
                ev.issue("viewer: the viewer did not open from a scrolled grid photo")
            }
        }
        closeAlbum(app, label: "viewer")
        ev.finish()
    }
}
