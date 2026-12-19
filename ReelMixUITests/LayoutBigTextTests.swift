import XCTest

final class LayoutBigTextTests: LayoutUITestCase {
    func testLayoutLargeText() {
        runLayoutTour(shard: "bigtext",
                      arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"],
                      rotate: false,
                      label: "bigtext")
    }
}
