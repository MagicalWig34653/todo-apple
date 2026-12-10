#if DEBUG && os(macOS)
import Foundation

@MainActor
enum WatchdogAppProbe {
    static func run(_ arguments: [String]) async -> Never {
        guard arguments.count == 2 else { exit(64) }
        let fixture = URL(fileURLWithPath: arguments[1])
        do {
            _ = try Data(contentsOf: fixture)
            fputs("Sandbox allowed direct fixture access\n", stderr)
            exit(77)
        } catch {
            guard (error as NSError).code == NSFileReadNoPermissionError else {
                fputs("Unexpected direct fixture error: \(error)\n", stderr)
                exit(77)
            }
        }

        do {
            switch arguments[0] {
            case "status":
                describe(try await WatchdogConnection.send(.status))
            case "refresh":
                describe(try await WatchdogConnection.send(.refresh))
            case "verify-panel":
                await verifyPanel()
            case "verify-unavailable":
                let panel = WatchdogPanel(installation: { .running })
                await panel.load(.status)
                guard case .unavailable(.running, nil) = panel.state else { exit(65) }
                print("Panel settles when the connection fails")
            default:
                exit(64)
            }
            exit(0)
        } catch WatchdogConnection.ConnectionError.unavailable {
            print("unavailable")
            exit(75)
        } catch {
            fputs("Watchdog probe error: \(error)\n", stderr)
            exit(65)
        }
    }

    private static func describe(_ status: WatchdogStatus) {
        print("\(status.health) \(status.reason) \(Int(status.checkedAt?.timeIntervalSince1970 ?? 0))")
    }

    private static func verifyPanel() async {
        let panel = WatchdogPanel()
        var initial = panel.state
        await panel.load(.status) { initial = panel.state }
        guard case .loading(nil) = initial, case .available(let before) = panel.state,
              before.health == .green else { exit(65) }
        var loading = panel.state
        await panel.load(.refresh) { loading = panel.state }
        guard case .loading(let previous) = loading, previous == before,
              case .available(let after) = panel.state, after.health == .red, after.reason == .disk else { exit(65) }

        await panel.load(.refresh)
        guard case .available(after) = panel.state else { exit(65) }
        let cancelled = Task { @MainActor in
            await panel.load(.refresh) { withUnsafeCurrentTask { $0?.cancel() } }
        }
        await cancelled.value
        guard case .available(after) = panel.state else { exit(65) }
        print("Panel settles on success, unchanged status and cancellation")
    }
}
#endif
