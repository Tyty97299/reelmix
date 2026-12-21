import XCTest

final class LayoutBigTextTests: LayoutUITestCase {
    func testLayoutLargeText() {
        runLayoutTour(shard: "bigtext", label: "bigtext")
    }
}
