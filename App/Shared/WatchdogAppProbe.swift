#if DEBUG && os(macOS)
import AppKit
import SwiftUI

@MainActor
enum WatchdogAppProbe {
    static func run(_ arguments: [String]) async -> Never {
        guard arguments.count >= 2 else { exit(64) }
        // The watcher reads the fixture from a private path. The sandboxed product must be denied direct access.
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
            case "capture":
                guard arguments.count == 3 else { exit(64) }
                try await capture(arguments[2] == "dark" ? .dark : .light)
            case "capture-unavailable":
                guard arguments.count == 3 else { exit(64) }
                let panel = WatchdogPanel()
                await panel.load(.status)
                guard case .unavailable(nil) = panel.state else { exit(65) }
                let scheme: ColorScheme = arguments[2] == "dark" ? .dark : .light
                try render(panel.state, scheme: scheme, compact: true)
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
        print("\(status.health) \(Int(status.checkedAt?.timeIntervalSince1970 ?? 0))")
    }

    private static func capture(_ scheme: ColorScheme) async throws {
        let panel = WatchdogPanel()
        var initial = panel.state
        await panel.load(.status) { initial = panel.state }
        guard case .loading(nil) = initial, case .available(let before) = panel.state,
              before.health == .green else { exit(65) }
        try render(panel.state, scheme: scheme)
        var loading = panel.state
        await panel.load(.refresh) { loading = panel.state }
        guard case .loading(let previous) = loading, previous == before,
              case .available(let after) = panel.state, after.health == .red else { exit(65) }
        try render(loading, scheme: scheme)
        try render(panel.state, scheme: scheme)

        // The spinner must also settle if the watcher returns the same status, or the view leaves mid-request.
        await panel.load(.refresh)
        guard case .available(after) = panel.state else { exit(65) }
        let cancelled = Task { @MainActor in
            await panel.load(.refresh) { withUnsafeCurrentTask { $0?.cancel() } }
        }
        await cancelled.value
        guard case .available(after) = panel.state else { exit(65) }
    }

    private static func render(_ state: WatchdogPanelState, scheme: ColorScheme, compact: Bool = false) throws {
        let snapshot = VStack(alignment: .leading, spacing: Space.m) {
            Text("view.runner").font(.title2.weight(.semibold))
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHeaderLabel(title: "watchdog.title")
                WatchdogStatusContent(state: state, refresh: {})
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: Radius.m))
        }
        .padding(Space.pageRegular)
        .frame(width: compact ? 390 : 620, alignment: .leading)
        .background(Color.canvas)
        .environment(\.colorScheme, scheme)
        .environment(\.locale, Locale(identifier: "de_DE"))
        .dynamicTypeSize(compact ? .accessibility5 : .large)

        let renderer = ImageRenderer(content: snapshot)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        print(png.base64EncodedString())
    }
}
#endif
