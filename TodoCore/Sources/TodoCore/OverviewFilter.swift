import Foundation

// MARK: Overview filter (docs/UEBERBLICK-FILTER.md)

/// Narrows the already loaded cards of a project overview. All dimensions combine with AND; changing one never loads anything.
public struct OverviewFilter: Sendable, Equatable {
    public enum Who: Sendable, Equatable, Hashable { case mine, nobody, person(UUID), agent(String) }
    public enum Due: String, Sendable, CaseIterable { case overdue, today, week, none }
    public enum Dimension: Sendable, Equatable { case who, milestone, due }

    public var who: Who?
    public var status: String?
    public var labelID: UUID?
    public var milestoneID: UUID?
    public var due: Due?
    public var text: String

    public init(who: Who? = nil, status: String? = nil, labelID: UUID? = nil, milestoneID: UUID? = nil, due: Due? = nil, text: String = "") {
        self.who = who; self.status = status; self.labelID = labelID; self.milestoneID = milestoneID; self.due = due; self.text = text
    }

    private var needle: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// How many of the five menus (who, status, label, milestone, due) are set; the text has its own visible field.
    public var menuCount: Int { [who != nil, status != nil, labelID != nil, milestoneID != nil, due != nil].filter { $0 }.count }
    public var isActive: Bool { who != nil || status != nil || labelID != nil || milestoneID != nil || due != nil || !needle.isEmpty }

    /// What the filter needs to know about one card.
    public struct Facts: Sendable {
        public let taskID: UUID
        public let assigneeID: UUID?
        public let agent: String?
        public let status: String
        public let labelIDs: Set<UUID>
        public let due: Date?
        /// Title, description and project name, searched one by one (like the server's saved filters).
        public let text: [String]

        public init(taskID: UUID, assigneeID: UUID?, agent: String?, status: String, labelIDs: Set<UUID>, due: Date?, text: [String]) {
            self.taskID = taskID; self.assigneeID = assigneeID; self.agent = agent; self.status = status
            self.labelIDs = labelIDs; self.due = due; self.text = text
        }
    }

    public func matches(_ f: Facts, me: UUID?, milestoneTasks: Set<UUID>, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch who {
        case .mine: if me == nil || f.assigneeID != me { return false }
        case .nobody: if f.assigneeID != nil || f.agent != nil { return false }
        case .person(let id): if f.assigneeID != id { return false }
        case .agent(let name): if f.agent != name { return false }
        case nil: break
        }
        if let status, f.status != status { return false }
        if let labelID, !f.labelIDs.contains(labelID) { return false }
        if milestoneID != nil, !milestoneTasks.contains(f.taskID) { return false }
        if let due {
            let start = calendar.startOfDay(for: now)
            switch due {
            case .none: if f.due != nil { return false }
            case .overdue: guard let d = f.due, d < now else { return false }
            case .today: guard let d = f.due, calendar.isDate(d, inSameDayAs: now) else { return false }
            case .week:
                guard let d = f.due, let end = calendar.date(byAdding: .day, value: 7, to: start), d >= start, d < end else { return false }
            }
        }
        let q = needle
        if !q.isEmpty, !f.text.contains(where: { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }) { return false }
        return true
    }

    // MARK: Saved filters

    /// The part a saved filter of the server can hold; nil when there is nothing of that kind to save.
    public func savableCriteria(projectID: UUID?) -> SavedFilterCriteria? {
        if needle.isEmpty && status == nil && labelID == nil { return nil }
        return SavedFilterCriteria(q: needle.isEmpty ? nil : needle, projectID: projectID, labelID: labelID, status: status)
    }

    /// Active dimensions the server cannot store (they stay on this device only while the app runs).
    public var unsavedDimensions: [Dimension] {
        var out: [Dimension] = []
        if who != nil { out.append(.who) }
        if milestoneID != nil { out.append(.milestone) }
        if due != nil { out.append(.due) }
        return out
    }

    public init(_ criteria: SavedFilterCriteria) {
        self.init(status: criteria.status, labelID: criteria.labelID, text: criteria.q ?? "")
    }
}

extension Array where Element == CommandLaneColumn {
    /// Same lanes in the same order, holding only the matching cards; the count follows the hits.
    public func filtered(_ isHit: (CommandCard) -> Bool) -> [CommandLaneColumn] {
        map {
            let cards = $0.cards.filter(isHit)
            return CommandLaneColumn(key: $0.key, title: $0.title, count: cards.count, truncated: $0.truncated, cards: cards)
        }
    }
}

// MARK: Saved filters of the account (contracts/discovery.yaml, `/v1/filters`)

public struct SavedFilterCriteria: Codable, Sendable, Equatable {
    public var q: String?
    public var projectID: UUID?
    public var labelID: UUID?
    public var status: String?
    public init(q: String? = nil, projectID: UUID? = nil, labelID: UUID? = nil, status: String? = nil) {
        self.q = q; self.projectID = projectID; self.labelID = labelID; self.status = status
    }
}

public struct SavedFilter: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let version: Int
    public let criteria: SavedFilterCriteria
    public init(id: UUID, name: String, version: Int, criteria: SavedFilterCriteria) {
        self.id = id; self.name = name; self.version = version; self.criteria = criteria
    }
}

private struct FilterBody: Encodable { let name: String; let criteria: SavedFilterCriteria }

extension APIClient {
    public func savedFilters() async throws -> [SavedFilter] {
        let page: Page<SavedFilter> = try await send("GET", "v1/filters", query: Self.paging(100, nil))
        return page.items
    }

    public func createFilter(name: String, criteria: SavedFilterCriteria) async throws -> SavedFilter {
        try await send("POST", "v1/filters", body: FilterBody(name: name, criteria: criteria))
    }

    public func deleteFilter(_ id: UUID) async throws {
        try await sendNoContent("DELETE", "v1/filters/\(id.uuidString)")
    }
}
