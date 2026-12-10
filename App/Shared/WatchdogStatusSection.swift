#if os(macOS)
import SwiftUI

enum WatchdogPanelState {
    case loading(WatchdogStatus?)
    case available(WatchdogStatus)
    case unavailable(WatchdogStatus?)

    var status: WatchdogStatus? {
        switch self {
        case .loading(let status), .unavailable(let status): status
        case .available(let status): status
        }
    }

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }
}

@Observable
@MainActor
final class WatchdogPanel {
    private(set) var state: WatchdogPanelState = .loading(nil)
    private var lastSettled: WatchdogPanelState = .loading(nil)
    private var request = 0

    func load(_ command: WatchdogConnection.Command, onLoading: () -> Void = {}) async {
        guard !Task.isCancelled else { return }
        request += 1
        let current = request
        state = .loading(lastSettled.status)
        onLoading()

        let result = try? await WatchdogConnection.send(command)
        guard current == request else { return }
        guard !Task.isCancelled else {
            state = lastSettled
            return
        }
        if let result { lastSettled = .available(result) }
        else { lastSettled = .unavailable(lastSettled.status) }
        state = lastSettled
    }
}

struct WatchdogStatusSection: View {
    @State private var panel = WatchdogPanel()
    @State private var refreshCount = 0

    var body: some View {
        Section {
            WatchdogStatusContent(state: panel.state) { refreshCount += 1 }
                .task(id: refreshCount) { await panel.load(refreshCount == 0 ? .status : .refresh) }
        } header: {
            SectionHeaderLabel(title: "watchdog.title")
        }
    }
}

struct WatchdogStatusContent: View {
    let state: WatchdogPanelState
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if case .unavailable = state {
                Label("watchdog.unavailable", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                Text("watchdog.openHint")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
            if let status = state.status {
                Label(status.health.title, systemImage: status.health.symbol)
                    .font(.subheadline.weight(.semibold))
                if let time = status.checkedAt {
                    Text("watchdog.checkedAt \(time.formatted(date: .numeric, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                }
            }
            if state.isLoading {
                Label("watchdog.loading", systemImage: "hourglass")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
            Button("watchdog.refresh", action: refresh)
                .tapTarget()
                .disabled(state.isLoading)
        }
        .padding(.vertical, Space.xs)
    }
}

private extension WatchdogStatus.Health {
    var title: LocalizedStringKey {
        switch self {
        case .green: "watchdog.green"
        case .yellow: "watchdog.yellow"
        case .red: "watchdog.red"
        case .unknown: "watchdog.unknown"
        }
    }

    var symbol: String {
        switch self {
        case .green: "checkmark.circle"
        case .yellow: "exclamationmark.circle"
        case .red: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }
}

#if DEBUG
#Preview("Menüleiste · hell") {
    WatchdogStatusPreview(.available(WatchdogStatus(health: .green, checkedAt: Date())))
        .preferredColorScheme(.light)
}

#Preview("Menüleiste · dunkel") {
    WatchdogStatusPreview(.loading(nil)).preferredColorScheme(.dark)
}

#Preview("Menüleiste · größte Schrift") {
    WatchdogStatusPreview(.unavailable(nil)).dynamicTypeSize(.accessibility5)
}

private struct WatchdogStatusPreview: View {
    let state: WatchdogPanelState

    init(_ state: WatchdogPanelState) { self.state = state }

    var body: some View {
        WatchdogStatusContent(state: state, refresh: {})
            .padding(Space.page)
    }
}
#endif
#endif
