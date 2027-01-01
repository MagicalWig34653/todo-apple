import Foundation

/// How far today is: tasks due today (any state) plus overdue ones that are still open.
public struct DayProgress: Equatable, Sendable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) { self.done = done; self.total = total }

    public init(items: [(due: Date?, done: Bool)], now: Date = Date(), calendar: Calendar = .current) {
        var done = 0, total = 0
        for item in items {
            guard let due = item.due else { continue }
            if calendar.isDate(due, inSameDayAs: now) { total += 1; if item.done { done += 1 } }
            else if due < now && !item.done { total += 1 }
        }
        self.init(done: done, total: total)
    }

    /// Filled ticks of `count`; a started day never looks empty, an unfinished one never full.
    public func filled(of count: Int) -> Int {
        guard total > 0, done > 0 else { return 0 }
        if done >= total { return count }
        return min(count - 1, max(1, Int((Double(done) / Double(total) * Double(count)).rounded())))
    }
}
