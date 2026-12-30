import Foundation

// MARK: Seats on "Jetzt" (contracts/seats.yaml, GET /v1/seats in the main repository)
// The part of the report the phone page shows: tiles, quota box, visibility and seats shared by team members.
// A broken element never drops its siblings.

private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: any Decoder) throws { value = try? T(from: decoder) }
}

public struct SeatVerdictInfo: Decodable, Sendable, Equatable {
    public let kind: String
    public let text: String?
    public let since: Date?
}

public struct SeatInfo: Decodable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: String
    public let state: String
    public let blockReason: String?
    public let blockCategory: String?
    public let otherProject: Bool?
    public let project: String?
    public let projectID: UUID?
    public let card: String?
    public let taskID: UUID?
    public let tags: [String]?
    public let verdict: SeatVerdictInfo?

    public init(id: String, kind: String, state: String) {
        self.id = id; self.kind = kind; self.state = state
        blockReason = nil; blockCategory = nil; otherProject = nil; project = nil; projectID = nil; card = nil; taskID = nil; tags = nil; verdict = nil
    }

    /// A busy shared seat in a project the reader may not read: no name, no card.
    public var showsOtherProject: Bool { otherProject == true && state == "running" }
}

public struct SeatsHeaderInfo: Decodable, Sendable, Equatable {
    public let ampel: String?
    public let freeForBrain: Double?
    public let codexUsedPct: Double?
    public let codexAllowedPct: Double?
    public let nextReset: Date?
    public let note: String?
    public let hiddenRunning: Int?
    public let hiddenFree: Int?
    public let hiddenBlocked: Int?
}

public struct SeatsReport: Decodable, Sendable, Equatable {
    public let updatedAt: Date
    public let stale: Bool
    public let header: SeatsHeaderInfo
    public let seats: [SeatInfo]

    private enum Keys: String, CodingKey { case updatedAt, stale, header, seats }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        stale = (try? c.decode(Bool.self, forKey: .stale)) ?? false
        header = try c.decode(SeatsHeaderInfo.self, forKey: .header)
        seats = try c.decode([Lossy<SeatInfo>].self, forKey: .seats).compactMap(\.value)
    }
}

public struct SeatTeamVisibility: Decodable, Sendable, Equatable, Identifiable {
    public let teamID: UUID
    public let teamName: String
    public let memberCount: Int
    public let visible: Bool
    public var id: UUID { teamID }
}

public struct InstantAssignment: Decodable, Sendable, Equatable {
    public let taskID: UUID
    public let projectID: UUID
    public let projectName: String
    public let title: String
    public let assignedAt: Date
}

public struct SharedSeatsInfo: Decodable, Sendable, Equatable, Identifiable {
    public let ownerID: UUID
    public let ownerName: String
    public let teamName: String
    public let updatedAt: Date
    public let stale: Bool
    public let seats: [SeatInfo]
    public var id: UUID { ownerID }
}

public struct SeatCounts: Sendable, Equatable {
    public let free: Int
    public let running: Int
    public let blocked: Int
    public var total: Int { free + running + blocked }

    public init(seats: [SeatInfo], header: SeatsHeaderInfo?) {
        func count(_ state: String, _ hidden: Int?) -> Int { seats.filter { $0.state == state }.count + max(0, hidden ?? 0) }
        free = count("free", header?.hiddenFree)
        running = count("running", header?.hiddenRunning)
        blocked = count("blocked", header?.hiddenBlocked)
    }
}

public struct SeatsPage: Decodable, Sendable, Equatable {
    public let serverTime: Date
    public let snapshot: SeatsReport?
    public let visibleTo: [SeatTeamVisibility]
    public let instant: InstantAssignment?
    public let shared: [SharedSeatsInfo]

    private enum Keys: String, CodingKey { case serverTime, snapshot, visibleTo, instant, shared }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        serverTime = try c.decode(Date.self, forKey: .serverTime)
        snapshot = try c.decodeIfPresent(SeatsReport.self, forKey: .snapshot)
        visibleTo = (try? c.decodeIfPresent([Lossy<SeatTeamVisibility>].self, forKey: .visibleTo))?.compactMap(\.value) ?? []
        instant = (try? c.decodeIfPresent(InstantAssignment.self, forKey: .instant)) ?? nil
        shared = (try? c.decodeIfPresent([Lossy<SharedSeatsInfo>].self, forKey: .shared))?.compactMap(\.value) ?? []
    }

    public static func decode(_ data: Data) throws -> SeatsPage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .serverDate
        return try decoder.decode(SeatsPage.self, from: data)
    }

    /// The counted seats of the report (the instant seat is not counted); nil without a report.
    public var counts: SeatCounts? {
        snapshot.map { SeatCounts(seats: $0.seats.filter { $0.kind != "instant" }, header: $0.header) }
    }

    /// Own tiles: the counted seats, then the instant seat (a free one when the report names none).
    public var ownSeats: [SeatInfo] {
        guard let snapshot else { return [] }
        let counted = snapshot.seats.filter { $0.kind != "instant" }
        return counted + [snapshot.seats.first { $0.kind == "instant" } ?? SeatInfo(id: "instant", kind: "instant", state: "free")]
    }
}

public extension APIClient {
    func seatsPage() async throws -> SeatsPage { try await send("GET", "v1/seats") }

    func assignInstantSeat(taskID: UUID) async throws -> InstantAssignment? {
        struct Body: Encodable { let taskID: UUID }
        let answer: InstantAnswer = try await send("PUT", "v1/seats/instant", body: Body(taskID: taskID))
        return answer.instant
    }

    func withdrawInstantSeat() async throws {
        let _: InstantAnswer = try await send("DELETE", "v1/seats/instant")
    }

    func setSeatsVisibility(teamID: UUID, visible: Bool) async throws -> [SeatTeamVisibility] {
        struct Body: Encodable { let teamID: UUID; let visible: Bool }
        struct Answer: Decodable { let visibleTo: [SeatTeamVisibility] }
        let answer: Answer = try await send("PUT", "v1/seats/visibility", body: Body(teamID: teamID, visible: visible))
        return answer.visibleTo
    }
}

private struct InstantAnswer: Decodable, Sendable { let instant: InstantAssignment? }
