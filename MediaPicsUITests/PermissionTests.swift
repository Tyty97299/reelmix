import XCTest

/// Permission shard: first-run prompt, the system photo alert, full access, relaunch
/// without a second alert, and the access state in Settings.
final class PermissionTests: MediaPicsUITestCase {
    func testPhotoPermissionStates() {
        ev.begin("perm")
        let app = UI.launch()
        UI.sleep(2.4)
        ev.shot("perm-first-run", app: app)

        let allow = app.buttons["Allow Photo Access"].firstMatch
        if allow.waitForExistence(timeout: 8) {
            ev.shot("perm-permission-card", app: app)
            if !allow.isHittable { _ = UI.scrollIntoView(app, allow) }
            ev.shot("perm-before-tap-allow", app: app)
            if allow.exists && allow.isHittable { allow.tap() }
            UI.sleep(2.0)
            ev.shot("perm-system-alert", app: app, treeApp: UI.springboard)
            let tapped = UI.answerPhotoAlert(allow: true, app: app, timeout: 90)
            ev.log("Permission alert button tapped: \(tapped.isEmpty ? "NONE" : tapped)")
            UI.sleep(1.5)
            ev.shot("perm-after-allow", app: app)
        } else {
            ev.shot("perm-already-authorized", app: app)
            ev.note("Photo access was already decided on this simulator")
        }

        if UI.waitForTaggingReady(app, timeout: 480) {
            UI.sleep(0.8)
            ev.shot("perm-gallery-ready", app: app)
        } else {
            ev.shot("perm-tagging-not-ready", app: app)
            ev.issue("perm: tagging did not finish after granting access")
        }

        // The Settings library card reports the real access state.
        if UI.tab(app, "Settings") {
            UI.sleep(0.9)
            ev.shot("perm-settings-top", app: app)
            UI.dragUp(app, fraction: 0.38)
            UI.sleep(0.4)
            ev.shot("perm-settings-access", app: app)
            if UI.tapChip(app, "Dark") {
                UI.sleep(0.7)
                ev.shot("perm-appearance-dark", app: app)
            }
            if UI.tapChip(app, "System") {
                UI.sleep(0.7)
                ev.shot("perm-appearance-system", app: app)
            }
            _ = UI.tab(app, "Albums")
            UI.sleep(0.8)
        }

        // Relaunch: access is remembered, no alert comes back, the index is kept.
        app.terminate()
        UI.sleep(1.2)
        app.launch()
        UI.sleep(3.0)
        ev.shot("perm-relaunch-gallery", app: app)
        if app.buttons["Allow Photo Access"].exists {
            ev.shot("perm-relaunch-alert-again", app: app)
            ev.issue("perm: the Allow Photo Access card showed again after access was granted")
        }
        if UI.waitForTaggingReady(app, timeout: 30) {
            ev.shot("perm-relaunch-ready", app: app)
        } else {
            ev.shot("perm-relaunch-not-ready", app: app)
            ev.issue("perm: the library was not ready after relaunch")
        }

        // A short album flow with access already granted.
        UI.toTop(app, passes: 5)
        UI.sleep(0.4)
        if makeAlbum(app, prompt: "30 photos of my 2026 year", label: "perm") {
            _ = openPhoto(app, number: 1, label: "perm")
            closeViewer(app, label: "perm")
            closeAlbum(app, label: "perm")
        }
        ev.finish()
    }
}
