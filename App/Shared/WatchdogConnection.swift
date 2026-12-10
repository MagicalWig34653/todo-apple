#if os(macOS)
import AppKit
import Foundation
import Network

struct WatchdogStatus: Equatable {
    enum Health: UInt8 {
        case unknown = 0
        case green = 1
        case yellow = 2
        case red = 3
    }

    enum Reason: UInt8 {
        case none = 0, disk = 1, claude = 2, codex = 3, stale = 4, missingData = 5, invalidData = 6
    }

    let reason: Reason
    let health: Health
    let checkedAt: Date?

    init(health: Health, checkedAt: Date?, reason: Reason = .none) {
        self.reason = reason
        self.health = health
        self.checkedAt = checkedAt
    }

    // v2: health, eight big-endian Unix timestamp bytes (zero means absent), then the reason.
    static let responseLength = 10
    static let protocolVersion = 2

    init?(bytes: Data) {
        guard bytes.count == Self.responseLength, let tag = bytes.first, let health = Health(rawValue: tag),
              let reasonTag = bytes.last, let reason = Reason(rawValue: reasonTag) else { return nil }
        let seconds = bytes.dropFirst().dropLast().reduce(UInt64.zero) { ($0 << 8) | UInt64($1) }
        let checkedAt = seconds == 0 ? nil : Date(timeIntervalSince1970: TimeInterval(seconds))
        self.init(health: health, checkedAt: checkedAt, reason: reason)
    }
}

@MainActor
enum WatchdogConnection {
    enum Command: UInt8 {
        case status = 0x53
        case refresh = 0x52
    }

    enum ConnectionError: Error {
        case unavailable
        case invalidResponse
    }

    static func send(_ command: Command) async throws -> WatchdogStatus {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WatchdogAppGroup") as? String,
              !group.hasPrefix("."),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw ConnectionError.unavailable
        }
        let path = container.appendingPathComponent("v1").path
        let connection = NWConnection(to: .unix(path: path), using: .tcp)
        return try await withCheckedThrowingContinuation { continuation in
            Exchange(connection: connection, continuation: continuation).start(command)
        }
    }

    @MainActor
    private final class Exchange {
        private let connection: NWConnection
        private var continuation: CheckedContinuation<WatchdogStatus, Error>?

        init(connection: NWConnection, continuation: CheckedContinuation<WatchdogStatus, Error>) {
            self.connection = connection
            self.continuation = continuation
        }

        func start(_ command: Command) {
            // Callbacks are serialized on the main queue. Retain the exchange until it completes or times out.
            connection.stateUpdateHandler = { [self] state in
                MainActor.assumeIsolated {
                    switch state {
                    case .ready: send(command)
                    case .failed, .waiting, .cancelled: finish(.failure(ConnectionError.unavailable))
                    default: break
                    }
                }
            }
            connection.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.finish(.failure(ConnectionError.unavailable))
            }
        }

        private func send(_ command: Command) {
            connection.send(content: Data([command.rawValue]), completion: .contentProcessed { [weak self] error in
                MainActor.assumeIsolated {
                    if error == nil { self?.receive() }
                    else { self?.finish(.failure(ConnectionError.unavailable)) }
                }
            })
        }

        private func receive() {
            connection.receive(minimumIncompleteLength: WatchdogStatus.responseLength, maximumLength: WatchdogStatus.responseLength) {
                [weak self] data, _, _, error in
                MainActor.assumeIsolated {
                    if let data, let status = WatchdogStatus(bytes: data), error == nil {
                        self?.finish(.success(status))
                    } else {
                        self?.finish(.failure(ConnectionError.invalidResponse))
                    }
                }
            }
        }

        private func finish(_ result: Result<WatchdogStatus, Error>) {
            guard let continuation else { return }
            self.continuation = nil
            connection.stateUpdateHandler = nil
            connection.cancel()
            continuation.resume(with: result)
        }
    }
}
enum WatchdogInstallation: Equatable {
    case missing
    case outdated
    case stopped(URL)
    case running

    private static let identifier = "de.linolaske.waechter"

    @MainActor
    static func locate() -> Self {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .first { !$0.isTerminated }
        let url = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
        return classify(url: url, running: running != nil)
    }

    static func classify(url: URL?, running: Bool) -> Self {
        guard let url else { return running ? .running : .missing }
        let version = Bundle(url: url)?.object(forInfoDictionaryKey: "WatchdogProtocolVersion") as? Int ?? 0
        guard version >= WatchdogStatus.protocolVersion else { return .outdated }
        return running ? .running : .stopped(url)
    }

    @MainActor
    static func open(_ url: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
#endif
