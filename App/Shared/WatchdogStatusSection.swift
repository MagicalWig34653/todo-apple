#if os(macOS)
import SwiftUI

enum WatchdogPanelState {
    case loading(WatchdogStatus?)
    case available(WatchdogStatus)
    case unavailable(WatchdogInstallation, WatchdogStatus?)

    var status: WatchdogStatus? {
        switch self {
        case .loading(let status), .unavailable(_, let status): status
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
    private let installation: @MainActor () -> WatchdogInstallation
    private let reader: (WatchdogConnection.Command) async throws -> WatchdogStatus

    init(installation: @escaping @MainActor () -> WatchdogInstallation = { WatchdogInstallation.locate() },
         reader: @escaping (WatchdogConnection.Command) async throws -> WatchdogStatus = { try await WatchdogConnection.send($0) }) {
        self.installation = installation
        self.reader = reader
    }

    func load(_ command: WatchdogConnection.Command, opening url: URL? = nil, onLoading: () -> Void = {}) async {
        guard !Task.isCancelled else { return }
        request += 1
        let current = request
        state = .loading(lastSettled.status)
        onLoading()

        let result = await read(command, opening: url)
        guard current == request else { return }
        guard !Task.isCancelled else {
            state = lastSettled
            return
        }
        if let result { lastSettled = .available(result) }
        else { lastSettled = .unavailable(installation(), lastSettled.status) }
        state = lastSettled
    }

    private func read(_ command: WatchdogConnection.Command, opening url: URL?) async -> WatchdogStatus? {
        guard let url else { return try? await reader(command) }
        do { try await WatchdogInstallation.open(url) } catch { return nil }

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(4)
        repeat {
            if let result = try? await reader(.status) { return result }
            try? await Task.sleep(for: .milliseconds(200))
        } while !Task.isCancelled && clock.now < deadline
        return nil
    }
}

#if DEBUG
extension EnvironmentValues {
    @Entry var watchdogSnapshot: WatchdogPanelState? = nil
}
#endif

struct WatchdogStatusSection: View {
    @State private var panel = WatchdogPanel()
    @State private var refreshCount = 0
    @State private var opening: URL?
    #if DEBUG
    @Environment(\.watchdogSnapshot) private var snapshot
    #endif

    var body: some View {
        Section {
            #if DEBUG
            if let snapshot {
                WatchdogStatusContent(state: snapshot, action: { _ in })
            } else {
                interactive
            }
            #else
            interactive
            #endif
        } header: {
            SectionHeaderLabel(title: "watchdog.title")
        }
    }

    private var interactive: some View {
        WatchdogStatusContent(state: panel.state) { url in
            opening = url
            refreshCount += 1
        }
        .task(id: refreshCount) {
            let url = opening
            opening = nil
            await panel.load(refreshCount == 0 ? .status : .refresh, opening: url)
        }
    }
}

struct WatchdogStatusContent: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let state: WatchdogPanelState
    let action: (URL?) -> Void

    private var heading: Font { (textSize.isAccessibilitySize ? Font.title2 : .subheadline).weight(.semibold) }
    private var detail: Font { textSize.isAccessibilitySize ? .title3 : .footnote }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            switch state {
            case .unavailable(let installation, let last):
                unavailable(installation)
                if let last { lastSummary(last) }
            case .loading(let last):
                if let last { lastSummary(last) }
                Label("watchdog.loading", systemImage: "hourglass")
                    .font(detail)
                    .foregroundStyle(Color.textSecondary)
                button("watchdog.refresh")
            case .available(let status):
                statusView(status)
                if let time = status.checkedAt { timeLabel(time, last: status.health == .unknown) }
                button(status.health == .unknown ? "watchdog.check" : "watchdog.refresh")
            }
        }
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func statusView(_ status: WatchdogStatus) -> some View {
        switch status.health {
        case .green:
            Label { Text("watchdog.green") } icon: { Image(systemName: "circle.fill").foregroundStyle(Color.dueToday) }
                .font(heading)
        case .yellow:
            banner("watchdog.yellow", detail: status.reason.message(for: .yellow),
                   symbol: "exclamationmark.triangle.fill", tint: .dueTomorrow)
        case .red:
            banner("watchdog.red", detail: status.reason.message(for: .red),
                   symbol: "exclamationmark.octagon.fill", tint: .dueOverdue)
        case .unknown:
            banner("watchdog.unknown", detail: status.reason.message(for: .unknown),
                   symbol: "questionmark.square.fill", tint: .textSecondary)
        }
    }

    @ViewBuilder private func unavailable(_ installation: WatchdogInstallation) -> some View {
        switch installation {
        case .missing:
            banner("watchdog.missing", detail: "watchdog.installHint", symbol: "xmark.circle.fill", tint: .dueOverdue)
            button("watchdog.check")
        case .outdated:
            banner("watchdog.outdated", detail: "watchdog.updateHint", symbol: "arrow.down.circle.fill", tint: .dueOverdue)
            button("watchdog.check")
        case .stopped(let url):
            banner("watchdog.stopped", detail: "watchdog.openHint", symbol: "xmark.circle.fill", tint: .dueOverdue)
            button("watchdog.open", url: url)
        case .running:
            banner("watchdog.unavailable", detail: "watchdog.retryHint", symbol: "xmark.circle.fill", tint: .dueOverdue)
            button("watchdog.check")
        }
    }

    private func banner(_ title: LocalizedStringKey, detail message: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
                .font(heading)
            Text(message).font(detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: Radius.s))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.s).strokeBorder(tint.opacity(0.35))
        }
        .accessibilityElement(children: .combine)
    }

    private func lastSummary(_ status: WatchdogStatus) -> some View {
        let health: LocalizedStringResource = switch status.health {
        case .green: "watchdog.green"
        case .yellow: "watchdog.yellow"
        case .red: "watchdog.red"
        case .unknown: "watchdog.unknown"
        }
        return VStack(alignment: .leading, spacing: Space.xxs) {
            Text("watchdog.lastStatus \(String(localized: health))")
                .font(detail)
                .foregroundStyle(Color.textSecondary)
            if let time = status.checkedAt { timeLabel(time, last: false) }
        }
        .accessibilityElement(children: .combine)
    }

    private func timeLabel(_ time: Date, last: Bool) -> some View {
        let display = time.formatted(date: .numeric, time: .shortened)
        return Text(last ? "watchdog.lastAt \(display)" : "watchdog.checkedAt \(display)")
            .font(detail)
            .foregroundStyle(Color.textSecondary)
    }

    private func button(_ title: LocalizedStringKey, url: URL? = nil) -> some View {
        Button { action(url) } label: {
            Text(title)
                .font(detail.weight(.medium))
                .modifier(ProminentLabelColor())
        }
        .buttonStyle(.borderedProminent)
        .tint(.priority(1))
        .tapTarget()
        .disabled(state.isLoading)
    }
}

private extension WatchdogStatus.Reason {
    func message(for health: WatchdogStatus.Health) -> LocalizedStringKey {
        switch self {
        case .disk: health == .red ? "watchdog.diskCritical" : "watchdog.diskLow"
        case .claude: health == .red ? "watchdog.claudeCritical" : "watchdog.claudeLow"
        case .codex: "watchdog.codexLow"
        case .stale: "watchdog.staleHint"
        case .invalidData: "watchdog.invalidHint"
        case .missingData, .none: "watchdog.dataHint"
        }
    }
}
#endif
