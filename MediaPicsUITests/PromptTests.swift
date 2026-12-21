import XCTest

/// Prompt parsing shard: typed counts, ranges, orientation, dates, places, people,
/// subjects, mood and the QUANTITY and ORIENTATION chips next to the prompt box.
final class PromptTests: MediaPicsUITestCase {
    private let prompts: [String] = [
        "make an album of 30-50 pictures of my 2026 year",
        "30 photos of my 2026 year",
        "40 pictures of my 2026 year",
        "50 photos from 2026",
        "30-50 photos",
        "30 to 50 photos of this year",
        "40 beach photos from summer 2025",
        "30 portrait photos",
        "30 photos in landscape orientation",
        "30 square photos",
        "30 photos, any orientation",
        "30 photos of my dog, no people",
        "40 photos of only people",
        "30 selfies only",
        "30 group photos with friends",
        "50 food photos, no animals",
        "40 night photos of my city",
        "30 cozy photos of my cat",
        "30 warm golden photos",
        "40 photos from last year",
        "40 photos from last month",
        "30 photos from July",
        "the best 50 pictures of my trip to Martinique",
        "30 mountain photos in portrait",
        "40 photos of only food",
        "30 architecture photos",
        "30 photos, no food, no people",
        "25 photos of my garden in spring",
        "60 photos with friends in landscape",
        "make an album called Beach Days with 30 photos",
        "15 portraits of my family",
        "35 photos, no faces"
    ]

    func testPromptsAndControls() {
        let app = openGallery(shard: "prompts")
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)

        // Every typed prompt must be read: the Understood line shows the count, the
        // orientation and the other words.
        for (index, text) in prompts.enumerated() {
            let label = String(format: "p%02d", index + 1)
            UI.setPrompt(app, text)
            UI.sleep(0.5)
            let understood = app.staticTexts["Understood"].firstMatch
            if understood.waitForExistence(timeout: 4) {
                ev.shot("\(label)-understood", app: app)
                if index % 4 == 0 {
                    UI.dragUp(app, fraction: 0.35)
                    UI.sleep(0.35)
                    ev.shot("\(label)-controls", app: app)
                    UI.dragDown(app, fraction: 0.45)
                    UI.sleep(0.3)
                }
            } else {
                ev.shot("\(label)-not-understood", app: app)
                ev.issue("Prompt \(index + 1) '\(text)' did not show the Understood line")
            }
        }

        // Clear the prompt and tap every QUANTITY chip twice (selected then unselected via another).
        let clear = app.buttons["Clear prompt"].firstMatch
        if clear.exists && clear.isHittable { clear.tap() }
        UI.sleep(0.5)
        ev.shot("controls-prompt-cleared", app: app)
        UI.toTop(app, passes: 4)
        for chip in ["30 photos", "40 photos", "50 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.45)
                ev.shot("controls-quantity-\(UI.slug(chip))", app: app)
            } else {
                ev.shot("controls-quantity-missing-\(UI.slug(chip))", app: app)
                ev.issue("Quantity chip '\(chip)' not found")
            }
        }
        // Tap the same chip again to confirm the selected state holds.
        for chip in ["30 photos", "30-50 photos"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.45)
                ev.shot("controls-quantity-again-\(UI.slug(chip))", app: app)
            }
        }
        // Every ORIENTATION chip.
        for chip in ["Portrait", "Landscape", "Square", "Any"] {
            if UI.tapChip(app, chip) {
                UI.sleep(0.45)
                ev.shot("controls-orientation-\(UI.slug(chip))", app: app)
            } else {
                ev.shot("controls-orientation-missing-\(UI.slug(chip))", app: app)
                ev.issue("Orientation chip '\(chip)' not found")
            }
        }
        // A typed prompt updates the chips, and a chip tap overrides the typed count.
        UI.setPrompt(app, "40 portrait photos of my 2026 year")
        UI.sleep(0.6)
        ev.shot("controls-typed-40-portrait", app: app)
        if UI.tapChip(app, "50 photos") {
            UI.sleep(0.45)
            ev.shot("controls-tapped-50-over-typed-40", app: app)
        }
        // Keyboard open state with the understood line above the chips.
        let field = app.textFields["mediapics.prompt"].firstMatch
        if field.exists {
            UI.focusForTyping(app, field)
            UI.sleep(0.5)
            ev.shot("controls-keyboard-open", app: app)
            UI.dismissKeyboard(app)
            UI.sleep(0.4)
            ev.shot("controls-keyboard-closed", app: app)
        }
        // The AI album button is ready when the prompt and the gate allow it.
        let build = app.buttons["mediapics.aiAlbum"].firstMatch
        if !build.isHittable { _ = UI.scrollIntoView(app, build) }
        UI.sleep(0.4)
        ev.shot("controls-ai-album-ready", app: app)
        if build.exists && build.isEnabled && build.isHittable {
            build.tap()
            let close = app.buttons["Close album"].firstMatch
            if close.waitForExistence(timeout: 25) {
                UI.sleep(1.3)
                ev.shot("controls-album-from-50-typed", app: app)
                closeAlbum(app, label: "controls")
            } else {
                ev.shot("controls-album-not-opened", app: app)
                ev.issue("prompts: AI album did not open from the typed prompt")
            }
        } else {
            ev.issue("prompts: AI album was not enabled for a valid prompt")
        }
        ev.finish()
    }
}
