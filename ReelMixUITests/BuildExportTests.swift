import XCTest

final class BuildExportTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    private func waitForBuildEnd(_ app: XCUIApplication, label: String, maxShots: Int, maxSeconds: TimeInterval = 260, retap: String? = nil) -> Bool {
        var shots = 0
        var lastShot = Date.distantPast
        let deadline = Date().addingTimeInterval(maxSeconds)
        var taps = 1
        var lastTap = Date()
        while Date() < deadline {
            if app.buttons["Close editor"].exists && app.staticTexts["Editor"].exists { return true }
            if app.alerts.firstMatch.exists {
                ev.note("Build alert: \(UI.alertText(app.alerts.firstMatch))")
                _ = UI.tapAlertButton(app, "OK")
                return false
            }
            // On a loaded runner the first tap can be lost: if no progress view, alert
            // or editor shows up, tap the button again.
            if let retap, taps < 3, Date().timeIntervalSince(lastTap) > 12,
               !app.buttons["Cancel build"].exists {
                let again = app.buttons[retap].firstMatch
                if again.exists && again.isHittable && again.isEnabled {
                    again.tap()
                    taps += 1
                    lastTap = Date()
                }
            }
            if Date().timeIntervalSince(lastShot) > 0.9 && shots < maxShots {
                shots += 1
                lastShot = Date()
                ev.shot("\(label)-progress-\(String(format: "%02d", shots))", app: app)
            }
            UI.sleep(0.35)
        }
        return false
    }

    func testTemplatesUpdateExport() {
        ev.begin("export")
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        if !UI.tab(app, "Reels") { ev.issue("Tab bar: Reels tab not found") }
        UI.sleep(1.5)
        ev.shot("export-reels-start", app: app)
        // A fresh simulator has no saved reels yet. Build one so the Reels tab has a
        // saved reel to reopen, then run the edit, update and export tour on it.
        if !UI.tapAny(app, "Open & edit", timeout: 3) {
            ev.note("No saved reel on this simulator yet; building 'cozy morning at home' first")
            if UI.tapAny(app, "Make a reel", timeout: 4) {
                UI.sleep(1.3)
                UI.setPrompt(app, "cozy morning at home")
                UI.sleep(0.4)
                if !UI.waitLabel(app, "Understood", timeout: 25) {
                    ev.issue("Export flow: 'cozy morning at home' was not understood within 25 s")
                }
                UI.sleep(0.3)
                ev.shot("export-setup-make-top", app: app)
                let build = app.buttons["Build my reel"].firstMatch
                if build.exists && !build.isHittable { UI.reveal(app, build) }
                if build.exists && build.isHittable && build.isEnabled {
                    build.tap()
                    if waitForBuildEnd(app, label: "export-setup-build", maxShots: 12, retap: "Build my reel") {
                        UI.sleep(2.2)
                        ev.shot("export-setup-editor", app: app)
                        if !UI.tapAny(app, "Close editor", timeout: 3) {
                            ev.issue("Export flow: Close editor button not found after the setup build")
                        }
                        UI.sleep(1.6)
                        if !UI.tab(app, "Reels") { ev.issue("Tab bar: Reels tab not found") }
                        UI.sleep(1.5)
                        ev.shot("export-reels-with-setup-reel", app: app)
                    } else {
                        ev.issue("Export flow: the setup build did not open the editor")
                        ev.shot("export-setup-no-editor", app: app)
                    }
                } else {
                    ev.issue("Export flow: Build my reel was not enabled for the setup build")
                    ev.shot("export-setup-build-disabled", app: app)
                }
            } else {
                ev.issue("Export flow: Make a reel button not found for the setup build")
            }
        }
        guard UI.tapAny(app, "Open & edit", timeout: 5) else {
            ev.issue("Export flow: no saved reel had an Open & edit button")
            ev.shot("export-no-saved-reel", app: app)
            ev.finish()
            return
        }
        if !UI.waitLabelContains(app, "Editor", timeout: 8) {
            ev.issue("Export flow: Open & edit did not open the editor")
            ev.shot("export-open-failed", app: app)
            ev.finish()
            return
        }
        ev.note("Reopened saved reel; subtitle: \(UI.editorSubtitle(app))")
        UI.sleep(2.5)
        ev.shot("reopened-top", app: app)
        for second in 1...4 {
            UI.sleep(1.0)
            ev.shot("reopened-playback-\(second)", app: app)
        }
        UI.dragUp(app, fraction: 0.42)
        UI.sleep(0.35)
        ev.shot("reopened-scrolled", app: app)
        UI.toTop(app, passes: 4)

        // Template chips inside the editor.
        var foundTemplateRow = false
        for _ in 0..<10 {
            if UI.tapChip(app, "Slow Living") {
                foundTemplateRow = true
                break
            }
            UI.dragUp(app, fraction: 0.4)
        }
        if foundTemplateRow {
            UI.sleep(0.8)
            UI.toTop(app, passes: 2)
            UI.dragUp(app, fraction: 0.4)
            UI.sleep(0.3)
            ev.shot("editor-template-slow-living", app: app)
            ev.note("After switching to Slow Living: \(UI.editorSubtitle(app))")
            if UI.tapChip(app, "City Beat") {
                UI.sleep(0.8)
                ev.shot("editor-template-city-beat", app: app)
                ev.note("After switching to City Beat: \(UI.editorSubtitle(app))")
            }
            if UI.tapChip(app, "Year in Review") {
                UI.sleep(0.8)
                ev.shot("editor-template-year-in-review", app: app)
            }
            if UI.tapChip(app, "Day in a Life") {
                UI.sleep(0.8)
                ev.shot("editor-template-day-in-a-life", app: app)
            }
            if UI.tapChip(app, "Golden Hour") {
                UI.sleep(0.8)
                ev.shot("editor-template-golden-hour", app: app)
            }
        } else {
            ev.issue("Editor: template chip row was not reachable")
            ev.shot("editor-template-missing", app: app)
        }

        // Caption styles.
        var foundCaption = false
        for _ in 0..<8 {
            if app.buttons["Editorial"].exists {
                foundCaption = true
                break
            }
            UI.dragUp(app, fraction: 0.4)
        }
        if foundCaption {
            UI.sleep(0.4)
            ev.shot("editor-caption-card", app: app)
            for style in ["Clean", "Editorial", "Bold", "Editorial"] {
                if UI.tapChip(app, style) {
                    UI.sleep(0.6)
                    ev.shot("editor-caption-\(UI.slug(style))", app: app)
                } else {
                    ev.issue("Editor: caption style chip '\(style)' was not reachable")
                }
            }
        } else {
            ev.issue("Editor: caption style chips were not reachable")
            ev.shot("editor-caption-missing", app: app)
        }

        // Update preview.
        var foundUpdate = false
        for _ in 0..<6 {
            let update = app.buttons["Update preview"].firstMatch
            if update.exists && update.isEnabled && update.isHittable {
                ev.shot("editor-preview-card", app: app)
                update.tap()
                foundUpdate = true
                break
            }
            UI.dragUp(app, fraction: 0.38)
        }
        if foundUpdate {
            let returned = waitForBuildEnd(app, label: "update", maxShots: 40, retap: "Update preview")
            if returned {
                UI.sleep(1.5)
                ev.shot("editor-updated-at-bottom", app: app)
                UI.toTop(app, passes: 4)
                UI.sleep(0.6)
                ev.shot("editor-updated-top", app: app)
                ev.note("After updating the preview: \(UI.editorSubtitle(app))")
                UI.sleep(1.5)
                for second in 1...8 {
                    UI.sleep(1.0)
                    ev.shot("editor-playback-editorial-\(second)", app: app)
                }
            } else {
                ev.issue("Editor: Update preview did not return to the editor")
                ev.shot("editor-update-stuck", app: app)
            }
        } else {
            ev.issue("Editor: Update preview button was not enabled after edits")
            ev.shot("editor-update-missing", app: app)
        }

        // Rebuild with words: 8 photos. The instruction card can sit above or below
        // the current scroll position (after the template chips and playback frames
        // the export card can be at the top with the words card just above it), so
        // look in both directions.
        var foundInstruction = false
        for _ in 0..<6 {
            let input = UI.input(app)
            if input.exists && input.isHittable {
                foundInstruction = true
                break
            }
            UI.dragDown(app, fraction: 0.38)
        }
        if !foundInstruction {
            for _ in 0..<8 {
                let input = UI.input(app)
                if input.exists && input.isHittable {
                    foundInstruction = true
                    break
                }
                UI.dragUp(app, fraction: 0.38)
            }
        }
        if foundInstruction {
            if UI.typeInto(app, text: "8 photos") {
                UI.sleep(0.4)
                ev.shot("editor-instruction-typed", app: app)
                UI.dismissKeyboard(app)
                UI.sleep(0.4)
                ev.shot("editor-instruction-ready", app: app)
                let rebuild = app.buttons["Rebuild with this"].firstMatch
                if rebuild.exists && rebuild.isEnabled && rebuild.isHittable {
                    rebuild.tap()
                    let returned = waitForBuildEnd(app, label: "rebuild", maxShots: 40, retap: "Rebuild with this")
                    if returned {
                        UI.sleep(1.5)
                        UI.toTop(app, passes: 4)
                        UI.sleep(0.5)
                        ev.shot("editor-rebuilt-top", app: app)
                        ev.note("After rebuilding with '8 photos': \(UI.editorSubtitle(app))")
                    } else {
                        ev.issue("Editor: Rebuild with this did not return to the editor")
                        ev.shot("editor-rebuild-stuck", app: app)
                    }
                } else {
                    ev.issue("Editor: Rebuild with this button was not enabled")
                }
            } else {
                ev.issue("Editor: instruction field not usable")
            }
        } else {
            ev.issue("Editor: instruction field was not reachable")
            ev.shot("editor-instruction-missing", app: app)
        }

        // Export: save to Photos and share.
        var foundExport = false
        for _ in 0..<14 {
            let export = app.buttons["Save to Photos & Share"].firstMatch
            if export.exists && export.isHittable {
                foundExport = true
                ev.shot("editor-export-card", app: app)
                if export.isEnabled {
                    export.tap()
                } else {
                    ev.issue("Editor: Save to Photos & Share was disabled while the preview was up to date")
                    ev.shot("editor-export-disabled", app: app)
                }
                break
            }
            UI.dragUp(app, fraction: 0.42)
        }
        if foundExport {
            // Rendering and saving a 1080x1920 video to Photos can take minutes on a
            // busy simulator. Wait for the app's own saved status, or for the share
            // sheet that opens right after the save finishes.
            let savedText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Saved to Photos")).firstMatch
            let sheetClose = app.buttons["Close"].firstMatch
            let deadline = Date().addingTimeInterval(300)
            var saved = false
            while Date() < deadline {
                if savedText.exists || sheetClose.exists { saved = true; break }
                if app.alerts.firstMatch.exists { break }
                UI.sleep(1.0)
            }
            UI.sleep(0.8)
            ev.shot("editor-export-after-save", app: app)
            if saved {
                ev.note("Export saved the video to Photos")
            } else if app.alerts.firstMatch.exists {
                ev.issue("Editor: export alert: \(UI.alertText(app.alerts.firstMatch))")
                _ = UI.tapAlertButton(app, "OK")
            } else {
                ev.issue("Editor: 'Saved to Photos' did not appear after export")
            }
            UI.sleep(2.2)
            ev.shot("share-sheet-first", app: app)
            if !UI.tapAny(app, "Close", timeout: 2) {
                if !UI.tapAny(app, "Done", timeout: 2) { app.swipeDown(); UI.sleep(0.8) }
            }
            UI.sleep(1.2)
            ev.shot("editor-after-share", app: app)
            // The export card with "Saved to Photos" and the "Share again" chip can be
            // below the fold: scroll to it before looking for the chip.
            for _ in 0..<6 where !app.buttons["Share again"].firstMatch.exists {
                UI.dragUp(app, fraction: 0.3)
            }
            if UI.tapAny(app, "Share again", timeout: 2) {
                UI.sleep(2.2)
                ev.shot("share-sheet-again", app: app)
                if !UI.tapAny(app, "Close", timeout: 2) {
                    if !UI.tapAny(app, "Done", timeout: 2) { app.swipeDown(); UI.sleep(0.8) }
                }
                UI.sleep(1.0)
                ev.shot("editor-after-share-again", app: app)
            } else {
                ev.note("Editor: Share again chip was not found")
            }
        } else {
            ev.issue("Editor: export card was not reachable")
            ev.shot("editor-export-missing", app: app)
        }

        // Close the editor, then delete every saved reel through the dialog.
        if !UI.closeEditor(app) {
            ev.issue("Export flow: Close editor button not found")
            app.terminate()
            _ = UI.launch([])
            UI.sleep(2.0)
        }
        UI.sleep(1.2)
        ev.shot("export-editor-closed", app: app)
        if !UI.tab(app, "Reels") { ev.issue("Tab bar: Reels tab not found") }
        UI.sleep(1.5)
        ev.shot("reels-with-saved", app: app)
        if UI.tapAny(app, "Delete", timeout: 3) {
            UI.sleep(1.0)
            ev.shot("reels-delete-confirm", app: app)
            let dialogText = UI.textsContaining(app, "Delete this reel").prefix(2).joined(separator: " | ")
            ev.note("Delete dialog visible text: \(dialogText)")
            if UI.tapAny(app, "Keep it", timeout: 2) {
                UI.sleep(0.8)
                ev.shot("reels-after-keep", app: app)
            } else {
                // iOS 26 may draw the confirmation as a popover bubble without separate
                // accessibility buttons; tap outside it to keep the reel.
                ev.note("Reels: Keep it button not exposed; tapping outside the dialog to keep the reel")
                UI.dismissPopover(app)
                ev.shot("reels-after-keep-popover", app: app)
            }
        } else {
            ev.note("Reels: no Delete button found")
        }
        var guardCount = 0
        while guardCount < 8 {
            guardCount += 1
            let delete = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable })
            guard let delete else { break }
            delete.tap()
            UI.sleep(0.9)
            if guardCount == 1 { ev.shot("reels-delete-dialog-second", app: app) }
            if UI.tapAny(app, "Delete reel", timeout: 2) {
                UI.sleep(1.0)
            } else {
                // iOS 26 may draw the confirmation as a popover bubble that does not
                // expose its destructive button as a separate element.
                ev.note("Reels: Delete reel button not exposed; tapping the destructive bubble")
                UI.tapPopoverDestructive(app)
                UI.sleep(1.3)
                ev.shot("reels-delete-popover-result", app: app)
                let stillThere = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.contains { $0.exists && $0.isHittable }
                if stillThere {
                    ev.issue("Reels: Delete reel confirmation button not found")
                    break
                }
            }
        }
        UI.sleep(0.8)
        ev.shot("reels-final", app: app)
        let emptyAfter = UI.waitLabelContains(app, "No saved reels yet", timeout: 3)
        ev.note("Saved reels empty after deleting all: \(emptyAfter)")
        ev.finish()
    }
}
