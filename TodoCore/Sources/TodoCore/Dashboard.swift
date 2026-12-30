import Foundation

// The start page of the web app (card 6D4BB1C9 there, 0D43EA32 here): numbers of `GET /v1/command-center?dashboard=true`,
// the widget layout in the preferences document and the arithmetic of its chart (`web/src/lib/dashboard.ts`).

// MARK: Numbers

public struct DashboardNumbers: Decodable, Sendable, Equatable {
    public struct Task: Decodable, Sendable, Equatable, Identifiable {
        public let taskID: UUID
        public let title: String
        public let projectID: UUID
        public let projectName: String
        public let dueAt: Date?
        public let overdue: Bool
        public let inProgress: Bool
        public var id: UUID { taskID }
    }

    public struct Project: Decodable, Sendable, Equatable, Identifiable {
        public let projectID: UUID
        public let name: String
        public let done: Int
        public let total: Int
        public let onSchedule: Bool
        public let stale: Bool
        public let daysLate: Int?
        public var id: UUID { projectID }
        public var percent: Int { total > 0 ? Int((Double(done) / Double(total) * 100).rounded()) : 0 }
    }

    public struct Milestone: Decodable, Sendable, Equatable {
        public let milestoneID: UUID
        public let projectID: UUID
        public let projectName: String
        public let title: String
        public let dueAt: Date
        public let done: Int
        public let total: Int
        public let daysLeft: Int
        public var percent: Int { total > 0 ? Int((Double(done) / Double(total) * 100).rounded()) : 0 }
    }

    public struct Week: Decodable, Sendable, Equatable {
        public let total: Int
        public let tasks: [Task]
    }

    public let open: Int
    public let inProgress: Int
    public let done: Int
    public let overdue: Int
    public let nextOpen: [Task]
    public let projects: [Project]
    public let dueThisWeek: Week
    public let nextMilestone: Milestone?
    /// Empty on older servers, like the two below.
    public let donePerDay: [Int]
    public let latePerDay: [Int]
    public let plannedPerDay: [Int]

    private enum Keys: String, CodingKey { case open, inProgress, done, overdue, nextOpen, projects, dueThisWeek, nextMilestone, donePerDay, latePerDay, plannedPerDay }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        open = try c.decode(Int.self, forKey: .open)
        inProgress = try c.decode(Int.self, forKey: .inProgress)
        done = try c.decode(Int.self, forKey: .done)
        overdue = try c.decode(Int.self, forKey: .overdue)
        nextOpen = try c.decode([Task].self, forKey: .nextOpen)
        projects = try c.decode([Project].self, forKey: .projects)
        dueThisWeek = try c.decode(Week.self, forKey: .dueThisWeek)
        nextMilestone = try c.decodeIfPresent(Milestone.self, forKey: .nextMilestone)
        donePerDay = try c.decodeIfPresent([Int].self, forKey: .donePerDay) ?? []
        latePerDay = try c.decodeIfPresent([Int].self, forKey: .latePerDay) ?? []
        plannedPerDay = try c.decodeIfPresent([Int].self, forKey: .plannedPerDay) ?? []
    }
}

public struct DashboardCenter: Sendable, Equatable {
    /// Nil on a server without the start page numbers.
    public let numbers: DashboardNumbers?
    public let activeAgents: Int
    /// Projects with a question or review that concerns this account.
    public let waitingProjects: Set<UUID>
}

// MARK: Widgets

public enum DashboardWidgetID: String, CaseIterable, Sendable {
    case openTasks, projects, forYou, utilization, flow, dueThisWeek, activity, nextDone
}

public enum DashboardWidgetSize: String, CaseIterable, Sendable { case small, medium, large }

public struct WidgetPlacement: Sendable, Equatable, Identifiable {
    public var id: DashboardWidgetID
    public var visible: Bool
    public var size: DashboardWidgetSize

    public init(id: DashboardWidgetID, visible: Bool, size: DashboardWidgetSize) { self.id = id; self.visible = visible; self.size = size }
}

public struct StoredWidget: Codable, Sendable, Equatable {
    public let id: String
    public let visible: Bool
    public let size: String

    public init(id: String, visible: Bool, size: String) { self.id = id; self.visible = visible; self.size = size }
}

public enum DashboardLayout {
    public static let standard: [WidgetPlacement] = {
        let order: [(DashboardWidgetID, DashboardWidgetSize)] = [
            (.openTasks, .large), (.projects, .medium), (.forYou, .small), (.nextDone, .small), (.dueThisWeek, .small),
            (.activity, .small), (.utilization, .small), (.flow, .large),
        ]
        return order.map { WidgetPlacement(id: $0.0, visible: true, size: $0.1) }
    }()

    /// Stored layout first (unknown entries dropped), widgets it does not name yet at the end with their defaults.
    public static func merge(_ stored: [StoredWidget]?) -> [WidgetPlacement] {
        var result: [WidgetPlacement] = []
        for widget in stored ?? [] {
            guard let id = DashboardWidgetID(rawValue: widget.id), !result.contains(where: { $0.id == id }) else { continue }
            result.append(WidgetPlacement(id: id, visible: widget.visible, size: DashboardWidgetSize(rawValue: widget.size) ?? .small))
        }
        return result + standard.filter { d in !result.contains { $0.id == d.id } }
    }

    public static func move(_ layout: [WidgetPlacement], _ id: DashboardWidgetID, by step: Int) -> [WidgetPlacement] {
        guard let from = layout.firstIndex(where: { $0.id == id }), layout.indices.contains(from + step) else { return layout }
        var next = layout
        next.swapAt(from, from + step)
        return next
    }

    public static func resize(_ layout: [WidgetPlacement], _ id: DashboardWidgetID, to size: DashboardWidgetSize) -> [WidgetPlacement] {
        layout.map { var w = $0; if w.id == id { w.size = size }; return w }
    }

    public static func toggle(_ layout: [WidgetPlacement], _ id: DashboardWidgetID) -> [WidgetPlacement] {
        layout.map { var w = $0; if w.id == id { w.visible.toggle() }; return w }
    }
}

// MARK: Chart

public enum DashboardRange: String, CaseIterable, Sendable { case week, month, year }

/// Everything the chart draws for a range: the history, what is planned after today, the late ones per entry and the dates
/// under the axis.
public struct DashboardChart: Sendable, Equatable {
    public let series: [Int]
    public let total: Int
    /// Percent against the range before; nil for the year and without a range before.
    public let change: Int?
    public let late: [Int]
    public let planned: [Int]
    public let labels: [String]

    public init(perDay: [Int], latePerDay: [Int], plannedPerDay: [Int], range: DashboardRange, today: Date, calendar: Calendar = .current) {
        let step = range == .year ? 7 : 1
        let history = Self.history(perDay, range)
        series = history.series
        total = history.total
        change = history.change
        late = latePerDay.isEmpty ? [] : Self.history(latePerDay, range).series
        let ahead = [DashboardRange.week: 3, .month: 9, .year: 8][range]!
        let planned = plannedPerDay.isEmpty ? [] : (0..<ahead).map { i in Self.sum(plannedPerDay.dropFirst(i * step).prefix(step)) }
        self.planned = planned
        let count = series.count + planned.count
        let format = DateFormatter()
        format.locale = Locale(identifier: "de_DE")
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.setLocalizedDateFormatFromTemplate(range == .year ? "MMMyy" : "dMMM")
        let shown = history.series.count
        labels = count < 2 ? [] : (0..<4).map { i in
            let entry = Int((Double(i * (count - 1)) / 3).rounded())
            let date = calendar.date(byAdding: .day, value: (entry - (shown - 1)) * step, to: today) ?? today
            return format.string(from: date)
        }
    }

    private static func sum<S: Sequence>(_ values: S) -> Int where S.Element == Int { values.reduce(0, +) }

    private static func history(_ perDay: [Int], _ range: DashboardRange) -> (series: [Int], total: Int, change: Int?) {
        let days = range == .week ? 7 : range == .month ? 30 : 364
        let window = Array(perDay.suffix(days))
        let series = range == .year ? (0..<52).map { sum(window.dropFirst($0 * 7).prefix(7)) } : window
        let total = sum(window)
        let before = range == .year ? 0 : sum(perDay.suffix(2 * days).dropLast(days))
        return (series, total, before > 0 ? Int((Double(total - before) / Double(before) * 100).rounded()) : nil)
    }
}

/// Geometry of the dot screen (`ui/dot-display/matrix.ts`, `dotMeter.ts`).
public enum DotMatrix {
    public static let rows = 11
    public static let spacing = 12.5

    /// One value per column: the series is stretched over the width and, if too tall, scaled into the rows.
    public static func columnValues(_ series: [Int], columns: Int) -> [Int] {
        let top = max(0, series.max() ?? 0)
        let scale = top > rows ? Double(rows) / Double(top) : 1
        return (0..<max(0, columns)).map { i in
            guard !series.isEmpty else { return 0 }
            // Fewer columns than entries: a column stands for several of them and shows the highest, so none disappears.
            let from = i * series.count / columns
            let to = max(from + 1, (i + 1) * series.count / columns)
            let value = max(0, series[from..<min(to, series.count)].max() ?? 0)
            return value > 0 ? max(1, Int((Double(value) * scale).rounded())) : 0
        }
    }

    /// Radius of the dot in a row of a column: filled, the cap on top of the column, or an empty hole.
    public static func radius(row: Int, value: Int) -> Double { row < value ? 4.6 : row == value ? 2 : 1 }

    /// First column of what is still planned: done and planned entries share the width.
    public static func plannedFrom(done: Int, planned: Int, columns: Int) -> Int {
        planned > 0 ? Int((Double(done * columns) / Double(done + planned)).rounded(.up)) : columns
    }

    /// Filled dots of a meter: anything started shows one, anything unfinished leaves one open.
    public static func filledDots(percent: Int, total: Int) -> Int {
        if percent <= 0 { return 0 }
        if percent >= 100 { return total }
        return min(total - 1, max(1, Int((Double(percent) / 100 * Double(total)).rounded())))
    }
}

// MARK: Seats (utilization and the flow of the pipeline)

public enum PipelineStation: String, CaseIterable, Sendable {
    case ready, work, waiting, test, review, merge, release, use
}

public struct PipelineFlow: Sendable, Equatable {
    public let stations: [PipelineStation: Int]
    /// Entries that wait for the signed-in person.
    public let mine: Int
    public func count(_ station: PipelineStation) -> Int { stations[station] ?? 0 }
    public var isEmpty: Bool { stations.values.allSatisfy { $0 == 0 } }
}

/// `GET /v1/seats`, only what the two seat widgets count. Lenient like the server: unknown values fall away.
public struct DashboardSeats: Decodable, Sendable {
    public struct Use: Sendable, Equatable {
        public let running: Int
        public let total: Int
        public init(running: Int, total: Int) { self.running = running; self.total = total }
    }

    struct Ref: Decodable { let personID: UUID? }
    struct Station: Decodable { let id: String? }
    struct Seat: Decodable { let id: String; let kind: String; let state: String; let project: String?; let card: String?; let taskID: UUID?; let waitingFor: Ref? }
    struct Entry: Decodable { let id: String; let type: String; let project: String?; let card: String?; let taskID: UUID?; let station: Station? }
    struct Present: Decodable {}
    struct Release: Decodable { let project: String; let projectID: UUID?; let stuck: Present?; let pending: Present? }
    struct Deployment: Decodable { let project: String; let projectID: UUID?; let target: String; let stuck: Present?; let next: Ref? }
    struct Header: Decodable { let hiddenRunning: Int?; let hiddenFree: Int?; let hiddenBlocked: Int? }
    struct Snapshot: Decodable {
        let header: Header?
        let seats: [Seat]
        let queue: [Entry]?
        let releases: [Release]?
        let deployments: [Deployment]?
    }
    let snapshot: Snapshot?

    public static func decode(_ data: Data) throws -> DashboardSeats {
        try JSONDecoder().decode(DashboardSeats.self, from: data)
    }

    /// Running seats of all counted ones; nil without a report. The instant seat is not counted.
    public var use: Use? {
        guard let snapshot else { return nil }
        let counted = snapshot.seats.filter { $0.kind != "instant" && ["running", "free", "blocked"].contains($0.state) }
        let hidden = [snapshot.header?.hiddenRunning, snapshot.header?.hiddenFree, snapshot.header?.hiddenBlocked].map { max(0, $0 ?? 0) }
        return Use(running: counted.filter { $0.state == "running" }.count + hidden[0], total: counted.count + hidden.reduce(0, +))
    }

    public func flow(userID: UUID?) -> PipelineFlow {
        guard let snapshot else { return PipelineFlow(stations: [:], mine: 0) }
        var seen: [String: (station: PipelineStation, mine: Bool)] = [:]
        func identity(_ taskID: UUID?, _ project: String?, _ card: String?, _ fallback: String) -> String {
            if let taskID { return "task:\(taskID.uuidString)" }
            if let project, let card { return "card:\(project)\n\(card)" }
            return fallback
        }
        func add(_ id: String, _ station: PipelineStation, _ mine: Bool) {
            if seen[id] == nil { seen[id] = (station, mine) }
        }
        for seat in snapshot.seats where seat.state == "running" {
            add(identity(seat.taskID, seat.project, seat.card, "seat:\(seat.id)"), .work, userID != nil && seat.waitingFor?.personID == userID)
        }
        let queueStation: [String: PipelineStation] = ["folge": .ready, "wartet": .waiting, "rechenlauf": .test, "pruefung": .review]
        for entry in snapshot.queue ?? [] {
            guard let fallback = queueStation[entry.type] else { continue }
            let station = entry.type == "pruefung" ? entry.station?.id.flatMap(PipelineStation.init(rawValue:)) : nil
            add(identity(entry.taskID, entry.project, entry.card, "queue:\(entry.id)"), station ?? fallback, entry.type == "wartet")
        }
        for release in snapshot.releases ?? [] where release.stuck != nil || release.pending != nil {
            seen["release:\(release.projectID?.uuidString ?? release.project)"] = (.release, false)
        }
        for deployment in snapshot.deployments ?? [] where deployment.stuck != nil || deployment.next != nil {
            seen["use:\(deployment.projectID?.uuidString ?? deployment.project):\(deployment.target)"] =
                (.use, userID != nil && deployment.next?.personID == userID)
        }
        return PipelineFlow(stations: seen.values.reduce(into: [:]) { $0[$1.station, default: 0] += 1 }, mine: seen.values.filter(\.mine).count)
    }
}

// MARK: API

private struct DashboardCenterResponse: Decodable {
    struct Summary: Decodable {
        let dashboard: DashboardNumbers?
        let activeAgents: Int
        let concerningByProject: [ProjectAttention]?
    }
    let summary: Summary
}

private struct DashboardDocument: Decodable {
    struct Dashboard: Decodable { let widgets: [StoredWidget] }
    let appearance: Appearance
    let dashboard: Dashboard?
}

private struct DashboardSave: Encodable {
    struct Dashboard: Encodable { let widgets: [StoredWidget] }
    let version = 2
    let appearance: Appearance
    let dashboard: Dashboard
}

private struct DashboardSaved: Decodable {}

extension APIClient {
    /// The numbers of the start page; days follow `timeZone`.
    public func dashboardCenter(timeZone: TimeZone = .current) async throws -> DashboardCenter {
        let response: DashboardCenterResponse = try await send("GET", "v1/command-center", query: [
            .init(name: "scope", value: "account"), .init(name: "dashboard", value: "true"),
            .init(name: "timeZone", value: timeZone.identifier), .init(name: "updatesLimit", value: "0"), .init(name: "laneLimit", value: "1"),
        ])
        let waiting = (response.summary.concerningByProject ?? []).filter { $0.questions + $0.reviews > 0 }.map(\.projectID)
        return DashboardCenter(numbers: response.summary.dashboard, activeAgents: response.summary.activeAgents, waitingProjects: Set(waiting))
    }

    public func dashboardLayout() async throws -> [WidgetPlacement] {
        let document: DashboardDocument = try await send("GET", "v1/me/preferences")
        return DashboardLayout.merge(document.dashboard?.widgets)
    }

    /// The appearance part of the document is read fresh so that it is never overwritten.
    public func saveDashboardLayout(_ layout: [WidgetPlacement]) async throws {
        let current: DashboardDocument = try await send("GET", "v1/me/preferences")
        let widgets = layout.map { StoredWidget(id: $0.id.rawValue, visible: $0.visible, size: $0.size.rawValue) }
        let _: DashboardSaved = try await send("PUT", "v1/me/preferences",
                                               body: DashboardSave(appearance: current.appearance, dashboard: .init(widgets: widgets)))
    }

    public func dashboardSeats() async throws -> DashboardSeats { try await send("GET", "v1/seats") }
}
