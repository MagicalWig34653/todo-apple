import Foundation

/// `GET /v1/seats` (contracts/seats.yaml of the backend), reduced to what the agent office shows.
/// Lenient like the server: kinds, states and verdicts stay strings, so a new value never drops the report.
public struct SeatsResponse: Decodable, Sendable {
    public struct Seat: Decodable, Sendable {
        public struct Verdict: Decodable, Sendable { public var kind: String; public var text: String?; public var since: Date? }
        public struct WaitingFor: Decodable, Sendable { public var person: String?; public var text: String?; public var since: Date? }
        public var id: String
        public var kind: String
        public var state: String
        public var project: String?
        public var projectID: UUID?
        public var card: String?
        public var taskID: UUID?
        public var job: String?
        public var since: Date?
        public var deadline: Date?
        public var lastSign: Date?
        public var activity: String?
        public var blockReason: String?
        /// Shared seats only: one of the fixed words instead of the Brain's text.
        public var blockCategory: String?
        /// Shared seats only: busy in a project the reader may not see.
        public var otherProject: Bool?
        public var verdict: Verdict?
        public var waitingFor: WaitingFor?
    }
    public struct Header: Decodable, Sendable {
        public var hiddenRunning: Int?
        public var hiddenFree: Int?
        public var hiddenBlocked: Int?
    }
    public struct Snapshot: Decodable, Sendable {
        public var updatedAt: Date
        public var stale: Bool
        public var header: Header?
        public var seats: [Seat]
    }
    public struct Shared: Decodable, Sendable {
        public var ownerID: UUID
        public var ownerName: String
        public var updatedAt: Date
        public var stale: Bool
        public var seats: [Seat]
    }
    public var serverTime: Date
    public var snapshot: Snapshot?
    public var shared: [Shared]?

    public static func decode(_ data: Data) throws -> SeatsResponse {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .serverDate
        return try decoder.decode(SeatsResponse.self, from: data)
    }
}

extension APIClient {
    public func seats() async throws -> SeatsResponse { try await send("GET", "v1/seats") }
}

/// The report as rooms with figures: one room per project, free agents in the break corner, blocked seats apart.
public struct Office: Equatable, Sendable {
    /// `busy`: working without a verdict of the Brain.
    public enum State: Equatable, Sendable { case working, waiting, idle, stuck, busy, free, blocked }

    public enum RoomKind: Hashable, Sendable {
        case project(String)
        case noProject, otherProject, breakCorner, blocked
    }

    public struct Figure: Equatable, Sendable, Identifiable {
        public var id: String
        /// "Claude 2" for the seat "claude-2", otherwise the reported id.
        public var name: String
        /// "Claude" or "Codex" when the name does not already say it.
        public var agent: String?
        public var state: State
        public var project: String?
        public var projectID: UUID?
        /// Card title; the job for work without a card.
        public var title: String?
        public var taskID: UUID?
        public var doing: String?
        /// Why it waits or hangs.
        public var reason: String?
        public var blockReason: String?
        public var blockCategory: String?
        /// Start of the current state: the job when working, the wait or the hang otherwise; nil = unknown.
        public var since: Date?
        public var lastSign: Date?
        public var deadline: Date?
        /// Stable per job, so a figure keeps its looks when the seat number changes.
        public var look: Int

        public func minutes(_ now: Date) -> Int? { since.map { max(0, Int(now.timeIntervalSince($0) / 60)) } }
        public func isOverdue(_ now: Date) -> Bool { deadline.map { $0 < now } ?? false }
    }

    public struct Room: Equatable, Sendable, Identifiable {
        public var kind: RoomKind
        public var figures: [Figure]
        public var id: RoomKind { kind }
    }

    public static let staleAfter: TimeInterval = 15 * 60

    public var rooms: [Room]
    /// False: nobody has reported seats for this account and nothing is shared with it.
    public var reported: Bool
    public var updatedAt: Date?
    public var stale: Bool
    /// Set when the seats belong to a team member who shares them.
    public var sharedOwner: String?
    /// Seats the Brain reported as a number only (limit of the report).
    public var hiddenRunning: Int
    public var hiddenFree: Int
    public var hiddenBlocked: Int

    public var hidden: Int { hiddenRunning + hiddenFree + hiddenBlocked }
    public var figures: [Figure] { rooms.flatMap(\.figures) }
    public func count(_ state: State) -> Int { figures.filter { $0.state == state }.count }

    public init(_ response: SeatsResponse, now: Date) {
        var seats: [(seat: SeatsResponse.Seat, idPrefix: String)] = []
        var updatedAt: Date?
        var stale = false
        var owner: String?
        var header: SeatsResponse.Header?
        if let own = response.snapshot {
            seats = own.seats.map { ($0, "") }
            updatedAt = own.updatedAt
            stale = own.stale
            header = own.header
        } else if let first = response.shared?.first {
            let blocks = response.shared ?? []
            seats = blocks.flatMap { block in block.seats.map { ($0, block.ownerID.uuidString + "/") } }
            updatedAt = blocks.map(\.updatedAt).min()
            stale = blocks.contains(where: \.stale)
            owner = first.ownerName
        }
        // The instant seat belongs to the person; it is a figure only while an agent works on it.
        let figures: [(RoomKind, Figure)] = seats.filter { $0.seat.kind != "instant" || $0.seat.state == "running" }
            .map { Self.figure($0.seat, idPrefix: $0.idPrefix) }
        var projects: [RoomKind] = []
        for (kind, _) in figures where kind != .breakCorner && kind != .blocked && !projects.contains(kind) { projects.append(kind) }
        rooms = (projects + [.breakCorner, .blocked]).compactMap { kind in
            let members = figures.filter { $0.0 == kind }.map(\.1)
            return members.isEmpty ? nil : Room(kind: kind, figures: members)
        }
        reported = updatedAt != nil
        self.updatedAt = updatedAt
        self.stale = stale || updatedAt.map { now.timeIntervalSince($0) > Self.staleAfter } ?? false
        sharedOwner = owner
        hiddenRunning = max(0, header?.hiddenRunning ?? 0)
        hiddenFree = max(0, header?.hiddenFree ?? 0)
        hiddenBlocked = max(0, header?.hiddenBlocked ?? 0)
    }

    /// The words the server uses for shared seats (SeatsSharing.blockCategory), so technical details stay off the screen.
    private static func blockCategory(of reason: String?) -> String? {
        guard let r = reason?.lowercased() else { return nil }
        if r.hasPrefix("wochenziel") { return "weeklyGoal" }
        if ["5-h-fenster", "5h-fenster", "5-h fenster"].contains(where: r.hasPrefix) { return "timeWindow" }
        if r.hasPrefix("maschine belastet") { return "machineLoad" }
        if r.hasPrefix("platte") { return "disk" }
        return r.contains("kontingent") ? "quota" : nil
    }

    private static func figure(_ s: SeatsResponse.Seat, idPrefix: String) -> (RoomKind, Figure) {
        func text(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
        let state: State = switch s.state {
        case "free": .free
        case "blocked": .blocked
        default:
            switch s.verdict?.kind ?? (s.waitingFor == nil ? "" : "waiting") {
            case "working": .working
            case "waiting": .waiting
            case "stuck": .stuck
            case "idle": .idle
            default: .busy
            }
        }
        let running = state != .free && state != .blocked
        let project = running ? text(s.project) : nil
        let kind: RoomKind = state == .free ? .breakCorner
            : state == .blocked ? .blocked
            : s.otherProject == true ? .otherProject
            : project.map(RoomKind.project) ?? .noProject
        let parts = s.id.split(separator: "-")
        let name = parts.count == 2 && ["claude", "codex"].contains(String(parts[0])) && Int(parts[1]) != nil
            ? "\(parts[0].capitalized) \(parts[1])" : s.id
        // FNV-1a: `Hasher` is seeded per launch.
        let key = text(s.job) ?? s.taskID?.uuidString ?? s.id
        let look = key.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let doing = running ? text(s.activity) ?? text(s.job) : nil
        // "Wartet auf …" already names what it waits for; the verdict's short word would only repeat it.
        let saysWaiting = doing?.lowercased().split { !$0.isLetter }.contains("wartet") == true
        let reason: String? = switch state {
        case .waiting: text(s.waitingFor?.text).flatMap { $0 == doing ? nil : $0 }
            ?? (saysWaiting ? nil : text(s.verdict?.text) ?? text(s.waitingFor?.person))
        case .stuck: text(s.verdict?.text)
        default: nil
        }
        // The Brain reports the card as its short id; the server puts the title in only for cards the reader may read.
        let shortID = s.taskID.map { String($0.uuidString.prefix(8)) }
        let card = text(s.card).flatMap { $0.uppercased() == shortID ? nil : $0 }
        // Like the PWA (seatsSituation.ts). The Brain dates a verdict when it judges, so a hang cannot start after the last life sign.
        let since: Date? = switch state {
        case .working, .busy: s.since
        case .waiting: s.waitingFor?.since ?? s.verdict?.since
        case .stuck: [s.verdict?.since, s.lastSign].compactMap { $0 }.min() ?? s.since
        case .idle, .free, .blocked: nil
        }
        let agent = ["claude": "Claude", "codex": "Codex"][s.kind].flatMap { name.hasPrefix($0) ? nil : $0 }
        return (kind, Figure(
            id: idPrefix + s.id, name: name, agent: agent, state: state, project: project, projectID: s.projectID,
            title: running ? card ?? (s.taskID == nil ? text(s.job) : nil) : nil, taskID: running ? s.taskID : nil,
            doing: doing, reason: reason,
            blockReason: state == .blocked ? text(s.blockReason) : nil,
            blockCategory: state == .blocked ? s.blockCategory ?? blockCategory(of: text(s.blockReason)) : nil,
            since: since, lastSign: s.lastSign, deadline: running ? s.deadline : nil, look: Int(look)))
    }
}

/// `todolino://office`: how the menu bar app („Todolino Wächter“) opens the agent office.
public enum OfficeLink {
    public static let url = URL(string: "todolino://office")!
    public static func matches(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "todolino" && url.host?.lowercased() == "office"
    }
}
