import Foundation

/// The card's one-time permission to be started by the guard at its planned start (ADR 0033 stage C, planning-ext 1.2.0),
/// with the same rules as `autoStart.ts` of the web app. The server decides; this only explains and disables.
public enum AutoStartBlock: Equatable, Sendable {
    case owner, done, noStart, allDay, noBinding

    /// Why the switch cannot be turned on, or nil when it can.
    public static func check(status: String, plannedAt: Date?, allDay: Bool, isOwner: Bool, bindings: Int) -> AutoStartBlock? {
        if !isOwner { return .owner }
        if status == TaskStatus.done.rawValue { return .done }
        if plannedAt == nil { return .noStart }
        if allDay { return .allDay }
        return bindings < 1 ? .noBinding : nil
    }
}

extension APIClient {
    /// `deviceID` is needed when the project is bound on more than one device.
    public func setAutoStart(taskID: UUID, version: Int, enabled: Bool, deviceID: UUID? = nil) async throws -> PlanningTask {
        struct Body: Encodable { let version: Int; let enabled: Bool; let deviceID: UUID? }
        return try await send("PUT", "v1/tasks/\(taskID.uuidString)/auto-start",
                              body: Body(version: version, enabled: enabled, deviceID: enabled ? deviceID : nil))
    }

    /// The account switch "Automatische Starts erlauben"; off means nothing starts, whatever the cards say.
    public func autoStartAllowed() async throws -> Bool {
        struct Answer: Decodable { let allowed: Bool }
        let answer: Answer = try await send("GET", "v1/settings/auto-start")
        return answer.allowed
    }
}
