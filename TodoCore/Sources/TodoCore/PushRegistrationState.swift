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
    public mutating func received(token: Data) -> Bool { false }

    public mutating func systemFailed() {  }

    /// What still has to be sent for this account (nil: nothing).
    public func pending(userID: UUID) -> String? { nil }

    /// The server accepted. Returns the device to revoke: the one stored for this account before, if it is another one
    /// (the server keeps one device per token, so another id means the old token of this installation).
    public mutating func registered(key: String, device: UUID, previous: UUID?) -> UUID? { nil }

    public mutating func failed(_ error: Error) -> Failure { .ignored }

    /// Sign-out: the next sign-in registers again; the token stays (it belongs to the installation).
    public mutating func reset() {}
}

/// Why the push preferences could not be loaded.
public enum PushPrefsLoadFailure: Equatable, Sendable {
    /// Older server without push endpoints (404): push stays hidden.
    case unavailable
    /// Transport or server error: worth another try.
    case retryable
    /// Cancelled or the session ended.
    case ignored

    public init(_ error: Error) { self = .ignored }
}

/// Whether the settings say "could not be loaded" with "Erneut versuchen".
public struct PushPrefsLoadState: Equatable, Sendable {
    public private(set) var offersRetry = false

    public init() {}

    public mutating func loaded() {}
    public mutating func failed(_ error: Error, hasPrefs: Bool) {}
    public mutating func reset() {}
}
