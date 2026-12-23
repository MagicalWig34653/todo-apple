import XCTest
@testable import TodoCore

/// The "Today 8 of 12" meter above the tab bar (card 622FE789).
final class DayProgressTests: XCTestCase {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }

    func testCountsDueTodayAndOverdueOpenTasks() {
        let p = DayProgress(items: [(due: day(0), done: true), (due: day(0), done: false), (due: day(-3), done: false),
                                    (due: day(-3), done: true), (due: day(1), done: false), (due: nil, done: true)],
                            now: now, calendar: calendar)
        XCTAssertEqual(p.done, 1)
        XCTAssertEqual(p.total, 3, "due today in any state plus overdue open ones")
    }

    func testFilledTicks() {
        XCTAssertEqual(DayProgress(done: 8, total: 12).filled(of: 36), 24)
        XCTAssertEqual(DayProgress(done: 0, total: 0).filled(of: 36), 0)
        XCTAssertEqual(DayProgress(done: 1, total: 100).filled(of: 36), 1, "a started day is never shown empty")
        XCTAssertEqual(DayProgress(done: 99, total: 100).filled(of: 36), 35, "an unfinished day is never shown full")
    }
}
