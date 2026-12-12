import Foundation

/// Audit timestamps ("erstellt", "gestellt", "beantwortet", ...) show the exact moment in Berlin time, whatever the device
/// zone or locale is. Same shape as the PWA tooltip: `22.11.2026, 10:18:17 MEZ` (summer: MESZ), never a technical `GMT+1`.
/// The zone name tells the two 02:30 of the autumn clock change apart. The relative text next to it comes from the system formatter.
public enum AuditTime {
    public static let zone = TimeZone(identifier: "Europe/Berlin") ?? .gmt

    public static func exact(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = "dd.MM.yyyy, HH:mm:ss"
        return "\(f.string(from: date)) \(zone.secondsFromGMT(for: date) >= 7200 ? "MESZ" : "MEZ")"
    }

    /// Board card: "geändert" only shows when the card changed at least a second after it was created (PWA `TaskTimes`).
    public static func showsChange(created: Date?, updated: Date?) -> Bool {
        guard let created, let updated else { return false }
        return updated.timeIntervalSince(created) >= 1
    }
}

extension TaskContext {
    /// With a question or review on the card the task's own times read "Aufgabe erstellt" / "Aufgabe zuletzt geändert".
    public var namesTaskTimes: Bool { hasVisibleQuestions || review != nil }

    /// Questions the agent area lists: open ones, then answered ones. Withdrawn questions are never shown (PWA `CardDetailBody`),
    /// so they must not count for the card's content or its time labels either.
    public var visibleQuestions: [Question] { questions.filter(\.isOpen) + answeredQuestions }
    public var hasVisibleQuestions: Bool { !visibleQuestions.isEmpty }

    /// Answered questions in the order they were answered.
    public var answeredQuestions: [Question] {
        questions.filter { $0.state == "answered" }.sorted { ($0.answeredAt ?? .distantPast) < ($1.answeredAt ?? .distantPast) }
    }
}
