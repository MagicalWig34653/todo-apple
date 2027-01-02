import SwiftUI
import TodoCore

// MARK: Assistant: sheet on the iPhone, right column on iPad and Mac (concept §10.11, mock-ups apple-*-assistent r3).

/// The button "Assistent" in the bar; it keeps its word on every width and shows whether the assistant is open.
struct AssistantButton: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button { app.toggleAssistant() } label: {
            Text("assistant.title").fontWeight(.semibold)
                .padding(.horizontal, Space.s).padding(.vertical, Space.xxs)
                .background(app.assistant.isOpen ? Color.brand.opacity(0.14) : .clear, in: Capsule())
        }
        .accessibilityValue(app.assistant.isOpen ? Text("assistant.opened") : Text(verbatim: ""))
        .accessibilityIdentifier("assistant.open")
    }
}

struct AssistantPanel: View {
    enum Style { case sheet, column }
    let style: Style
    @Environment(AppModel.self) private var app

    private var assistant: AssistantModel { app.assistant }
    private var ready: Bool { assistant.started && assistant.status?.available == true }
    private var viewContext: AssistantViewContext { app.assistantViewContext }
    private var context: AssistantViewContext { assistant.detached == viewContext ? .none : viewContext }

    var body: some View {
        Group {
            switch style {
            case .sheet:
                NavigationStack {
                    content
                        // The long way back fills the bar ("Assistent" was cut to "Assi…"); the page has its own heading.
                        .navigationTitle(ready && assistant.showsHistory ? Text(verbatim: "") : Text("assistant.title"))
                        #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            if ready {
                                ToolbarItem(placement: .cancellationAction) { historyToggle }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("done") { assistant.close() }.accessibilityIdentifier("assistant.done")
                            }
                        }
                }
            case .column:
                VStack(spacing: 0) {
                    columnHeader
                    Divider()
                    content
                }
                .background(Color.canvas)
            }
        }
        .tint(.brandText)
        .task(id: assistant.reloads) {
            await assistant.start(app)
            await assistant.poll(app)
        }
        .onChange(of: viewContext) { assistant.detached = nil }
        // The release for the API depends on the project in view.
        .onChange(of: context.projectID) { Task { await assistant.loadStatus(app) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.panel")
    }

    private var columnHeader: some View {
        HStack(spacing: Space.s) {
            Text("assistant.title").font(.headline).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.s)
            if ready {
                historyToggle.buttonStyle(AssistantButtonStyle())
                if !assistant.showsHistory, assistant.conversationID != nil {
                    Button("assistant.new") { assistant.show(nil) }.buttonStyle(AssistantButtonStyle()).accessibilityIdentifier("assistant.new")
                }
            }
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
    }

    private var historyToggle: some View {
        Button(assistant.showsHistory ? "assistant.history.back" : "assistant.history") {
            assistant.showsHistory.toggle()
            if assistant.showsHistory {
                assistant.deleteFailed = false
                Task { await assistant.loadConversations(app) }
            }
        }
        .accessibilityIdentifier("assistant.history")
    }

    private var content: some View {
        VStack(spacing: 0) {
            if ready, !assistant.showsHistory {
                contextLine
                Divider()
            }
            if assistant.statusFailed, assistant.status == nil {
                AssistantFailure(id: "assistant.statusFailed") { Task { await assistant.start(app) } }
                Spacer()
            } else if !assistant.started {
                loading
                Spacer()
            } else if let status = assistant.status {
                if !status.available { AssistantBlocked(status: status, projectID: context.projectID, leave: leave) }
                else if assistant.showsHistory { AssistantHistory() }
                else { AssistantConversationView(status: status, context: context, leave: leave) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
    }

    private var loading: some View {
        HStack(spacing: Space.s) {
            ProgressView()
            Text("assistant.loading").font(.subheadline).foregroundStyle(Color.textSecondary)
        }
        .padding(Space.l)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistant.loading")
    }

    private var contextLine: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ChatFlowLayout(spacing: Space.s, lineSpacing: Space.xs) {
                Text("assistant.context.label").font(.footnote).foregroundStyle(Color.textSecondary).frame(minHeight: Space.xl + Space.xs)
                if let label = contextLabel, context != .none {
                    HStack(spacing: 0) {
                        Text(verbatim: label).font(.footnote.weight(.semibold)).lineLimit(1).truncationMode(.middle).padding(.leading, Space.s)
                        Button { assistant.detached = viewContext } label: {
                            Image(systemName: "xmark").font(.caption2.weight(.bold)).frame(width: 28, height: 28).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("assistant.context.remove \(label)"))
                        .accessibilityIdentifier("assistant.context.remove")
                    }
                    .foregroundStyle(Color.brandText)
                    .frame(maxWidth: 280, alignment: .leading)
                    .fixedSize()
                    .background(Color.brand.opacity(0.12), in: Capsule())
                } else {
                    Text("assistant.context.none").font(.footnote).foregroundStyle(Color.textSecondary).frame(minHeight: Space.xl + Space.xs)
                }
            }
            Text("assistant.private").font(.footnote).foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.l).padding(.vertical, Space.s)
    }

    private var contextLabel: String? {
        switch viewContext {
        case .none: nil
        case .project(_, let label): String(localized: "assistant.context.project \(label)")
        case .task(_, _, let label): String(localized: "assistant.context.task \(label)")
        }
    }

    /// Leaves for a card or the project chat. The sheet steps aside first; the column stays where it is.
    private func leave(_ go: @escaping () -> Void) {
        guard style == .sheet else { go(); return }
        assistant.afterClose = go
        assistant.close()
    }
}

private struct AssistantFailure: View {
    let id: String
    let reload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("assistant.loadFailed").font(.subheadline)
            Button("assistant.reload", action: reload).buttonStyle(AssistantButtonStyle()).tapTarget()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.l)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}

/// "Der Assistent ist vorerst nur für Lino und Vaty da." (§10.7).
private struct AssistantBlocked: View {
    @Environment(AppModel.self) private var app
    let status: AssistantStatus
    let projectID: UUID?
    let leave: (@escaping () -> Void) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: Space.m) {
                Text("assistant.blocked.title").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text("assistant.blocked.hint").font(.subheadline).foregroundStyle(Color.textSecondary)
                switch status.requestStep {
                case .ask:
                    Button { Task { await app.assistant.askForAccess(app) } } label: { Text("assistant.blocked.ask").frame(maxWidth: .infinity) }
                        .buttonStyle(.primaryKey).disabled(app.assistant.asking)
                case .asked: note("assistant.blocked.asked", id: "assistant.asked")
                case .declined: note("assistant.blocked.declined", id: "assistant.declined")
                case .unavailable: EmptyView()
                }
                if app.assistant.askFailed {
                    Text("assistant.blocked.askFailed").font(.footnote).foregroundStyle(Color.dueOverdue)
                }
                Button { leave { app.openProjectChat(projectID) } } label: { Text("assistant.toProjectChat").frame(maxWidth: .infinity) }
                    .buttonStyle(AssistantButtonStyle())
            }
            .multilineTextAlignment(.center)
            .padding(Space.xl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("assistant.blocked")
        }
    }

    private func note(_ key: LocalizedStringKey, id: String) -> some View {
        Text(key).font(.subheadline.weight(.semibold)).padding(Space.m).frame(maxWidth: .infinity)
            .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.m))
            .accessibilityIdentifier(id)
    }
}

/// Earlier conversations: first question, date, context, number of messages; each opens, "Löschen" removes one (§10.4).
private struct AssistantHistory: View {
    @Environment(AppModel.self) private var app
    /// Conversation whose deletion waits for the confirmation.
    @State private var confirming: UUID?
    @AccessibilityFocusState private var questionFocused: Bool

    private var assistant: AssistantModel { app.assistant }

    var body: some View {
        ScrollViewReader { proxy in
            list.onChange(of: confirming) { if let confirming { withAnimation { proxy.scrollTo(confirming) } } }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("assistant.history.title").font(.headline).accessibilityAddTraits(.isHeader)
                Text("assistant.privateMany").font(.footnote).foregroundStyle(Color.textSecondary)
                if assistant.historyFailed {
                    AssistantFailure(id: "assistant.history.failed") { Task { await assistant.loadConversations(app) } }
                } else if let list = assistant.conversations {
                    if list.isEmpty { Text("assistant.history.empty").font(.subheadline).foregroundStyle(Color.textSecondary) }
                    ForEach(list) { row($0) }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(Space.l)
                }
                if assistant.deleteFailed { Text("assistant.actionFailed").font(.footnote).foregroundStyle(Color.dueOverdue) }
                Button { assistant.show(nil) } label: { Text("assistant.history.new").frame(maxWidth: .infinity) }
                    .buttonStyle(AssistantButtonStyle()).padding(.top, Space.s)
            }
            .padding(Space.l)
        }
    }

    private func row(_ conversation: AssistantConversation) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .center, spacing: Space.s) {
                Button { assistant.show(conversation.id); Task { await assistant.loadMessages(app) } } label: {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: ChatRefs.plainText(conversation.title)).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text(verbatim: line(conversation)).font(.caption).foregroundStyle(Color.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("assistant.conversation.row")
                if confirming != conversation.id {
                    // Own red instead of the destructive role: the system red is too faint on this fill (below 4.5:1).
                    Button { confirming = conversation.id } label: { Text("assistant.history.delete").foregroundStyle(Color.dueOverdue) }
                        .buttonStyle(.borderless).font(.subheadline).tapTarget()
                        .accessibilityLabel(Text("assistant.history.deleteLabel \(ChatRefs.plainText(conversation.title))"))
                }
            }
            if confirming == conversation.id { confirmation(conversation) }
        }
        .padding(Space.m)
        .background(conversation.id == assistant.conversationID ? Color.brand.opacity(0.12) : Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
    }

    /// Gone for good on the server, so ask first. Asked in the row and not in a system dialog: its destructive red on the
    /// glass popover reaches only 2.9:1, and on iPhone and iPad it has no visible "Abbrechen".
    private func confirmation(_ conversation: AssistantConversation) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Divider()
            Text("assistant.history.confirmTitle").font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader).accessibilityFocused($questionFocused)
            Text("assistant.history.confirmMessage \(ChatRefs.plainText(conversation.title))").font(.footnote)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { answers(conversation) }
                VStack(alignment: .leading, spacing: Space.s) { answers(conversation) }
            }
        }
        .onAppear { questionFocused = true }
    }

    @ViewBuilder private func answers(_ conversation: AssistantConversation) -> some View {
        Button("cancel") { confirming = nil }
            .buttonStyle(AssistantButtonStyle(color: .primary))
            .accessibilityIdentifier("assistant.history.cancel")
        Button("assistant.history.confirm") {
            confirming = nil
            Task { await assistant.delete(conversation.id, app) }
        }
        .buttonStyle(AssistantButtonStyle(color: .dueOverdue))
    }

    private func line(_ c: AssistantConversation) -> String {
        let label = c.context?.label ?? ""
        let place: String = switch c.context?.kind {
        case "task" where !label.isEmpty: String(localized: "assistant.context.task \(label)")
        case "project" where !label.isEmpty: String(localized: "assistant.context.project \(label)")
        default: String(localized: "assistant.history.allProjects")
        }
        return [ChatWording.clock(c.updatedAt), place, AssistantWording.messageCount(c.messageCount)].joined(separator: " · ")
    }
}

private struct AssistantConversationView: View {
    @Environment(AppModel.self) private var app
    let status: AssistantStatus
    let context: AssistantViewContext
    let leave: (@escaping () -> Void) -> Void
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var assistant: AssistantModel { app.assistant }
    private var messages: [AssistantMessage] { assistant.messages ?? [] }
    private var open: AssistantMessage? { AssistantRules.pendingQuestion(messages) }
    private var waitsForRunner: Bool { open?.notice == .runnerOffline }
    private var empty: Bool { assistant.messages?.isEmpty == true && assistant.outgoing == nil }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s) {
                    if assistant.loadFailed {
                        AssistantFailure(id: "assistant.loadFailed") { Task { await assistant.loadMessages(app) } }
                    } else if assistant.messages == nil {
                        ProgressView().frame(maxWidth: .infinity).padding(Space.xl).accessibilityLabel(Text("assistant.loading"))
                    } else if empty {
                        emptyState
                    }
                    let switches = AssistantRules.routeSwitches(messages)
                    ForEach(messages) { message in
                        if let route = switches[message.id] { switchLine(route) }
                        if message.hasBubble { bubble(message) }
                        if let action = message.action {
                            AssistantActionCard(message: message, action: action) { leave { app.open(.task(taskID: action.taskID, projectID: action.projectID)) } }
                                .id("action-\(message.id)")
                        }
                        if message.id == open?.id { notice(message) }
                    }
                    if let outgoing = assistant.outgoing { outgoingRow(outgoing) }
                    if let block = status.sendBlock { AssistantBlockBox(block: block) }
                    if assistant.routeFailed { Text("assistant.route.failed").font(.footnote).foregroundStyle(Color.dueOverdue) }
                    if assistant.actionFailed { Text("assistant.actionFailed").font(.footnote).foregroundStyle(Color.dueOverdue) }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(Space.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages, initial: true) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: assistant.outgoing) { proxy.scrollTo("end", anchor: .bottom) }
            .task(id: assistant.editingAction) {
                guard let id = assistant.editingAction else { return }
                try? await Task.sleep(for: .milliseconds(400))   // after the keyboard is up
                withAnimation { proxy.scrollTo("action-\(id)", anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if assistant.editingAction == nil { composer } }
    }

    private var emptyState: some View {
        VStack(spacing: Space.m) {
            Text("assistant.empty.title").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("assistant.empty.body").font(.subheadline).foregroundStyle(Color.textSecondary)
            ForEach(context.suggestions, id: \.self) { suggestion in
                let text = wording(suggestion)
                Button { ask(text) } label: { Text(verbatim: text).frame(maxWidth: .infinity) }
                    .buttonStyle(AssistantButtonStyle())
                    .accessibilityIdentifier("assistant.suggestion")
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Space.m).padding(.vertical, Space.xl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.empty")
    }

    private func wording(_ suggestion: AssistantSuggestion) -> String {
        switch suggestion {
        case .today: String(localized: "assistant.suggest.today")
        case .overdue: String(localized: "assistant.suggest.overdue")
        case .week: String(localized: "assistant.suggest.week")
        case .summaryCard: String(localized: "assistant.suggest.summaryCard")
        case .openPoints: String(localized: "assistant.suggest.open")
        case .summaryProject(let name): String(localized: "assistant.suggest.summaryProject \(name)")
        }
    }

    private func bubble(_ message: AssistantMessage) -> some View {
        let mine = message.role == .user
        return VStack(alignment: .leading, spacing: Space.xs) {
            if mine { Text("assistant.me").font(.caption.weight(.bold)).foregroundStyle(Color.textSecondary) }
            else { AssistantSender(route: message.route ?? .runner) }
            if mine { ChatRefText(raw: message.text) } else { MarkdownBlocks(source: message.text).textSelection(.enabled) }
            if !mine, let sources = message.sources, !sources.isEmpty { sourceRow(sources) }
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .background(mine ? Color.brand.opacity(0.16) : (message.route ?? .runner).color.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.l))
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(mine ? .leading : .trailing, Space.xl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(mine ? "assistant.question" : "assistant.answer")
    }

    private func sourceRow(_ sources: [AssistantSource]) -> some View {
        // No extra line spacing: the tap targets already keep wrapped chips apart.
        ChatFlowLayout(spacing: Space.xs, lineSpacing: 0) {
            Text("assistant.sources").font(.caption).foregroundStyle(Color.textSecondary).tapTarget()
            ForEach(sources, id: \.self) { source in
                if source.isTask {
                    Button { leave { app.open(.task(taskID: source.id, projectID: source.projectID)) } } label: {
                        Text(verbatim: "# \(source.title)").font(.caption.weight(.semibold)).lineLimit(1).foregroundStyle(Color.brandText)
                            .padding(.horizontal, Space.s).padding(.vertical, Space.xs).frame(maxWidth: 240)
                            .fixedSize()
                            .background(Color.brand.opacity(0.10), in: Capsule())
                            .overlay(Capsule().inset(by: 0.5).stroke(Color.brand.opacity(0.55), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .tapTarget()
                    .accessibilityIdentifier("assistant.source")
                } else {
                    Text(verbatim: projectChatLabel(source)).font(.caption).foregroundStyle(Color.textSecondary).tapTarget()
                        .accessibilityIdentifier("assistant.source.chat")
                }
            }
        }
    }

    private func projectChatLabel(_ source: AssistantSource) -> String {
        guard let date = AssistantWording.shortDate(source.date) else { return String(localized: "assistant.source.projectChat") }
        return String(localized: "assistant.source.projectChatDate \(date)")
    }

    // MARK: Under an open question

    @ViewBuilder private func notice(_ message: AssistantMessage) -> some View {
        switch message.notice {
        case .working(let progress):
            VStack(alignment: .leading, spacing: Space.s) {
                AssistantSender(route: message.route ?? status.chosenRoute)
                Text(verbatim: progress ?? String(localized: (message.route ?? status.chosenRoute) == .api ? "assistant.working.api" : "assistant.working")).font(.subheadline)
                ProgressView().progressViewStyle(.linear)
                if message.canWithdraw { withdrawButton("assistant.cancel", message, id: "assistant.cancel") }
            }
            .modifier(AssistantBox(id: "assistant.working", fill: Color.canvasRaised))
        case .runnerOffline:
            VStack(alignment: .leading, spacing: Space.s) {
                Text(verbatim: awayTitle).font(.subheadline.weight(.bold))
                Text(verbatim: awayBody).font(.subheadline)
                Text("assistant.runnerOffline.note").font(.caption).foregroundStyle(Color.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) { awayButtons(message) }
                    VStack(alignment: .leading, spacing: Space.s) { awayButtons(message) }
                }
                if status.supportsRoutes, status.apiBlock == nil {
                    Button("assistant.api.askNow") { Task { await assistant.askViaAPI(message, context: context, app) } }
                        .buttonStyle(AssistantButtonStyle()).tapTarget()
                        .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.askViaAPI")
                }
            }
            .modifier(AssistantBox(id: "assistant.runnerOffline", fill: Color.questionFill))
        case .limit(let retryAt):
            VStack(alignment: .leading, spacing: Space.s) {
                Text(verbatim: limitText(retryAt)).font(.subheadline)
                if message.canWithdraw { withdrawButton("assistant.withdraw", message, id: "assistant.withdraw") }
            }
            .modifier(AssistantBox(id: "assistant.limit", fill: Color.questionFill))
        case .failed(let byRunner):
            VStack(alignment: .leading, spacing: Space.s) {
                Text(byRunner ? "assistant.failed.runner" : "assistant.failed.connection").font(.subheadline)
                Button("assistant.retry") { Task { await assistant.retry(message, app) } }
                    .buttonStyle(AssistantButtonStyle()).tapTarget()
                    .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.retry")
            }
            .modifier(AssistantBox(id: "assistant.failed", fill: Color.questionFill))
        case .apiFailed(let failure):
            VStack(alignment: .leading, spacing: Space.s) {
                AssistantSender(route: .api)
                Text(failureText(failure)).font(.subheadline)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) { apiFailedButtons(message) }
                    VStack(alignment: .leading, spacing: Space.s) { apiFailedButtons(message) }
                }
            }
            .modifier(AssistantBox(id: "assistant.failed", fill: Color.questionFill))
        case nil:
            EmptyView()
        }
    }

    private func failureText(_ failure: AssistantAPIFailure) -> LocalizedStringKey {
        switch failure {
        case .error: "assistant.failed.apiError"
        case .limit: "assistant.failed.apiLimit"
        case .unavailable: "assistant.failed.apiUnavailable"
        }
    }

    @ViewBuilder private func apiFailedButtons(_ message: AssistantMessage) -> some View {
        Button("assistant.retry") { Task { await assistant.retry(message, app) } }
            .buttonStyle(AssistantButtonStyle()).tapTarget()
            .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.retry")
        if status.chosenRoute == .api {
            Button("assistant.route.toRunner") { Task { await assistant.choose(.runner, app) } }
                .buttonStyle(AssistantButtonStyle()).tapTarget().accessibilityIdentifier("assistant.toRunner")
        }
    }

    private func switchLine(_ route: AssistantRoute) -> some View {
        Text(route == .api ? "assistant.route.switchedAPI" : "assistant.route.switchedRunner")
            .font(.caption).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.vertical, Space.xs)
    }

    @ViewBuilder private func awayButtons(_ message: AssistantMessage) -> some View {
        withdrawButton("assistant.withdraw", message, id: "assistant.withdraw")
        Button("assistant.toProjectChat") { leave { app.openProjectChat(context.projectID) } }
            .buttonStyle(AssistantButtonStyle()).tapTarget().accessibilityIdentifier("assistant.toChat")
    }

    private func withdrawButton(_ title: LocalizedStringKey, _ message: AssistantMessage, id: String) -> some View {
        Button(title) { Task { await assistant.withdraw(message, app) } }
            .buttonStyle(AssistantButtonStyle()).tapTarget()
            .disabled(assistant.busyID != nil).accessibilityIdentifier(id)
    }

    /// An own device is paired but cannot answer (only while no runner answers).
    private var gap: RunnerGap? { status.paired ? nil : status.gap }

    private var awayTitle: String {
        guard let gap else { return status.paired ? String(localized: "assistant.runnerOffline.title") : String(localized: "assistant.unpaired.title") }
        return gap.disabled ? String(localized: "assistant.disabled.title \(gap.name)") : String(localized: "assistant.unfit.title")
    }

    /// A notification is only named when it can arrive.
    private var awayBody: String {
        let body = if let gap {
            "\(String(localized: "assistant.saved")) \(gap.disabled ? String(localized: "assistant.disabled.body") : String(localized: "assistant.unfit.body \(gap.name)"))"
        } else if status.paired { String(localized: "assistant.runnerOffline.body") }
        else if app.user?.isAdmin == true { String(localized: "assistant.unpaired.bodyAdmin") }
        else { String(localized: "assistant.unpaired.body") }
        return status.notify ? "\(body) \(String(localized: "assistant.notifyThen"))" : body
    }

    private func limitText(_ retryAt: Date?) -> String {
        [String(localized: "assistant.limit.title"),
         retryAt.map { String(localized: "assistant.limit.from \($0.formatted(date: .omitted, time: .shortened))") },
         String(localized: "assistant.limit.saved")].compactMap { $0 }.joined(separator: " ")
    }

    private func outgoingRow(_ outgoing: AssistantModel.Outgoing) -> some View {
        VStack(alignment: .trailing, spacing: Space.xs) {
            ChatRefText(raw: outgoing.ask.text).padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Color.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.l))
            switch outgoing.state {
            case .sending: Text("chat.sending").font(.caption).foregroundStyle(Color.textSecondary)
            case .failed:
                Text("assistant.sendFailed").font(.caption).foregroundStyle(Color.dueOverdue)
                HStack(spacing: Space.s) {
                    Button("chat.resend") { Task { await assistant.deliver(outgoing.ask, app) } }.accessibilityIdentifier("assistant.resend")
                    Button("chat.discard", role: .destructive) { assistant.discardOutgoing() }
                }
                .buttonStyle(AssistantButtonStyle())
            case .rejected(let reason):
                Text("assistant.sendRejected \(reason)").font(.caption).foregroundStyle(Color.dueOverdue)
                Button("chat.discard", role: .destructive) { assistant.discardOutgoing() }.buttonStyle(AssistantButtonStyle())
            }
        }
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.outgoing")
    }

    // MARK: Field

    private var cards: [(id: UUID, title: String)] {
        app.tasks.filter { context.projectID == nil || $0.projectID == context.projectID }.map { (id: $0.id, title: $0.title) }
    }

    private var composer: some View {
        @Bindable var assistant = app.assistant
        let isEmpty = assistant.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: Space.xs) {
            ChatPickList(draft: $assistant.draft, picks: $assistant.draftRefs, cards: cards) { focused = true }
            inputBox(isEmpty: isEmpty)
            Text(hint).font(.caption).foregroundStyle(Color.textSecondary)
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .background(.bar)
    }

    /// Picker, text and send button in one frame in the colour of the chosen way; stacked at accessibility sizes.
    private func inputBox(isEmpty: Bool) -> some View {
        @Bindable var assistant = app.assistant
        let blocked = status.sendBlock != nil
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: Space.s))
        return layout {
            if status.supportsRoutes { AssistantRoutePicker(status: status) }
            TextField(accessible: blocked ? "assistant.placeholderBlocked" : waitsForRunner ? "assistant.placeholderWaiting"
                        : "assistant.placeholderShort", text: $assistant.draft, axis: .vertical)
                .font(.subheadline)
                .lineLimit(1...5).textFieldStyle(.plain).focused($focused)
                .frame(maxWidth: .infinity, minHeight: TapTarget.minimum, alignment: .leading)
                .accessibilityLabel(Text("assistant.fieldLabel"))
                .accessibilityIdentifier("assistant.field")
                #if os(macOS)
                .onSubmit { askDraft() }
                #endif
            Button { askDraft() } label: {
                Image(systemName: "paperplane.fill").foregroundStyle(Color.onBrand)
                    .scaledSquare(TapTarget.minimum)
                    .background(Color.brand, in: Circle())
                    .opacity(isEmpty || blocked || assistant.outgoing?.state == .sending ? 0.4 : 1)
            }
            .buttonStyle(.plain)
            .disabled(isEmpty || blocked || assistant.outgoing?.state == .sending)
            .accessibilityLabel(Text("assistant.send"))
            .accessibilityIdentifier("assistant.send")
        }
        .padding(.horizontal, Space.s).padding(.vertical, Space.xs)
        .background(Color.canvas, in: RoundedRectangle(cornerRadius: Radius.xl))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl)
            .strokeBorder(status.supportsRoutes ? status.chosenRoute.color : Color.hairline))
    }

    private var hint: LocalizedStringKey {
        switch status.composerLine(waiting: waitsForRunner) {
        case .online: "assistant.hint.online"
        case .offline: "assistant.hint.offline"
        case .unpaired: "assistant.hint.unpaired"
        case .unfit: "assistant.hint.unfit"
        case .disabled: "assistant.hint.disabled"
        case .api: "assistant.hint.api"
        case .apiBlocked: "assistant.hint.apiBlocked"
        }
    }

    private func askDraft() {
        ask(ChatRefs.expand(assistant.draft, picks: assistant.draftRefs), fromDraft: true)
    }

    private func ask(_ text: String, fromDraft: Bool = false) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, assistant.outgoing?.state != .sending,
              status.sendBlock == nil else { return }
        if fromDraft { assistant.draft = ""; assistant.draftRefs = [:] }
        focused = false
        assistant.send(text, context: context, app)
    }
}

/// "Kommentar · noch nicht gesendet" / "Auftrag ans Brain · noch nicht gesendet" (§10.5, mock-ups assistent r3): the exact
/// wording with its card; nothing goes out without the tap. Same words as the PWA (`assistantChat.action.*`).
private struct AssistantActionCard: View {
    @Environment(AppModel.self) private var app
    let message: AssistantMessage
    let action: AssistantAction
    let openCard: () -> Void
    @FocusState private var editing: Bool
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var cards: [TodoTask]?
    @State private var cardsFailed = false

    private var picking: Bool { action.state == .proposed && assistant.pickingAction == message.id }
    private var roleAsked: ShareRole? { action.projectID.flatMap { assistant.actionRoles[$0] } }
    private var buttons: [AssistantAction.Button] { action.buttons(editing: draft != nil, roleAsked: roleAsked != nil) }
    private var assistant: AssistantModel { app.assistant }
    private var draft: String? { action.state == .proposed ? assistant.actionDrafts[message.id] : nil }
    private var busy: Bool { assistant.busyID == message.id }
    private var comment: Bool { action.kind == .comment }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(titleColor)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("assistant.action.title")
            if action.state == .proposed { target }
            if picking { picker }
            if draft != nil {
                TextField(accessible: "assistant.action.field", text: Binding(get: { assistant.actionDrafts[message.id] ?? "" },
                                                                             set: { assistant.actionDrafts[message.id] = $0 }), axis: .vertical)
                    .lineLimit(2...8).textFieldStyle(.roundedBorder).focused($editing)
                    .accessibilityLabel(Text("assistant.action.field"))
                    .accessibilityIdentifier("assistant.action.field")
            } else {
                Text(verbatim: action.shownText).font(.body.weight(.semibold))
                    .strikethrough(action.state == .discarded || action.state == .withdrawn)
                    .foregroundStyle(action.state == .discarded || action.state == .withdrawn ? Color.textSecondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("assistant.action.text")
            }
            if let whereLine {
                Text(verbatim: whereLine).font(.caption).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("assistant.action.where")
            }
            if action.state == .proposed, !action.canSend, let roleAsked {
                Text(verbatim: ChatWording.roleAsked(roleAsked)).font(.caption).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("assistant.action.roleAsked")
            }
            if let error = assistant.actionErrors[message.id] {
                Text(verbatim: error).font(.caption).foregroundStyle(Color.dueOverdue).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("assistant.action.failed")
            }
            if !buttons.isEmpty && !picking {
                ChatFlowLayout(spacing: Space.s, lineSpacing: Space.xs) {
                    ForEach(buttons, id: \.self) { button($0) }
                }
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: RoundedRectangle(cornerRadius: Radius.l))
        .overlay { if action.state == .proposed { RoundedRectangle(cornerRadius: Radius.l).strokeBorder(Color.brand) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("assistant.action")
        // While a field of the proposal has the keyboard, the composer makes room.
        .onChange(of: editing || searching) { assistant.editingAction = editing || searching ? message.id : nil }
        .task(id: action.canSend ? nil : action.projectID) {
            if action.state == .proposed, !action.canSend, let projectID = action.projectID { await assistant.loadRole(projectID, app) }
        }
        .task(id: picking) { if picking { await loadCards() } }
        .onDisappear { if assistant.editingAction == message.id { assistant.editingAction = nil } }
    }

    @ViewBuilder private func button(_ kind: AssistantAction.Button) -> some View {
        switch kind {
        case .send:
            Button { editing = false; Task { await assistant.perform(.send, on: message, app) } } label: {
                Text(busy ? "assistant.action.sending" : comment ? "assistant.action.comment.send" : "assistant.action.order.send")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.primaryKey)
            .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.action.send")
        case .edit:
            if draft == nil {
                plain("assistant.action.edit", id: "edit") { assistant.actionDrafts[message.id] = action.text; editing = true }
            } else {
                plain("assistant.action.cancelEdit", id: "cancel") { editing = false; assistant.actionDrafts[message.id] = nil; assistant.actionErrors[message.id] = nil }
            }
        case .askRole:
            Button { if let projectID = action.projectID { Task { await assistant.askRole(message, projectID: projectID, app) } } } label: {
                Text(verbatim: ChatWording.roleAskLabel(.comment)).font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.primaryKey)
            .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.action.role")
        case .discard: plain("assistant.action.discard", id: "discard") { Task { await assistant.perform(.discard, on: message, app) } }
        case .open: plain("assistant.action.openCard", id: "open", action: openCard)
        case .withdraw: plain("assistant.action.withdraw", id: "withdraw") { Task { await assistant.perform(.withdraw, on: message, app) } }
        }
    }

    /// The card stands on its own, big enough to notice a wrong one before sending.
    private var target: some View {
        HStack(alignment: .top, spacing: Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("assistant.action.card").font(.caption).foregroundStyle(Color.textSecondary)
                Text(verbatim: action.taskTitle).font(.body.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                if let project = action.projectName {
                    Text(verbatim: String(localized: "assistant.action.project \(project)")).font(.caption).foregroundStyle(Color.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("assistant.action.target")
            if !picking {
                plain("assistant.action.otherCard", id: "otherCard") { editing = false; query = ""; assistant.pickingAction = message.id }
            }
        }
    }

    /// The cards of the project of the proposal, filtered like the `#` list of the chat.
    private var picker: some View {
        let matches = ChatRefs.filterCards((cards ?? []).filter { $0.id != action.taskID }, query: query, title: \.title)
        return VStack(alignment: .leading, spacing: Space.xs) {
            TextField(accessible: "assistant.action.search", text: $query)
                .textFieldStyle(.roundedBorder).focused($searching)
                .accessibilityLabel(Text("assistant.action.search")).accessibilityIdentifier("assistant.action.search")
            ForEach(matches) { card in
                Button { searching = false; Task { await assistant.retarget(message, to: card.id, app) } } label: {
                    Text(verbatim: card.title).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.horizontal, Space.s).frame(minHeight: 44)
                .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.action.card")
            }
            if cardsFailed {
                Text("assistant.action.searchFailed").font(.caption).foregroundStyle(Color.dueOverdue)
            } else if cards != nil, matches.isEmpty {
                Text("assistant.action.noMatch").font(.caption).foregroundStyle(Color.textSecondary)
            }
            plain("assistant.action.cancelEdit", id: "pickerClose") { searching = false; assistant.pickingAction = nil }
        }
        .padding(Space.s)
        .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
    }

    private func loadCards() async {
        guard let client = app.client, let projectID = action.projectID else { return }
        cardsFailed = false
        do { cards = try await client.tasks(projectID: projectID) }
        catch is CancellationError {} catch { cardsFailed = true }
    }

    private func plain(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(AssistantButtonStyle()).tapTarget()
            .disabled(assistant.busyID != nil).accessibilityIdentifier("assistant.action.\(id)")
    }

    private var title: LocalizedStringKey {
        switch action.state {
        case .proposed:
            action.canSend ? (comment ? "assistant.action.comment.proposed" : "assistant.action.order.proposed")
                : (comment ? "assistant.action.comment.noRight" : "assistant.action.order.noRight")
        case .sent: comment ? "assistant.action.comment.sent" : "assistant.action.order.sent"
        case .discarded: "assistant.action.discarded"
        case .withdrawn: "assistant.action.withdrawn"
        }
    }

    private var whereLine: String? {
        let card = action.taskTitle
        switch action.state {
        case .proposed:
            if !action.canSend { return nil }
            return String(localized: comment ? "assistant.action.comment.where" : "assistant.action.order.where")
        case .sent:
            return comment ? String(localized: "assistant.action.comment.sentWhere \(card)") : String(localized: "assistant.action.order.sentWhere \(card)")
        case .discarded: return String(localized: "assistant.action.discardedWhere")
        case .withdrawn:
            return comment ? String(localized: "assistant.action.comment.withdrawnWhere \(card)") : String(localized: "assistant.action.order.withdrawnWhere \(card)")
        }
    }

    private var titleColor: Color { action.state == .proposed ? .brand : .primary }
    private var fill: Color {
        switch action.state {
        case .proposed: .canvas
        case .sent: Color.dueToday.opacity(0.14)
        case .discarded, .withdrawn: .canvasRaised
        }
    }
}

/// The assistant's unfilled buttons: accent on the plain canvas. The system's tinted `.bordered` style reaches only
/// 2.6:1 on the yellow notice box and 3.9:1 on the canvas in dark mode.
private struct AssistantButtonStyle: ButtonStyle {
    var color: Color = .brand
    @Environment(\.isEnabled) private var isEnabled
    #if os(iOS)
    private let height: CGFloat = 44
    #else
    private let height: CGFloat = 28
    #endif

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, Space.m).padding(.vertical, Space.xxs)
            .frame(minHeight: height)
            .background(Color.canvas, in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.5)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
    }
}

private struct AssistantBox: ViewModifier {
    let id: String
    let fill: Color

    func body(content: Content) -> some View {
        content
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.l))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(id)
    }
}

/// "Für dich" of an administrator: "… möchte den Assistenten nutzen" with "Freigeben" and "Ablehnen" (§10.7).
struct AssistantRequestsSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(app.assistant.requests) { request in
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("assistant.title").font(.caption.weight(.semibold)).foregroundStyle(Color.brandText)
                    Text("assistant.ask.title \(request.name)").font(.subheadline.weight(.semibold))
                    HStack(spacing: Space.s) {
                        Button("assistant.ask.approve") { decide(request, true) }.buttonStyle(.primaryKey)
                            .accessibilityIdentifier("assistant.ask.approve")
                        Button("assistant.ask.decline") { decide(request, false) }.buttonStyle(AssistantButtonStyle())
                            .accessibilityIdentifier("assistant.ask.decline")
                    }
                    .buttonBorderShape(.capsule).tapTarget().disabled(app.assistant.busyID != nil)
                }
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("assistant.ask")
            }
            if app.assistant.requestFailed { Text("assistant.actionFailed").font(.footnote).foregroundStyle(Color.dueOverdue) }
        }
    }

    private func decide(_ request: AssistantAccessRequest, _ approve: Bool) {
        Task { await app.assistant.decide(request, approve: approve, app) }
    }
}

/// iPhone (and iPad at accessibility sizes): the assistant as a sheet.
struct AssistantSheet: ViewModifier {
    let shown: Bool
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        // `isOpen` is read first and on its own: behind `detailAsSheet`, which is not observed and still false on the
        // first pass, the sheet never learned that the button was tapped while the app was still loading.
        content.sheet(isPresented: Binding(get: { app.assistant.isOpen && shown }, set: { if !$0, app.detailAsSheet, shown { app.assistant.close() } }), onDismiss: {
            let next = app.assistant.afterClose
            app.assistant.afterClose = nil
            next?()
        }) {
            AssistantPanel(style: .sheet).environment(app).presentationDragIndicator(.visible)
        }
    }
}
