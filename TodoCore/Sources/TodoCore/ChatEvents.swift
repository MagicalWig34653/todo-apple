import Foundation

/// Event lines between the messages of the project chat (concept 8085EBED §10.3), the same rules as `eventLine` and
/// `timeline` of the PWA (`web/src/lib/chat.ts`). Source: `GET /v1/activity`, no new storage.
public enum ChatEvents {
    /// The activity kinds that are asked for; every other kind is not a chat event.
    public static let kinds = ["review.requested", "question.asked", "task.status_changed"]

    /// One calm line for review asked, question asked and card done; nil for every other kind. `done`: the card is done now.
    public static func line(_ item: ActivityItem, done: Bool = false) -> String? {
        let what: String
        switch item.kind {
        case "review.requested": what = "hat ein Review angefragt"
        case "question.asked": what = "hat eine Rückfrage gestellt"
        case "task.status_changed" where done: what = "hat die Karte erledigt"
        default: return nil
        }
        let who = ChatWording.askerName(type: item.actorType, label: nil, name: item.actorName)
        let title = item.taskTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "\(who) \(what): \(title.isEmpty ? "Karte ohne Zugriff" : "#\(title)")"
    }

    /// Messages and event lines in time order; on a tie the message comes first.
    public static func timeline(messages: [ChatMessage], events: [ActivityItem], doneTasks: Set<UUID> = []) -> [ChatTimelineEntry] {
        var all: [ChatTimelineEntry] = messages.map { .message($0) }
        // A card passes several status changes (take over, review, accept); only the newest one made it done.
        var newest: [UUID: ActivityItem] = [:]
        for e in events where e.kind == "task.status_changed" {
            guard let task = e.taskID else { continue }
            if let known = newest[task], (known.createdAt ?? .distantPast, known.sequence) >= (e.createdAt ?? .distantPast, e.sequence) { continue }
            newest[task] = e
        }
        for e in events {
            let done = e.taskID.map { doneTasks.contains($0) && newest[$0]?.id == e.id } ?? false
            guard let text = line(e, done: done) else { continue }
            all.append(.event(id: e.id, text: text, at: e.createdAt))
        }
        return all.enumerated().sorted { a, b in
            let (ta, tb) = (a.element.at, b.element.at)
            if ta != tb { return ta < tb }
            if a.element.isMessage != b.element.isMessage { return a.element.isMessage }
            return a.offset < b.offset
        }.map(\.element)
    }
}

public enum ChatTimelineEntry: Sendable, Equatable, Identifiable {
    case message(ChatMessage)
    case event(id: UUID, text: String, at: Date?)

    public var id: String {
        switch self {
        case .message(let m): m.id.uuidString
        case .event(let id, _, _): "event:\(id.uuidString)"
        }
    }

    /// Missing times sort first, like `Date.parse(...) || 0` in the PWA.
    var at: Date {
        switch self {
        case .message(let m): m.createdAt ?? .distantPast
        case .event(_, _, let at): at ?? .distantPast
        }
    }

    var isMessage: Bool { if case .message = self { true } else { false } }
}
