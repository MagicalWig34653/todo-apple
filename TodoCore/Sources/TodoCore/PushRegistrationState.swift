import Foundation

// MARK: Client state of the APNs registration (docs/PUSH.md, card 9B691C3A)

/// Token from the system, what already reached the server for which account, and the last problem shown in the settings.
public struct PushRegistrationState: Equatable, Sendable {
    public enum Problem: String, Equatable, Sendable {
        /// `didFailToRegisterForRemoteNotificationsWithError` (offline, no push capability, simulator).
        case system
        /// The server refused the registration (400/422).
        case rejected
        /// Server or transport error.
        case server

        public var localizationKey: String { "push.error.\(rawValue)" }
    }

    public enum Failure: Equatable, Sendable { case unavailable, ignored, problem(Problem) }

    public private(set) var tokenHex: String?
    public private(set) var problem: Problem?
    private var registeredKey: String?

    public init() {}

    /// Token from the system callback. True if it is new and must reach the server. Any token means the system part works
    /// again, so an earlier system problem goes away even when the token is the same.
    public mutating func received(token: Data) -> Bool {
        if problem == .system { problem = nil }
        let hex = PushToken.hex(token)
        guard hex != tokenHex else { return false }
        tokenHex = hex
        registeredKey = nil
        return true
    }

    public mutating func systemFailed() { problem = .system }

    /// What still has to be sent for this account (nil: nothing).
    public func pending(userID: UUID, criticalAlerts: Bool = false) -> String? {
        guard let tokenHex else { return nil }
        let key = "\(userID.uuidString)|\(tokenHex)" + (criticalAlerts ? "|critical" : "")
        return key == registeredKey ? nil : key
    }

    /// The server accepted. Returns the device to revoke: the one stored for this account before, if it is another one
    /// (the server keeps one device per token, so another id means the old token of this installation).
    public mutating func registered(key: String, device: UUID, previous: UUID?) -> UUID? {
        registeredKey = key
        problem = nil
        guard let previous, previous != device else { return nil }
        return previous
    }

    public mutating func failed(_ error: Error) -> Failure {
        if error is CancellationError { return .ignored }
        if APIClient.isPushUnavailable(error) { return .unavailable }
        switch error as? APIError {
        case .unauthorized: return .ignored
        case .invalidInput: problem = .rejected
        default: problem = .server
        }
        return .problem(problem!)
    }

    /// Sign-out: the next sign-in registers again; the token stays (it belongs to the installation).
    public mutating func reset() {
        registeredKey = nil
        problem = nil
    }
}

/// Why the push preferences could not be loaded.
public enum PushPrefsLoadFailure: Equatable, Sendable {
    /// Older server without push endpoints (404): push stays hidden.
    case unavailable
    /// Transport or server error: worth another try.
    case retryable
    /// Cancelled or the session ended.
    case ignored

    public init(_ error: Error) {
        if error is CancellationError { self = .ignored }
        else if APIClient.isPushUnavailable(error) { self = .unavailable }
        else if case .unauthorized = error as? APIError { self = .ignored }
        else { self = .retryable }
    }
}

/// Whether the settings say "could not be loaded" with "Erneut versuchen": only while no values are there to show
/// (earlier values stay on screen; push never blocks the app).
public struct PushPrefsLoadState: Equatable, Sendable {
    public private(set) var offersRetry = false

    public init() {}

    public mutating func loaded() { offersRetry = false }

    public mutating func failed(_ error: Error, hasPrefs: Bool) {
        switch PushPrefsLoadFailure(error) {
        case .ignored: break
        case .unavailable: offersRetry = false
        case .retryable: offersRetry = !hasPrefs
        }
    }

    public mutating func reset() { offersRetry = false }
}
