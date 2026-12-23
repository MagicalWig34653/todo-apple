#if os(macOS)
import AppKit
import Foundation
import Network
import TodoCore

/// The socket of the menu bar app („Todolino Wächter“) in the shared app group: one request, one JSON answer.
@MainActor
enum WatchdogConnection {
    enum ConnectionError: Error {
        case unavailable
        case invalidResponse
    }

    /// `action` nil reads the state; otherwise the fixed action is performed and the new state comes back.
    static func send(_ action: ThisMacAction? = nil) async throws -> ThisMacSnapshot {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WatchdogAppGroup") as? String,
              !group.hasPrefix("."),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw ConnectionError.unavailable
        }
        var request = Data([0x44])  // "D"
        if let action { request = Data([0x41]) + (try JSONEncoder().encode(action)) + Data([0x0A]) }  // "A" …\n
        let connection = NWConnection(to: .unix(path: container.appendingPathComponent("v1").path), using: .tcp)
        let data = try await withCheckedThrowingContinuation { continuation in
            Exchange(connection: connection, continuation: continuation).start(request)
        }
        do { return try ThisMacSnapshot.decode(data) } catch { throw ConnectionError.invalidResponse }
    }

    @MainActor
    private final class Exchange {
        private let connection: NWConnection
        private var continuation: CheckedContinuation<Data, Error>?
        private var answer = Data()

        init(connection: NWConnection, continuation: CheckedContinuation<Data, Error>) {
            self.connection = connection
            self.continuation = continuation
        }

        func start(_ request: Data) {
            // Callbacks are serialized on the main queue. Retain the exchange until it completes or times out.
            connection.stateUpdateHandler = { [self] state in
                MainActor.assumeIsolated {
                    switch state {
                    case .ready: send(request)
                    case .failed, .waiting, .cancelled: finish(.failure(ConnectionError.unavailable))
                    default: break
                    }
                }
            }
            connection.start(queue: .main)
            // The menu bar may have to ask the runner first (doctor, pause).
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
                self?.finish(.failure(ConnectionError.unavailable))
            }
        }

        private func send(_ request: Data) {
            connection.send(content: request, completion: .contentProcessed { [weak self] error in
                MainActor.assumeIsolated {
                    if error == nil { self?.receive() }
                    else { self?.finish(.failure(ConnectionError.unavailable)) }
                }
            })
        }

        private func receive() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [weak self] data, _, isComplete, error in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let data { self.answer.append(data) }
                    if isComplete { self.finish(self.answer.isEmpty ? .failure(ConnectionError.invalidResponse) : .success(self.answer)) }
                    else if error != nil || self.answer.count > 4 << 20 { self.finish(.failure(ConnectionError.invalidResponse)) }
                    else { self.receive() }
                }
            }
        }

        private func finish(_ result: Result<Data, Error>) {
            guard let continuation else { return }
            self.continuation = nil
            connection.stateUpdateHandler = nil
            connection.cancel()
            continuation.resume(with: result)
        }
    }
}

/// The fixed actions the menu bar accepts (`AppAktion` in the Wächter).
struct ThisMacAction: Encodable, Equatable {
    let action: String
    var runID: String?
    var on: Bool?
    var value: Int?
    var server: String?
    var code: String?
    var path: String?
    var key: String?
    var argv: [String]?

    static let pause = Self(action: "pause"), resume = Self(action: "resume"), signOut = Self(action: "signOut")
    static let check = Self(action: "check")
    static let installRunner = Self(action: "installRunner")
    static func cancel(_ run: UUID) -> Self { Self(action: "cancel", runID: run.uuidString) }
    static func plannedStarts(_ on: Bool) -> Self { Self(action: "plannedStarts", on: on) }
    static func powerLimit(_ on: Bool) -> Self { Self(action: "powerLimit", on: on) }
    static func autostart(_ on: Bool) -> Self { Self(action: "autostart", on: on) }
    static func pCores(_ value: Int) -> Self { Self(action: "pCores", value: value) }
    static func signIn(_ server: String) -> Self { Self(action: "signIn", server: server) }
    static func pair(server: String, code: String) -> Self { Self(action: "pair", server: server, code: code) }
    static func approve(_ path: String) -> Self { Self(action: "approve", path: path) }
    static func revoke(_ key: String) -> Self { Self(action: "revoke", key: key) }
    static func validation(_ key: String, _ argv: [String]) -> Self { Self(action: "validation", key: key, argv: argv) }
    static let unpair = Self(action: "unpair")
}

enum WatchdogInstallation: Equatable {
    case missing
    case outdated
    case stopped(URL)
    case running

    private static let identifier = "de.linolaske.waechter"
    /// Version 3 added the JSON state and the actions of „Dieser Mac“.
    static let protocolVersion = 4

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
        guard version >= protocolVersion else { return .outdated }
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
