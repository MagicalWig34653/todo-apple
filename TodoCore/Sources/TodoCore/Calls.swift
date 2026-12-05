import Foundation

// MARK: Telefon T3, app part (card 20B90D05; server part 385ECBD5, contracts/calls.yaml in the main repository)
// The brain rings its own person: the server sends a VoIP push (PushKit), the iPhone shows the call through CallKit and
// reports the outcome. The PushKit token reaches the server like the alert token (same `PushRegistrationState`), but in
// its own table and endpoints. Everything here is pure so the provider states are testable without CallKit.

/// `POST /v1/push/voip-devices`. No platform and no locale: VoIP pushes only exist on the iPhone and carry no text.
public struct VoIPRegistration: Encodable, Equatable, Sendable {
    public var token: String
    public var bundleId: String
    public var environment: PushEnvironment
    public var appVersion: String?

    public init(token: String, bundleId: String, environment: PushEnvironment, appVersion: String? = nil) {
        self.token = token; self.bundleId = bundleId; self.environment = environment; self.appVersion = appVersion
    }

    /// Where the app keeps the id of this installation's VoIP device per account (apart from the alert device).
    public static func deviceIDKey(for user: UUID) -> String { "voip.deviceID.\(user.uuidString)" }
}

/// A registered VoIP device as the server returns it (never with the token).
public struct VoIPDevice: Decodable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let environment: PushEnvironment
    public let bundleId: String
    public let appVersion: String?
    public let createdAt: Date?
    public let lastSeenAt: Date
}

public enum CallStatus: String, Codable, Sendable { case ringing, answered, declined, missed }

/// What the callee reports from CallKit (`POST /v1/calls/{id}/outcome`).
public enum CallOutcome: String, Codable, Sendable { case answered, declined, missed }

/// One entry of the account's call list.
public struct CallRecord: Decodable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let status: CallStatus
    public let callerName: String
    public let reason: String?
    public let startedAt: Date
    public let outcomeAt: Date?
    /// Devices APNs accepted the push for; 0 means nobody was rung (the brain writes text instead).
    public let deliveredDevices: Int
}

/// The VoIP push: only `callID` and `callerName`, the reason never travels through APNs.
public struct VoIPCallPayload: Equatable, Sendable {
    /// The server's default caller name (`StartCall.callerName`).
    public static let defaultCallerName = "Todolino"

    public let callID: UUID
    public let callerName: String

    public init(callID: UUID, callerName: String) { self.callID = callID; self.callerName = callerName }

    /// nil without a usable `callID`; a missing or blank name becomes the server default.
    public init?(dictionary: [AnyHashable: Any]) {
        guard let raw = dictionary["callID"] as? String, let id = UUID(uuidString: raw) else { return nil }
        let name = (dictionary["callerName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.init(callID: id, callerName: name.isEmpty ? Self.defaultCallerName : name)
    }
}

extension APIClient {
    /// Idempotent per token; a server before card 385ECBD5 answers 404 (`isPushUnavailable`).
    public func registerVoIPDevice(_ registration: VoIPRegistration) async throws -> VoIPDevice {
        try await send("POST", "v1/push/voip-devices", body: registration)
    }

    /// 404 for an unknown, foreign or already revoked device.
    public func revokeVoIPDevice(_ id: UUID) async throws {
        try await sendNoContent("DELETE", "v1/push/voip-devices/\(id.uuidString.lowercased())")
    }

    /// Same outcome again is idempotent; 409 `call_not_ringing` once the call ended otherwise (or was missed after 45 s).
    public func reportCallOutcome(_ id: UUID, _ outcome: CallOutcome) async throws -> CallRecord {
        try await send("POST", "v1/calls/\(id.uuidString.lowercased())/outcome", body: ["status": outcome.rawValue])
    }
}

// MARK: CallKit

/// The CallKit provider configuration (the app maps it onto `CXProviderConfiguration`). Calls land in the Phone app's
/// recents (Lino 3.12.); tapping such an entry calls back with `handle`.
public struct CallProviderSettings: Equatable, Sendable {
    public var includesCallsInRecents: Bool
    public var supportsVideo: Bool
    public var maximumCallGroups: Int
    public var maximumCallsPerCallGroup: Int
    /// Value of the generic `CXHandle` of every brain call; what a recents entry hands back for a callback.
    public var handle: String

    public static let standard = CallProviderSettings(
        includesCallsInRecents: true, supportsVideo: false, maximumCallGroups: 1, maximumCallsPerCallGroup: 1, handle: "todolino")
}

/// Why CallKit is told that a call ended without a user action (`CXCallEndedReason`).
public enum CallEndReason: Equatable, Sendable { case failed, remoteEnded, unanswered }

/// What the app has to do with CallKit, the server and the conversation after an event.
public enum CallKitEffect: Equatable, Sendable {
    /// `reportNewIncomingCall`; PushKit requires one for every VoIP push.
    case reportIncoming(call: UUID, callerName: String)
    /// `reportCall(with:endedAt:reason:)`.
    case reportEnded(call: UUID, reason: CallEndReason)
    case scheduleRingTimeout(call: UUID, seconds: TimeInterval)
    case reportOutcome(callID: UUID, CallOutcome)
    /// Start the T2-U conversation; `callID` links it to the ringing call (nil: callback from the recents).
    case startConversation(call: UUID, callID: UUID?)
    case endConversation(call: UUID)
    /// `CXCallController.request(CXStartCallAction)` for a callback.
    case requestStart(call: UUID, handle: String)
    /// Outgoing call: caller name for the recents entry and `reportOutgoingCall(startedConnectingAt:)`.
    case reportOutgoing(call: UUID, callerName: String)
    /// Outgoing call: `reportOutgoingCall(connectedAt:)`.
    case reportConnected(call: UUID)
}

/// The calls CallKit knows and how they move: one brain call at a time, rung by a VoIP push or started from the recents.
/// Every method takes the CallKit call UUID and returns the effects; nil means "fail this CallKit action".
public struct CallKitLedger: Equatable, Sendable {
    /// Same as the server: a call nobody answers is missed after 45 s.
    public static let ringTimeout: TimeInterval = 45

    public enum Phase: Equatable, Sendable {
        /// Incoming, not answered yet.
        case ringing
        /// Callback requested from CallKit, not started yet.
        case dialing
        /// Answered or started; the conversation is starting.
        case connecting
        case active
    }

    public struct Call: Equatable, Sendable {
        public let callID: UUID?
        public let callerName: String
        public let outgoing: Bool
        public var phase: Phase
    }

    public private(set) var calls: [UUID: Call] = [:]

    public init() {}

    public var isBusy: Bool { !calls.isEmpty }

    public mutating func voipPush(_ payload: VoIPCallPayload?, call uuid: UUID) -> [CallKitEffect] {
        let name = payload?.callerName ?? VoIPCallPayload.defaultCallerName
        guard let payload, !isBusy else {
            return [.reportIncoming(call: uuid, callerName: name), .reportEnded(call: uuid, reason: .failed)]
        }
        calls[uuid] = Call(callID: payload.callID, callerName: name, outgoing: false, phase: .ringing)
        return [.reportIncoming(call: uuid, callerName: name), .scheduleRingTimeout(call: uuid, seconds: Self.ringTimeout)]
    }

    /// `CXAnswerCallAction`.
    public mutating func answer(_ uuid: UUID) -> [CallKitEffect]? {
        guard let call = calls[uuid], call.phase == .ringing, let callID = call.callID else { return nil }
        calls[uuid]?.phase = .connecting
        return [.reportOutcome(callID: callID, .answered), .startConversation(call: uuid, callID: callID)]
    }

    /// `CXEndCallAction`: declining a ringing call, hanging up, or a refused callback request.
    public mutating func end(_ uuid: UUID) -> [CallKitEffect]? {
        guard let call = calls.removeValue(forKey: uuid) else { return nil }
        switch call.phase {
        case .ringing: return call.callID.map { [.reportOutcome(callID: $0, .declined)] } ?? []
        case .dialing: return []
        case .connecting, .active: return [.endConversation(call: uuid)]
        }
    }

    public mutating func ringTimedOut(_ uuid: UUID) -> [CallKitEffect] {
        guard let call = calls[uuid], call.phase == .ringing else { return [] }
        calls[uuid] = nil
        return [.reportEnded(call: uuid, reason: .unanswered)] + (call.callID.map { [.reportOutcome(callID: $0, .missed)] } ?? [])
    }

    /// Tapping a brain call in the Phone app's recents. nil for a foreign handle or while a call runs.
    public mutating func callback(handle: String?, call uuid: UUID) -> [CallKitEffect]? {
        let ours = CallProviderSettings.standard.handle
        guard let handle, handle.caseInsensitiveCompare(ours) == .orderedSame, !isBusy else { return nil }
        calls[uuid] = Call(callID: nil, callerName: VoIPCallPayload.defaultCallerName, outgoing: true, phase: .dialing)
        return [.requestStart(call: uuid, handle: ours)]
    }

    /// `CXStartCallAction` for a callback this ledger requested.
    public mutating func startOutgoing(_ uuid: UUID) -> [CallKitEffect]? {
        guard let call = calls[uuid], call.phase == .dialing else { return nil }
        calls[uuid]?.phase = .connecting
        return [.reportOutgoing(call: uuid, callerName: call.callerName), .startConversation(call: uuid, callID: nil)]
    }

    public mutating func conversationStarted(_ uuid: UUID) -> [CallKitEffect] {
        guard let call = calls[uuid], call.phase == .connecting else { return [] }
        calls[uuid]?.phase = .active
        return call.outgoing ? [.reportConnected(call: uuid)] : []
    }

    /// The conversation ended by itself (brain finished, connection lost) or could not start.
    public mutating func conversationEnded(_ uuid: UUID, failed: Bool) -> [CallKitEffect] {
        guard calls.removeValue(forKey: uuid) != nil else { return [] }
        return [.reportEnded(call: uuid, reason: failed ? .failed : .remoteEnded)]
    }

    /// `providerDidReset`: CallKit dropped every call.
    public mutating func reset() -> [CallKitEffect] {
        let running = calls.filter { $0.value.phase == .connecting || $0.value.phase == .active }.keys.sorted { $0.uuidString < $1.uuidString }
        calls = [:]
        return running.map { .endConversation(call: $0) }
    }
}
