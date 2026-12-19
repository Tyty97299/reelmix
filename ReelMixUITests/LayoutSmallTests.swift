import XCTest

final class LayoutSmallTests: LayoutUITestCase {
    func testLayoutSmall() {
        runLayoutTour(shard: "small", arguments: [], rotate: false, label: "small")
    }
}
