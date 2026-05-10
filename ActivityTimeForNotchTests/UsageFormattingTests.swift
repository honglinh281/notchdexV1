import XCTest

final class UsageFormattingTests: XCTestCase {
    func testShortDurationFormatting() {
        XCTAssertEqual(ActivityDurationFormatter.short(0), "0m")
        XCTAssertEqual(ActivityDurationFormatter.short(15 * 60), "15m")
        XCTAssertEqual(ActivityDurationFormatter.short((1 * 3600) + (35 * 60)), "1h 35m")
        XCTAssertEqual(ActivityDurationFormatter.short((17 * 3600) + (21 * 60)), "17h 21m")
    }

    func testSkeletonWidthUsesTotalUsage() {
        XCTAssertEqual(ActivityMetrics.skeletonWidth(itemDuration: 50, totalUsage: 100, availableWidth: 200), 100)
        XCTAssertEqual(ActivityMetrics.skeletonWidth(itemDuration: 50, totalUsage: 0, availableWidth: 200), 0)
        XCTAssertEqual(ActivityMetrics.skeletonWidth(itemDuration: 150, totalUsage: 100, availableWidth: 200), 200)
    }

    func testDomainNormalization() {
        XCTAssertEqual(WebsiteDomainNormalizer.domain(from: "https://www.youtube.com/watch?v=123"), "youtube.com")
        XCTAssertEqual(WebsiteDomainNormalizer.domain(from: "facebook.com/profile"), "facebook.com")
        XCTAssertNil(WebsiteDomainNormalizer.domain(from: nil))
        XCTAssertNil(WebsiteDomainNormalizer.domain(from: ""))
    }
}
