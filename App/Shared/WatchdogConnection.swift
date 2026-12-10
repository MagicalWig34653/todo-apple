#if os(macOS)
import Foundation
import Network

struct WatchdogStatus: Equatable {
    enum Health: UInt8 {
        case unknown = 0
        case green = 1
        case yellow = 2
        case red = 3
    }

    let health: Health
    let checkedAt: Date?

    init(health: Health, checkedAt: Date?) {
        self.health = health
        self.checkedAt = checkedAt
    }

    // v1: one health byte, followed by an unsigned big-endian Unix timestamp (zero means no timestamp).
    static let responseLength = 9

    init?(bytes: Data) {
        guard bytes.count == Self.responseLength, let tag = bytes.first, let health = Health(rawValue: tag) else {
            return nil
        }
        let seconds = bytes.dropFirst().reduce(UInt64.zero) { ($0 << 8) | UInt64($1) }
        self.init(health: health, checkedAt: seconds == 0 ? nil : Date(timeIntervalSince1970: TimeInterval(seconds)))
    }
}

@MainActor
enum WatchdogConnection {
    enum Command: UInt8 {
        case status = 0x73
        case refresh = 0x72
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
#endif
