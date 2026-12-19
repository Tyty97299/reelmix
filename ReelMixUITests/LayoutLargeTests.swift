import XCTest

final class LayoutLargeTests: LayoutUITestCase {
    func testLayoutLarge() {
        runLayoutTour(shard: "large", arguments: [], rotate: false, label: "large")
    }
}
