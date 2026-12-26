import XCTest
@testable import TodoCore

/// Card C5E985D4: "Für mich" must not appear and vanish again while the rest of the page is still on its way.
final class ForMeSectionRuleTests: XCTestCase {
    private func shows(empty: Bool = true, requests: Bool = false, feedLoaded: Bool = true, others: Bool = false) -> Bool {
        ForMe.showsSection(isEmpty: empty, hasRequests: requests, feedLoaded: feedLoaded, hasOtherWaiting: others)
    }

    func testNothingWaitsIsNotClaimedBeforeTheFeedIsKnown() {
        XCTAssertFalse(shows(feedLoaded: false))
    }

    func testNothingWaitsStandsOnceNothingElseWaits() {
        XCTAssertTrue(shows())
    }

    func testNothingWaitsStaysAwayWhileSomethingElseWaits() {
        XCTAssertFalse(shows(others: true))
    }

    func testOwnEntriesAndRequestsAlwaysShow() {
        XCTAssertTrue(shows(empty: false, feedLoaded: false, others: true))
        XCTAssertTrue(shows(requests: true, feedLoaded: false, others: true))
    }
}
