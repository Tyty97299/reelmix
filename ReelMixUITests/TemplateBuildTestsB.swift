import XCTest

final class TemplateBuildTestsB: XCTestCase {
    private let ev = Evidence.shared

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testBuildsTemplatesB() {
        ev.begin("tpl-b")
        let names = ["Pawfect Days", "Hype Cut", "After Dark", "Clean Canvas", "Main Character", "Day in a Life"]
        TemplateBuildRunner.run(names, ev: ev)
        ev.finish()
    }
}
