import XCTest

final class AllTemplatesTests: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testEveryTemplateCardOpensMake() {
        ev.begin("templates")
        let app = UI.launch([])
        UI.ensureAuthorized(app)
        _ = UI.waitForLibraryReady(app)
        if !UI.tab(app, "Templates") { ev.issue("Tab bar: Templates tab not found") }
        UI.sleep(1.0)
        ev.shot("templates-top", app: app)
        let names = ["Golden Hour", "Wanderlust", "Slow Living", "City Beat", "Year in Review", "Good Taste",
                     "Pawfect Days", "Hype Cut", "After Dark", "Clean Canvas", "Main Character", "Day in a Life"]
        for (index, name) in names.enumerated() {
            let slug = UI.slug(name)
            guard UI.scrollToButton(app, prefix: name + ".") else {
                ev.issue("Templates: card '\(name)' was not reachable")
                ev.shot("card-\(slug)-missing", app: app)
                UI.toTop(app, passes: 12)
                continue
            }
            ev.shot("card-\(index + 1)-\(slug)", app: app)
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", name + ".")).firstMatch
            guard UI.safeTap(card) else {
                ev.issue("Templates: card '\(name)' was not hittable")
                continue
            }
            if !UI.waitLabel(app, "What do you want to make?", timeout: 6) {
                ev.shot("card-\(slug)-make-missing", app: app)
                ev.issue("Templates: tapping '\(name)' did not open the Make sheet")
                continue
            }
            UI.sleep(0.9)
            let understood = UI.waitLabel(app, "Understood", timeout: 25)
            if !understood { ev.issue("Make: the '\(name)' prompt was not understood within 25 s") }
            UI.sleep(0.4)
            ev.shot("make-\(slug)-top", app: app)
            let promptValue = (UI.input(app).value as? String) ?? ""
            ev.note("Template '\(name)' prefills the prompt with: '\(promptValue)'")
            if promptValue != name { ev.issue("Make: template '\(name)' prefilled the prompt with '\(promptValue)' instead of the template name") }
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.4)
            ev.shot("make-\(slug)-details", app: app)
            UI.dragUp(app, fraction: 0.5)
            UI.sleep(0.4)
            ev.shot("make-\(slug)-dates", app: app)
            UI.toTop(app, passes: 5)
            if !UI.tap(app, "Close", timeout: 2) {
                ev.issue("Make: Close button not found for '\(name)'")
                app.swipeDown()
                UI.sleep(0.9)
            }
            UI.sleep(0.5)
            ev.shot("templates-after-\(slug)", app: app)
        }
        if UI.tab(app, "Reels") {
            UI.sleep(0.8)
            ev.shot("reels-after-template-tour", app: app)
        }
        ev.finish()
    }
}
