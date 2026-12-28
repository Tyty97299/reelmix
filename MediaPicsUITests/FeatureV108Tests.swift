import XCTest

/// v1.0.8 feature shard: People merge, gallery multi-select, album video look sheet,
/// per-photo length slider, export progress and export done. It also covers adding a
/// selection to an existing album and making a new album from a selection.
final class FeatureV108Tests: MediaPicsUITestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 3600
    }

    func testAlbumVideoAndMultiSelect() {
        let app = openGallery(shard: "features", arguments: ["-mediapics.peopleFixture"])
        UI.toTop(app, passes: 3)
        UI.sleep(0.5)
        ev.shot("features-gallery-top", app: app)

        // 1. People merge: two face groups join into one named group.
        if let merge = UI.scrollToButton(app, labels: ["Merge people"]) {
            UI.sleep(0.7)
            ev.shot("features-people-before-merge", app: app)
            merge.tap()
            UI.sleep(1.0)
            ev.shot("features-merge-sheet", app: app)
            let person1 = app.buttons["mediapics.mergePerson.Person-1"].firstMatch
            let person2 = app.buttons["mediapics.mergePerson.Person-2"].firstMatch
            if person1.waitForExistence(timeout: 8) && person2.waitForExistence(timeout: 8) {
                person1.tap()
                UI.sleep(0.6)
                ev.shot("features-merge-one-selected", app: app)
                person2.tap()
                UI.sleep(0.6)
                ev.shot("features-merge-two-selected", app: app)
                UI.replaceText(app, identifier: "mediapics.mergeName", text: "Grandma")
                UI.sleep(0.5)
                ev.shot("features-merge-named", app: app)
                let confirm = app.buttons["mediapics.mergeConfirm"].firstMatch
                if confirm.exists && !confirm.isHittable { _ = UI.scrollIntoView(app, confirm) }
                if confirm.exists && confirm.isHittable && confirm.isEnabled {
                    confirm.tap()
                    UI.sleep(1.2)
                    ev.shot("features-merge-done", app: app)
                    if !app.staticTexts["Grandma"].firstMatch.waitForExistence(timeout: 8) {
                        ev.issue("features: the merged person name Grandma did not show")
                    }
                } else {
                    ev.issue("features: Merge into one person button was not ready")
                }
            } else {
                ev.issue("features: the two fixture face groups did not show in the merge sheet")
            }
        } else {
            ev.issue("features: Merge people button not found")
        }

        // 2. Make a small album for multi-select and the album video.
        UI.toTop(app, passes: 4)
        UI.sleep(0.5)
        let made = makeAlbum(app, prompt: "5 photos, no people", label: "features-album")
        if made {
            let tile1 = app.buttons["mediapics.albumPhoto.1"].firstMatch
            let tile2 = app.buttons["mediapics.albumPhoto.2"].firstMatch
            if tile1.waitForExistence(timeout: 12) && tile2.waitForExistence(timeout: 12) {
                if !tile1.isHittable { _ = UI.scrollIntoView(app, tile1) }
                // 3. Long press starts multi-select; tap another photo adds it.
                tile1.press(forDuration: 0.9)
                UI.sleep(0.9)
                ev.shot("features-selecting-one", app: app)
                if !app.staticTexts["mediapics.selectionCount"].firstMatch.waitForExistence(timeout: 5) {
                    ev.issue("features: selection count did not show after long press")
                }
                if !tile2.isHittable { _ = UI.scrollIntoView(app, tile2) }
                tile2.tap()
                UI.sleep(0.8)
                ev.shot("features-selecting-two", app: app)
                let cancel = app.buttons["mediapics.selectionCancel"].firstMatch
                if cancel.waitForExistence(timeout: 5) && cancel.isHittable {
                    cancel.tap()
                    UI.sleep(0.8)
                    ev.shot("features-select-cancelled", app: app)
                } else {
                    ev.issue("features: Cancel selection button not found")
                }

                // Select again and make a new album from the selection.
                if !tile1.isHittable { _ = UI.scrollIntoView(app, tile1) }
                tile1.press(forDuration: 0.9)
                UI.sleep(0.8)
                if !tile2.isHittable { _ = UI.scrollIntoView(app, tile2) }
                tile2.tap()
                UI.sleep(0.7)
                ev.shot("features-selecting-new-album", app: app)
                let newAlbum = app.buttons["mediapics.selectionNewAlbum"].firstMatch
                if newAlbum.waitForExistence(timeout: 5) && newAlbum.isHittable {
                    newAlbum.tap()
                    UI.sleep(0.9)
                    ev.shot("features-new-album-sheet", app: app)
                    UI.replaceText(app, identifier: "mediapics.selectionAlbumName", text: "Picked Two")
                    UI.sleep(0.5)
                    ev.shot("features-new-album-named", app: app)
                    let create = app.buttons["mediapics.selectionCreateAlbum"].firstMatch
                    if create.waitForExistence(timeout: 6) && create.isHittable && create.isEnabled {
                        create.tap()
                        UI.sleep(1.2)
                        ev.shot("features-new-album-created", app: app)
                    } else {
                        ev.issue("features: Create album button was not ready")
                    }
                } else {
                    ev.issue("features: New album button not found in selection bar")
                }
            } else {
                ev.issue("features: the album did not show two photo tiles")
            }

            // 4. Album video look sheet, per-photo length slider, export progress and done.
            UI.toTop(app, passes: 4)
            UI.sleep(0.6)
            if UI.tapAny(app, "Video", timeout: 5) || UI.tap(app, "Video", timeout: 3) {
                UI.sleep(1.0)
                ev.shot("features-video-look-sheet", app: app)
                if app.buttons["mediapics.videoLook.softCrossfade"].firstMatch.waitForExistence(timeout: 8) {
                    app.buttons["mediapics.videoLook.softCrossfade"].firstMatch.tap()
                    UI.sleep(0.5)
                    ev.shot("features-video-look-crossfade", app: app)
                    app.buttons["mediapics.videoLook.hardCut"].firstMatch.tap()
                    UI.sleep(0.5)
                    ev.shot("features-video-look-hardcut", app: app)
                    app.buttons["mediapics.videoLook.slowZoom"].firstMatch.tap()
                    UI.sleep(0.5)
                    ev.shot("features-video-look-slowzoom", app: app)
                } else {
                    ev.issue("features: video look choices did not show")
                }
                let sizeSquare = app.buttons["mediapics.videoSize.square1080"].firstMatch
                if sizeSquare.waitForExistence(timeout: 5) {
                    sizeSquare.tap()
                    UI.sleep(0.5)
                    ev.shot("features-video-size-square", app: app)
                }
                let sizePortrait = app.buttons["mediapics.videoSize.portrait1080"].firstMatch
                if sizePortrait.exists && sizePortrait.isHittable {
                    sizePortrait.tap()
                    UI.sleep(0.5)
                }
                let slider = app.sliders["mediapics.videoLength"].firstMatch
                if slider.waitForExistence(timeout: 8) {
                    if !slider.isHittable { _ = UI.scrollIntoView(app, slider) }
                    slider.adjust(toNormalizedSliderPosition: 0.0)
                    UI.sleep(0.6)
                    ev.shot("features-video-length-short", app: app)
                    slider.adjust(toNormalizedSliderPosition: 0.35)
                    UI.sleep(0.6)
                    ev.shot("features-video-length-longer", app: app)
                    slider.adjust(toNormalizedSliderPosition: 0.0)
                    UI.sleep(0.5)
                } else {
                    ev.issue("features: per-photo length slider not found")
                }
                let export = app.buttons["mediapics.videoExport"].firstMatch
                if export.waitForExistence(timeout: 8) {
                    if !export.isHittable { _ = UI.scrollIntoView(app, export) }
                    export.tap()
                    let exporting = app.staticTexts["mediapics.videoExporting"].firstMatch
                    if exporting.waitForExistence(timeout: 20) {
                        UI.sleep(0.3)
                        ev.shot("features-video-export-progress", app: app)
                    } else {
                        ev.shot("features-video-export-progress-missing", app: app)
                        ev.issue("features: export progress state did not show")
                    }
                    let done = app.staticTexts["mediapics.videoDone"].firstMatch
                    if done.waitForExistence(timeout: 240) {
                        UI.sleep(0.5)
                        ev.shot("features-video-export-done", app: app)
                    } else {
                        ev.shot("features-video-export-not-done", app: app)
                        ev.issue("features: export done state did not show")
                    }
                } else {
                    ev.issue("features: Export to Photos button not found")
                }
                let closeVideo = app.buttons["Close album video"].firstMatch
                if closeVideo.exists && closeVideo.isHittable {
                    closeVideo.tap()
                } else {
                    UI.closeSheet(app)
                }
                UI.sleep(0.8)
            } else {
                ev.issue("features: Video button not found in the album header")
            }
            closeAlbum(app, label: "features-album")
        }

        // 5. Open the new selection album and add a selected photo to the existing album.
        UI.toTop(app, passes: 6)
        // The gallery reloads from the store when the album closes. Wait for a stable
        // album count instead of a fixed sleep before looking for the new album card.
        let countReady = waitForAlbumCount(app, 2, timeout: 18)
        ev.shot("features-gallery-count", app: app)
        if !countReady {
            ev.issue("features: the gallery album count did not settle at 2 after making the selection album")
        }
        let pickedCard = app.buttons.matching(NSPredicate(format: "label MATCHES[c] 'Picked Two, [0-9]+ photos'")).firstMatch
        // The album grid is lazy and sits below the Make card. Scroll down until the
        // new selection album card is on screen and hittable, then open it.
        for _ in 0..<10 {
            if pickedCard.exists && pickedCard.isHittable { break }
            UI.dragUp(app, fraction: 0.4)
            UI.sleep(0.4)
        }
        if pickedCard.exists && !pickedCard.isHittable { _ = UI.scrollIntoView(app, pickedCard) }
        if pickedCard.waitForExistence(timeout: 8) {
            if !pickedCard.isHittable { _ = UI.scrollIntoView(app, pickedCard) }
            pickedCard.tap()
            UI.sleep(1.2)
            ev.shot("features-picked-album-open", app: app)
            let tile = app.buttons["mediapics.albumPhoto.1"].firstMatch
            if tile.waitForExistence(timeout: 10) {
                if !tile.isHittable { _ = UI.scrollIntoView(app, tile) }
                tile.press(forDuration: 0.9)
                UI.sleep(0.8)
                let addTo = app.buttons["mediapics.selectionAddToAlbum"].firstMatch
                if addTo.waitForExistence(timeout: 5) && addTo.isHittable {
                    addTo.tap()
                    UI.sleep(0.9)
                    ev.shot("features-add-to-album-sheet", app: app)
                    let target = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mediapics.selectionTarget.'")).firstMatch
                    if target.waitForExistence(timeout: 6) && target.isHittable {
                        target.tap()
                        UI.sleep(1.0)
                        ev.shot("features-add-to-album-done", app: app)
                    } else {
                        ev.issue("features: no existing album target showed in Add to album")
                    }
                } else {
                    ev.issue("features: Add to album button not found")
                }
            }
            closeAlbum(app, label: "features-picked")
            if waitForAlbumCount(app, 2, timeout: 12) {
                ev.shot("features-gallery-after-add", app: app)
            } else {
                ev.issue("features: the gallery did not keep the stable album count after adding to the album")
            }
        } else {
            ev.issue("features: the new album made from the selection did not show in the gallery")
        }
        ev.finish()
    }
}
