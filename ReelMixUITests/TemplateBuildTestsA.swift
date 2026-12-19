import XCTest

final class TemplateBuildTestsA: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testBuildsTemplatesA() {
        ev.begin("tpl-a")
        let names = ["Golden Hour", "Wanderlust", "Slow Living", "City Beat", "Year in Review", "Good Taste"]
        TemplateBuildRunner.run(names, ev: ev)
        ev.finish()
    }
}
