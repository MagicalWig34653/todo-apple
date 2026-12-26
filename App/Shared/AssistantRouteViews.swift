import SwiftUI
import TodoCore

// MARK: Who answers (card 152C59C9, mock-ups chat-absender 5, 7, 8): picker at the field, sender of an answer, block box.

extension AssistantRoute {
    var color: Color { self == .api ? .routeAPI : .routeRunner }
    var tile: Color { self == .api ? .tilePurple : .tileTeal }
    var symbol: String { self == .api ? "cloud" : "laptopcomputer" }
    var name: String { String(localized: self == .api ? "assistant.route.api" : "assistant.route.runner") }
}

/// White symbol on the colour of the way.
private struct RouteTile: View {
    let route: AssistantRoute
    var dimmed = false
    var side: CGFloat = Space.xl

    var body: some View {
        Image(systemName: route.symbol).font(.caption.weight(.bold)).foregroundStyle(.white)
            .scaledSquare(side, relativeTo: .caption)
            .background(dimmed ? Color.tileGray : route.tile, in: Circle())
            .accessibilityHidden(true)
    }
}

/// "Assistent · API" / "Assistent · Runner" above an answer.
struct AssistantSender: View {
    let route: AssistantRoute

    var body: some View {
        HStack(spacing: Space.xs) {
            RouteTile(route: route, side: Space.l + Space.xs)
            Text("assistant.route.sender \(route.name)").font(.caption.weight(.bold)).foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistant.sender.\(route.rawValue)")
    }
}

/// The button at the field: shows the current way and opens "Wer antwortet dir?".
struct AssistantRoutePicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    let status: AssistantStatus
    @State private var open = false

    var body: some View {
        let route = status.chosenRoute
        Button { open = true } label: {
            HStack(spacing: Space.xs) {
                RouteTile(route: route)
                Text(verbatim: route.name).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, Space.s)
            .fixedSize()
            .frame(minHeight: TapTarget.minimum)
            .background(route.color.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("assistant.route.label \(route.name)"))
        .accessibilityIdentifier("assistant.route")
        .popover(isPresented: $open) {
            AssistantRouteMenu(status: status) { choice in
                open = false
                Task { await app.assistant.choose(choice, app) }
            }
            .presentationCompactAdaptation(typeSize.isAccessibilitySize ? .sheet : .popover)
        }
        #if DEBUG
        .task { if DebugLaunch.assistantPickerOpen { try? await Task.sleep(for: .seconds(1)); open = true } }
        #endif
    }
}

/// Both ways stay visible; one that does not work right now says why.
struct AssistantRouteMenu: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let status: AssistantStatus
    let choose: (AssistantRoute) -> Void

    var body: some View {
        if typeSize.isAccessibilitySize { ScrollView { rows } } else { rows }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("assistant.route.question").font(.footnote.weight(.bold)).foregroundStyle(Color.textSecondary)
                .padding(.horizontal, Space.s).padding(.top, Space.xs)
                .accessibilityAddTraits(.isHeader)
            ForEach(AssistantRoute.allCases, id: \.self) { row($0) }
        }
        .padding(Space.s)
        .frame(idealWidth: 320, maxWidth: typeSize.isAccessibilitySize ? .infinity : 320, alignment: .leading)
    }

    private func row(_ route: AssistantRoute) -> some View {
        let reason = self.reason(route)
        let chosen = status.chosenRoute == route
        return Button { choose(route) } label: {
            HStack(alignment: .top, spacing: Space.s) {
                RouteTile(route: route, dimmed: reason != nil, side: Space.xxl)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: route.name).font(.subheadline.weight(.bold))
                    Text(route == .api ? "assistant.route.api.hint" : "assistant.route.runner.hint")
                        .font(.footnote).foregroundStyle(Color.textSecondary)
                    if route == .api, let budget = status.budget, status.apiBlock != .limitReached {
                        Text("assistant.api.usage \(budget.spentText) \(String(budget.limitUSD))")
                            .font(.footnote).foregroundStyle(Color.textSecondary)
                            .accessibilityIdentifier("assistant.route.usage")
                    }
                    if let reason {
                        Text(verbatim: reason).font(.footnote.weight(.semibold)).foregroundStyle(Color.questionText)
                            .padding(.horizontal, Space.s).padding(.vertical, Space.xxs)
                            .background(Color.questionFill, in: RoundedRectangle(cornerRadius: Radius.s))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Color.brandText)
                    .opacity(chosen ? 1 : 0).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(Space.s)
            .background(chosen ? Color.canvasRaised : .clear, in: RoundedRectangle(cornerRadius: Radius.m))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("assistant.route.\(route.rawValue)")
    }

    private func reason(_ route: AssistantRoute) -> String? {
        switch route {
        case .api:
            if status.apiBlock == .limitReached, let budget = status.budget {
                return String(localized: "assistant.api.limit.reached \(budget.spentText) \(String(budget.limitUSD))")
            }
            return status.apiBlock.map { String(localized: $0.title) }
        case .runner:
            guard status.runner == "offline" else { return nil }
            if status.paired { return String(localized: "assistant.runner.offline") }
            guard let gap = status.gap else { return String(localized: "assistant.runner.unpaired") }
            return String(localized: gap.disabled ? "assistant.runner.disabled" : "assistant.runner.unfit")
        }
    }
}

extension AssistantAPIBlock {
    var title: String.LocalizationValue {
        switch self {
        case .noAccountRight: "assistant.api.noRight.title"
        case .noKey: "assistant.api.noKey.title"
        case .limitReached: "assistant.api.limit.title"
        case .projectNotReleased: "assistant.api.project.title"
        case .other: "assistant.api.other.title"
        }
    }

    /// Only administrators release accounts, so the text speaks to the one reading it (as the web app does).
    func explanation(isAdmin: Bool) -> String.LocalizationValue {
        switch self {
        case .noAccountRight: isAdmin ? "assistant.api.noRight.bodyAdmin" : "assistant.api.noRight.body"
        case .noKey: "assistant.api.noKey.body"
        case .limitReached: "assistant.api.limit.title"
        case .projectNotReleased: "assistant.api.project.body"
        case .other: "assistant.api.other.body"
        }
    }
}

/// The chosen way is the API and it cannot answer: why, and the one tap to the other way.
struct AssistantBlockBox: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let block: AssistantAPIBlock

    private var isAdmin: Bool { app.user?.isAdmin == true }

    private var explanation: String {
        guard block == .limitReached else { return String(localized: block.explanation(isAdmin: isAdmin)) }
        let day = AssistantBudget.resetDay(after: Date())
        return isAdmin ? String(localized: "assistant.api.limit.until.admin \(day)") : String(localized: "assistant.api.limit.until \(day)")
    }

    /// The Claude API settings exist once, in the web app; only administrators can change something there.
    private var settingsTitle: LocalizedStringKey? {
        guard isAdmin else { return nil }
        switch block {
        case .limitReached: return "assistant.api.changeLimit"
        case .projectNotReleased: return "assistant.api.openRelease"
        case .noAccountRight: return "assistant.api.openAccounts"
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(verbatim: String(localized: block.title)).font(.subheadline.weight(.bold))
            Text(verbatim: explanation).font(.subheadline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { buttons }
                VStack(alignment: .leading, spacing: Space.s) { buttons }
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.questionFill, in: RoundedRectangle(cornerRadius: Radius.l))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.apiBlocked")
    }

    @ViewBuilder private var buttons: some View {
        Button { Task { await app.assistant.choose(.runner, app) } } label: {
            Text("assistant.route.toRunner").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
        }
        // Gray fill: a white one on the amber box leaves the label below 4.5:1 in dark mode.
        .buttonStyle(.bordered).tint(.gray).tapTarget()
        .accessibilityIdentifier("assistant.toRunner")
        if let settingsTitle, let server = app.client?.baseURL {
            Button { openURL(server.appending(path: "settings/admin-claude-api")) } label: {
                Text(settingsTitle).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
            }
            .buttonStyle(.bordered).tint(.gray).tapTarget()
            .accessibilityIdentifier("assistant.apiSettings")
        }
    }
}

#Preview("Route menu") {
    AssistantRouteMenu(status: AssistantStatus(available: true, paired: true, route: .api, apiBlock: .limitReached)) { _ in }
}
#Preview("Route menu dark") {
    AssistantRouteMenu(status: AssistantStatus(available: true, runner: "online", route: .runner)) { _ in }.preferredColorScheme(.dark)
}
#Preview("Route menu accessibility5") {
    AssistantRouteMenu(status: AssistantStatus(available: true, route: .runner, apiBlock: .noKey)) { _ in }
        .dynamicTypeSize(.accessibility5)
}

#if DEBUG
extension DebugLaunch {
    /// `TODO_DEBUG_ASSISTANT=answers|picker|blocked|limit|failed|writing|loading|loadFailed|noRight|empty`: the real assistant views with sample data, no server.
    static var assistantSample: String? { ProcessInfo.processInfo.environment["TODO_DEBUG_ASSISTANT"] }
    static var assistantPickerOpen: Bool { assistantSample == "picker" }
}

struct AssistantSampleScreen: View {
    @State private var model: AppModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    private var compact: Bool { width == .compact }
    #else
    private let compact = false
    #endif

    init(state: String) {
        let model = AppModel()
        let conversation = UUID()
        func message(_ role: AssistantMessage.Role, _ text: String, _ route: AssistantRoute,
                     state: AssistantMessage.State = .answered, error: String? = nil) -> AssistantMessage {
            AssistantMessage(id: UUID(), conversationID: conversation, role: role, text: text, createdAt: Date(), state: state,
                             waitReason: nil, retryAt: nil, progress: nil, error: error, sources: nil, route: route)
        }
        var messages = [message(.user, "Was braucht mich heute?", .api),
                        message(.assistant, "Eine Rückfrage und ein Review warten auf dich.", .api),
                        message(.user, "Was ist mit dem Export?", .runner),
                        message(.assistant, "Die PDF-Ansicht fehlt noch, sonst ist alles fertig.", .runner)]
        if state == "writing" { messages.append(message(.user, "Schaffen wir Freitag?", .api, state: .answering)) }
        if state == "failed" { messages.append(message(.user, "Schaffen wir Freitag?", .api, state: .failed, error: "api_unavailable")) }
        let blocked = state == "blocked"
        model.assistant.status = AssistantStatus(available: true, runner: blocked ? "online" : "offline", paired: true,
                                                 route: ["blocked", "writing", "failed"].contains(state) ? .api : .runner, apiBlock: blocked ? .projectNotReleased : nil)
        model.assistant.status?.budget = AssistantBudget(spentUSD: 12, limitUSD: 200)
        if state == "limit" { model.assistant.status?.route = .api; model.assistant.status?.apiBlock = .limitReached }
        model.assistant.messages = ["limit", "empty"].contains(state) ? [] : messages
        if state == "loading" { model.assistant.messages = nil }
        if state == "loadFailed" { model.assistant.messages = nil; model.assistant.loadFailed = true }
        if state == "noRight" { model.assistant.status?.route = .api; model.assistant.status?.apiBlock = .noAccountRight }
        let project = Project(id: UUID(), parentID: nil, name: "Umzug", version: 1)
        model.projects = [project]
        model.selection = .project(project.id)
        model.user = User(id: UUID(), displayName: "Lina", isAdmin: true, username: nil)
        model.assistant.started = true
        if blocked { model.assistant.draft = "Und wann ist der Export fertig?" }
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if compact {
                AssistantPanel(style: .sheet)
            } else {
                HStack(spacing: 0) {
                    Color.canvasRaised
                    Divider()
                    AssistantPanel(style: .column).containerRelativeFrame(.horizontal) { width, _ in width * 0.45 }
                }
            }
        }
        .environment(model)
    }
}

#Preview("Assistant answers") { AssistantSampleScreen(state: "answers") }
#Preview("Assistant blocked dark") { AssistantSampleScreen(state: "blocked").preferredColorScheme(.dark) }
#Preview("Assistant failed accessibility5") { AssistantSampleScreen(state: "failed").dynamicTypeSize(.accessibility5) }
#endif
