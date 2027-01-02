import SwiftUI

// Small pieces the app and the share extension both use (card 2ED1127F).

extension Color {
    static let brand = Color("Brand")
    /// Foreground on solid `brand` surfaces (white on light, near-black on the lighter dark-mode brand; at least 4.5:1).
    static let onBrand = Color("OnBrand")
    /// Secondary text with at least 4.5:1 contrast (the system secondary label is about 3.4:1 on white).
    static let textSecondary = Color("TextSecondary")
    static let dueOverdue = Color("DueOverdue")
    static let dueToday = Color("DueToday")
    static let dueTomorrow = Color("DueTomorrow")
}

// MARK: Dates

enum DueStyle {
    case overdue, today, tomorrow, later

    var color: Color {
        switch self {
        case .overdue: .dueOverdue
        case .today: .dueToday
        case .tomorrow: .dueTomorrow
        case .later: Color.textSecondary
        }
    }
}

/// The app's "now" for due-date defaults. Debug builds can pin the time of day on the current calendar day with
/// `TODO_DEBUG_NOW=HH:mm`, or a whole moment with `yyyy-MM-dd HH:mm` (UI tests must not depend on the real time of day); release builds always use the system clock.
enum AppClock {
    static var now: Date {
        #if DEBUG
        if let text = ProcessInfo.processInfo.environment["TODO_DEBUG_NOW"] {
            let words = text.split(separator: " ")
            let parts = (words.last ?? "").split(separator: ":").compactMap { Int($0) }
            let date = words.count == 2 ? words[0].split(separator: "-").compactMap { Int($0) } : []
            let day = date.count == 3 ? Calendar.current.date(from: DateComponents(year: date[0], month: date[1], day: date[2])) : nil
            if parts.count == 2, let pinned = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day ?? Date()) {
                return pinned
            }
        }
        #endif
        return Date()
    }
}

enum DueFormat {
    static func style(_ date: Date, now: Date = AppClock.now, calendar: Calendar = .current) -> DueStyle {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        if day < today { return .overdue }
        if day == today { return .today }
        if calendar.date(byAdding: .day, value: 1, to: today) == day { return .tomorrow }
        return .later
    }

    static func hasTime(_ date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0
    }

    /// "Heute", "Morgen", weekday within a week, otherwise "28. Okt."; the time is appended when set.
    static func text(_ date: Date, now: Date = AppClock.now, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let diff = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        var base: String
        switch diff {
        case 0: base = String(localized: "due.today")
        case 1: base = String(localized: "due.tomorrow")
        case -1: base = String(localized: "due.yesterday")
        case 2...6: base = date.formatted(.dateTime.weekday(.wide))
        default:
            base = calendar.isDate(date, equalTo: now, toGranularity: .year)
                ? date.formatted(.dateTime.day().month(.abbreviated))
                : date.formatted(.dateTime.day().month(.abbreviated).year())
        }
        if hasTime(date, calendar: calendar) { base += " " + date.formatted(.dateTime.hour().minute()) }
        return base
    }

    static func startOfToday(_ calendar: Calendar = .current) -> Date { calendar.startOfDay(for: AppClock.now) }

    /// Next Saturday at 09:00 (today if it is Saturday already and before 09:00 is not special-cased).
    static func weekend(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        var c = DateComponents(); c.weekday = 7
        let sat = calendar.nextDate(after: calendar.startOfDay(for: now).addingTimeInterval(-1), matching: c, matchingPolicy: .nextTime) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: sat) ?? sat
    }

    static func nextWeek(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        var c = DateComponents(); c.weekday = 2
        let mon = calendar.nextDate(after: now, matching: c, matchingPolicy: .nextTime) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: mon) ?? mon
    }

    static func tomorrow(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        let d = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d
    }

    /// Today at 17:00, or one hour from now if that has passed; never later than 23:59 today, so "Heute" stays today
    /// when it is late in the evening (now + 1 h would be tomorrow).
    static func today(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        let t = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: now) ?? now
        if t > now { return t }
        let later = calendar.date(byAdding: .hour, value: 1, to: now) ?? now
        guard !calendar.isDate(later, inSameDayAs: now) else { return later }
        return calendar.date(bySettingHour: 23, minute: 59, second: 0, of: now) ?? now
    }
}

/// Due presets every "schedule" place offers, in menu order.
enum DuePreset: CaseIterable, Identifiable {
    case today, tomorrow, weekend, nextWeek

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .today: "due.today"
        case .tomorrow: "due.tomorrow"
        case .weekend: "due.weekend"
        case .nextWeek: "due.nextWeek"
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .tomorrow: "sunrise"
        case .weekend: "sofa"
        case .nextWeek: "calendar.badge.plus"
        }
    }

    var date: Date { date(now: AppClock.now) }

    func date(now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .today: DueFormat.today(calendar: calendar, now: now)
        case .tomorrow: DueFormat.tomorrow(calendar: calendar, now: now)
        case .weekend: DueFormat.weekend(calendar: calendar, now: now)
        case .nextWeek: DueFormat.nextWeek(calendar: calendar, now: now)
        }
    }

    /// The preset shown as selected for `due`, at most one: the tapped chip (`picked`), else the first whose day matches a
    /// date without a time or with the preset's own time. An own time stays a custom date.
    static func highlighted(for due: Date?, picked: DuePreset?, now: Date = AppClock.now, calendar: Calendar = .current) -> [DuePreset] {
        guard let due else { return [] }
        if let picked { return [picked] }
        let match = allCases.first {
            let date = $0.date(now: now, calendar: calendar)
            return calendar.isDate(date, inSameDayAs: due)
                && (!DueFormat.hasTime(due, calendar: calendar)
                    || calendar.dateComponents([.hour, .minute], from: date) == calendar.dateComponents([.hour, .minute], from: due))
        }
        return match.map { [$0] } ?? []
    }
}

/// Spacing scale (points). Use these instead of literals so rhythm stays consistent.
enum Space {
    static let xxs: CGFloat = 2, xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32
    /// Horizontal page margin on compact width; use `pageMargins()` so regular width gets `pageRegular`.
    static let page: CGFloat = 16
    static let pageRegular: CGFloat = 24
    /// Upper bound of the readable content column on iPad and Mac.
    static let readableMax: CGFloat = 680
}

// MARK: Flow layout (option buttons wrap onto several lines)

struct FlowLayout: Layout {
    var spacing: CGFloat = Space.s

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // The bounds are the width reported above after pixel rounding, which can be a hair short: without this slack the
        // last item moves to a row that is not part of the height and runs into what follows.
        let result = arrange(width: bounds.width + 0.5, subviews: subviews)
        for (i, origin) in result.origins.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                              proposal: ProposedViewSize(result.sizes[i]))
        }
    }

    /// Every child is measured with the available width as its proposal, so long labels wrap (or truncate) inside the
    /// row instead of growing to their one-line width and running off the screen.
    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint], sizes: [CGSize]) {
        var origins: [CGPoint] = [], sizes: [CGSize] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxWidth: CGFloat = 0
        let limit = width.isFinite ? width : nil
        for view in subviews {
            var size = view.sizeThatFits(ProposedViewSize(width: limit, height: nil))
            if let limit { size.width = min(size.width, limit) }
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y)); sizes.append(size)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxWidth = max(maxWidth, x - spacing)
        }
        return (CGSize(width: min(maxWidth, width.isFinite ? width : maxWidth), height: y + rowHeight), origins, sizes)
    }
}
