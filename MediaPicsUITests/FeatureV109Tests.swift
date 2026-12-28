import XCTest

/// v1.0.9 feature shard: the improved album video screen. It covers the clear preview,
/// optional title and end card, music import (test fixture track), trim/fade/volume
/// state, beat count and synced note, beat sync off/on, and both 1080x1920 and
/// 1080x1080 exports with progress and done states.
final class FeatureV109Tests: MediaPicsUITestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 3600
    }

    private func toggle(_ app: XCUIApplication, _ identifier: String, label: String) -> Bool {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        guard element.waitForExistence(timeout: 8) else {
            ev.issue("video: \(label) toggle not found")
            return false
        }
        if !element.isHittable { _ = UI.scrollIntoView(app, element) }
        guard element.exists && element.isHittable else {
            ev.issue("video: \(label) toggle not hittable")
            return false
        }
        element.tap()
        UI.sleep(0.5)
        return true
    }

    private func scrollTo(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        if element.waitForExistence(timeout: 8) && !element.isHittable {
            _ = UI.scrollIntoView(app, element)
        }
        return element
    }

    private func runExport(_ app: XCUIApplication, label: String) -> Bool {
        let export = scrollTo(app, "mediapics.videoExport")
        guard export.waitForExistence(timeout: 10) && export.exists else {
            ev.issue("video: Export to Photos button not found for \(label)")
            return false
        }
        if !export.isHittable { _ = UI.scrollIntoView(app, export) }
        guard export.isHittable else {
            ev.issue("video: Export to Photos button not hittable for \(label)")
            return false
        }
        export.tap()
        let exporting = app.staticTexts["mediapics.videoExporting"].firstMatch
        if exporting.waitForExistence(timeout: 25) {
            UI.sleep(0.3)
            ev.shot("video-export-\(label)-progress", app: app)
        } else {
            ev.shot("video-export-\(label)-progress-missing", app: app)
            ev.issue("video: export progress state did not show for \(label)")
        }
        let done = app.staticTexts["mediapics.videoDone"].firstMatch
        if done.waitForExistence(timeout: 300) {
            UI.sleep(0.5)
            ev.shot("video-export-\(label)-done", app: app)
            return true
        }
        ev.shot("video-export-\(label)-not-done", app: app)
        ev.issue("video: export done state did not show for \(label)")
        return false
    }

    private func closeVideoSheet(_ app: XCUIApplication, label: String) {
        let close = app.buttons["Close album video"].firstMatch
        if close.exists && close.isHittable {
            close.tap()
        } else {
            UI.closeSheet(app)
        }
        UI.sleep(0.8)
        ev.shot("video-\(label)-after-close-video-sheet", app: app)
    }

    func testAlbumVideoTextMusicBeatsAndBothSizes() {
        let app = openGallery(shard: "video", arguments: ["-mediapics.audioFixture"])
        UI.toTop(app, passes: 4)
        UI.sleep(0.5)
        ev.shot("video-gallery-top", app: app)

        guard makeAlbum(app, prompt: "3 photos, no people", label: "video") else {
            ev.finish()
            return
        }
        UI.sleep(0.6)

        if UI.tapAny(app, "Video", timeout: 5) || UI.tap(app, "Video", timeout: 3) {
            UI.sleep(1.0)
            ev.shot("video-sheet-top", app: app)

            // Clear preview at the top of the sheet, before any text or music.
            let preview = scrollTo(app, "mediapics.videoPreview")
            guard preview.waitForExistence(timeout: 10) else {
                ev.issue("video: the preview did not show before export")
                ev.finish()
                return
            }
            UI.sleep(0.6)
            ev.shot("video-preview-silent", app: app)
            if !app.staticTexts["mediapics.videoBeatNote"].firstMatch.waitForExistence(timeout: 3) {
                ev.note("video: beat note was not on screen at the preview scroll position")
            }

            // Look and both export sizes keep their old states.
            let look = scrollTo(app, "mediapics.videoLook.softCrossfade")
            if look.waitForExistence(timeout: 8) && look.isHittable {
                look.tap()
                UI.sleep(0.4)
                ev.shot("video-look-crossfade", app: app)
                let slow = scrollTo(app, "mediapics.videoLook.slowZoom")
                if slow.exists && slow.isHittable {
                    slow.tap()
                    UI.sleep(0.4)
                    ev.shot("video-look-slowzoom", app: app)
                }
            } else {
                ev.issue("video: look choices did not show")
            }
            let square = scrollTo(app, "mediapics.videoSize.square1080")
            if square.waitForExistence(timeout: 6) && square.isHittable {
                square.tap()
                UI.sleep(0.4)
                ev.shot("video-size-square", app: app)
            } else {
                ev.issue("video: square size chip not hittable")
            }
            let portrait = scrollTo(app, "mediapics.videoSize.portrait1080")
            if portrait.waitForExistence(timeout: 6) && portrait.isHittable {
                portrait.tap()
                UI.sleep(0.4)
                ev.shot("video-size-portrait", app: app)
            } else {
                ev.issue("video: portrait size chip not hittable")
            }
            let length = scrollTo(app, "mediapics.videoLength")
            if length.waitForExistence(timeout: 8) && length.isHittable {
                length.adjust(toNormalizedSliderPosition: 0.0)
                UI.sleep(0.5)
                ev.shot("video-length-short", app: app)
            } else {
                ev.issue("video: per-photo length slider not found")
            }

            // Optional title, typed by the owner.
            if toggle(app, "mediapics.videoTitleToggle", label: "title") {
                ev.shot("video-title-toggle-on", app: app)
                let titleField = scrollTo(app, "mediapics.videoTitleField")
                if titleField.waitForExistence(timeout: 6) {
                    UI.replaceText(app, identifier: "mediapics.videoTitleField", text: "Summer in Paris")
                    UI.sleep(0.5)
                    ev.shot("video-title-typed", app: app)
                } else {
                    ev.issue("video: title text field did not show")
                }
            }
            let previewWithTitle = scrollTo(app, "mediapics.videoPreview")
            if previewWithTitle.exists {
                UI.sleep(0.5)
                ev.shot("video-preview-title", app: app)
                if !app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Summer in Paris")).firstMatch.exists {
                    ev.issue("video: the preview did not show the typed title")
                }
            }

            // Optional end card in the owner's own words.
            if toggle(app, "mediapics.videoEndCardToggle", label: "end card") {
                ev.shot("video-endcard-toggle-on", app: app)
                let endField = scrollTo(app, "mediapics.videoEndCardField")
                if endField.waitForExistence(timeout: 6) {
                    UI.replaceText(app, identifier: "mediapics.videoEndCardField", text: "The End")
                    UI.sleep(0.5)
                    ev.shot("video-endcard-typed", app: app)
                } else {
                    ev.issue("video: end card text field did not show")
                }
            }
            let previewWithEnd = scrollTo(app, "mediapics.videoPreview")
            if previewWithEnd.exists {
                UI.sleep(0.5)
                ev.shot("video-preview-title-endcard", app: app)
                if !app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "The End")).firstMatch.exists {
                    ev.issue("video: the preview did not show the typed end card")
                }
            }

            // Import a track with the test fixture (a real WAV click track, 120 BPM).
            let useTrack = scrollTo(app, "mediapics.videoUseTestTrack")
            if useTrack.waitForExistence(timeout: 8) {
                if !useTrack.isHittable { _ = UI.scrollIntoView(app, useTrack) }
                if useTrack.isHittable {
                    useTrack.tap()
                    UI.sleep(0.3)
                    ev.shot("video-finding-beats", app: app)
                } else {
                    ev.issue("video: test track button not hittable")
                }
            } else {
                ev.issue("video: test track fixture button not found")
            }
            let beatCount = app.descendants(matching: .any)["mediapics.videoBeatCount"].firstMatch
            if beatCount.waitForExistence(timeout: 40) {
                UI.sleep(0.5)
                ev.shot("video-beats-synced", app: app)
                let countValue = "\((beatCount.value as? String) ?? "") \(beatCount.label)"
                if countValue.trimmingCharacters(in: .whitespaces).isEmpty {
                    ev.issue("video: beat count label was empty")
                }
                let note = app.descendants(matching: .any)["mediapics.videoBeatNote"].firstMatch
                if note.exists {
                    let noteText = "\(note.label) \((note.value as? String) ?? "")"
                    if !noteText.lowercased().contains("synced") {
                        ev.issue("video: the Synced note did not show after beats were found: \(noteText)")
                    }
                } else {
                    ev.issue("video: beat sync note not found")
                }
            } else {
                ev.shot("video-beats-missing", app: app)
                ev.issue("video: beat count did not show after choosing music")
            }

            // Trim/fade summary, audio name and volume.
            let trim = app.descendants(matching: .any)["mediapics.videoAudioTrim"].firstMatch
            if !trim.exists {
                _ = UI.scrollIntoView(app, app.descendants(matching: .any)["mediapics.videoAudioName"].firstMatch)
            }
            if trim.exists {
                UI.sleep(0.4)
                ev.shot("video-audio-trim", app: app)
                let trimText = "\(trim.label) \((trim.value as? String) ?? "")"
                if !trimText.lowercased().contains("trimmed") {
                    ev.issue("video: the trim line did not show the trimmed length")
                }
                if !app.descendants(matching: .any)["mediapics.videoAudioFades"].firstMatch.exists {
                    ev.issue("video: the fade in and fade out line did not show")
                }
            } else {
                ev.issue("video: audio trim line not found")
            }
            let volume = scrollTo(app, "mediapics.videoMusicVolume")
            if volume.waitForExistence(timeout: 8) && volume.isHittable {
                volume.adjust(toNormalizedSliderPosition: 0.4)
                UI.sleep(0.5)
                ev.shot("video-volume", app: app)
            } else {
                ev.issue("video: volume slider not found")
            }

            // Beat sync off and on states.
            if toggle(app, "mediapics.videoBeatToggle", label: "beat sync") {
                ev.shot("video-beats-off", app: app)
                let note = app.descendants(matching: .any)["mediapics.videoBeatNote"].firstMatch
                if note.exists {
                    let noteText = "\(note.label) \((note.value as? String) ?? "")"
                    if !noteText.lowercased().contains("off") && !noteText.lowercased().contains("stay") {
                        ev.issue("video: beat sync off note did not explain the timer: \(noteText)")
                    }
                }
                if toggle(app, "mediapics.videoBeatToggle", label: "beat sync on") {
                    ev.shot("video-beats-on", app: app)
                }
            }

            // First export: 1080 x 1920 with title, end card, music and beat sync.
            if runExport(app, label: "portrait") {
                let doneButton = app.buttons["mediapics.videoDoneButton"].firstMatch
                if doneButton.waitForExistence(timeout: 5) {
                    if !doneButton.isHittable { _ = UI.scrollIntoView(app, doneButton) }
                    doneButton.tap()
                    UI.sleep(1.0)
                    ev.shot("video-after-portrait-export", app: app)
                }
            } else {
                closeVideoSheet(app, label: "portrait-fallback")
            }
            UI.sleep(0.4)

            // Second export: 1080 x 1080 with progress and done states.
            if UI.tapAny(app, "Video", timeout: 5) || UI.tap(app, "Video", timeout: 3) {
                UI.sleep(0.9)
                ev.shot("video-sheet-reopened-square", app: app)
                let squareAgain = scrollTo(app, "mediapics.videoSize.square1080")
                if squareAgain.waitForExistence(timeout: 8) {
                    if !squareAgain.isHittable { _ = UI.scrollIntoView(app, squareAgain) }
                    if squareAgain.isHittable {
                        squareAgain.tap()
                        UI.sleep(0.5)
                        ev.shot("video-square-selected", app: app)
                    } else {
                        ev.issue("video: square size chip not hittable on reopen")
                    }
                } else {
                    ev.issue("video: square size chip not found on reopen")
                }
                let previewSquare = scrollTo(app, "mediapics.videoPreview")
                if previewSquare.exists {
                    UI.sleep(0.4)
                    ev.shot("video-preview-square", app: app)
                }
                let lengthAgain = scrollTo(app, "mediapics.videoLength")
                if lengthAgain.waitForExistence(timeout: 8) && lengthAgain.isHittable {
                    lengthAgain.adjust(toNormalizedSliderPosition: 0.0)
                    UI.sleep(0.5)
                    ev.shot("video-length-short-square", app: app)
                }
                if runExport(app, label: "square") {
                    let doneButton = app.buttons["mediapics.videoDoneButton"].firstMatch
                    if doneButton.waitForExistence(timeout: 5) {
                        if !doneButton.isHittable { _ = UI.scrollIntoView(app, doneButton) }
                        doneButton.tap()
                        UI.sleep(0.9)
                    }
                } else {
                    closeVideoSheet(app, label: "square-fallback")
                }
            } else {
                ev.issue("video: Video button not found to reopen for the square export")
            }
            UI.sleep(0.6)
        } else {
            ev.issue("video: Video button not found in the album header")
        }

        closeAlbum(app, label: "video")
        UI.toTop(app, passes: 5)
        if waitForAlbumCount(app, 1, timeout: 12) {
            ev.shot("video-gallery-after-close", app: app)
        } else {
            ev.issue("video: the gallery album count did not stay stable after closing the album")
        }
        ev.finish()
    }
}
