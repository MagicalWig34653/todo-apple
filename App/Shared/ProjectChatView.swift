import SwiftUI
import TodoCore

// MARK: Tab "Chat" in a project (card 10a; mock-ups apple-iphone-chat / apple-ipad-chat r3)
// Project chat first, then the conversations at cards with "n neu" and "1 Rückfrage offen". iPhone: list, then the conversation
// replaces it ("‹ Chat"). iPad and Mac (regular width): list left, selected conversation right.

struct ProjectChatView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    let projectID: UUID
    @State private var model: ProjectChatModel

    init(projectID: UUID) {
        self.projectID = projectID
        _model = State(initialValue: ProjectChatModel(projectID: projectID))
    }

    private var split: Bool { sizeClass == .regular }

    var body: some View {
        Group {
            if split {
                HStack(spacing: 0) {
                    ChatThreadList(model: model, split: true).frame(minWidth: 300, idealWidth: 340, maxWidth: 380)
                    Divider()
                    conversationOrHint
                }
            } else if model.selectedKey != nil, model.selected != nil {
                conversation
            } else {
                ChatThreadList(model: model, split: false)
            }
        }
        .background(Color.canvas)
        .task { await model.load(app) }
        // Regular width starts with the project chat, as in the mock-up.
        .onChange(of: model.loaded) { _, loaded in
            if loaded, split, model.selectedKey == nil { model.selectedKey = ChatThread.projectKey }
        }
        .onChange(of: split) { _, nowSplit in
            if nowSplit, model.selectedKey == nil { model.selectedKey = ChatThread.projectKey }
        }
    }

    @ViewBuilder private var conversationOrHint: some View {
        if model.selected != nil { conversation } else { Color.canvas.overlay { EmptyState(symbol: "bubble.left.and.bubble.right", title: "chat.pickOne") } }
    }

    @ViewBuilder private var conversation: some View {
        if let thread = model.selected {
            ChatConversationView(chat: model, thread: thread, showBack: !split)
                .id(thread.key)
        }
    }
}

// MARK: List

struct ChatThreadList: View {
    @Environment(AppModel.self) private var app
    @Bindable var model: ProjectChatModel
    let split: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if model.loadFailed {
                    VStack(spacing: Space.m) {
                        EmptyState(symbol: "icloud.slash", title: "chat.loadFailed")
                        Button("chat.retry") { Task { await model.load(app) } }.buttonStyle(.bordered).tapTarget()
                            .accessibilityIdentifier("chat.retry")
                    }
                } else if !model.loaded && model.threads == nil {
                    ProgressView("chat.loading").frame(maxWidth: .infinity).padding(.top, Space.xxl)
                } else {
                    if let project = model.projectThread { projectCard(project) }
                    cards
                    prefs
                }
            }
            .pageMargins().padding(.vertical, Space.m)
            .readableWidth(split ? .infinity : Space.readableMax)
        }
        .refreshable { await model.load(app) }
        .accessibilityIdentifier("chat.list")
    }

    private func projectCard(_ t: ChatThread) -> some View {
        VStack(spacing: 0) { ChatThreadRow(thread: t, selected: model.selectedKey == t.key) { model.selectedKey = t.key } }
            .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
    }

    @ViewBuilder private var cards: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            AdaptiveStack(spacing: Space.s) {
                Text("chat.cards").font(.sectionTitle).foregroundStyle(Color.textSecondary).textCase(.uppercase)
                Spacer(minLength: 0)
                Picker("chat.filterLabel", selection: $model.filter) {
                    Text("chat.filter.all").tag(ChatThreadFilter.all)
                    Text("chat.filter.unread").tag(ChatThreadFilter.unread)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .accessibilityIdentifier("chat.filter")
            }
            if model.cardThreads.isEmpty {
                Text(model.filter == .unread ? "chat.noUnread" : "chat.noCards").font(.subheadline).foregroundStyle(Color.textSecondary)
                    .padding(.vertical, Space.s)
            } else {
                VStack(spacing: 0) {
                    ForEach(model.cardThreads) { t in
                        ChatThreadRow(thread: t, selected: model.selectedKey == t.key) { model.selectedKey = t.key }
                        if t.id != model.cardThreads.last?.id { Divider().padding(.leading, Space.l) }
                    }
                }
                .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
            }
        }
    }

    /// Notification for all messages of the project chat (off by default; @ always notifies).
    private var prefs: some View {
        Toggle(isOn: Binding(get: { model.threads?.notifyProjectChat ?? false }, set: { on in Task { await model.setNotify(on, app) } })) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("chat.prefs.label").font(.subheadline)
                Text(model.prefsFailed ? "chat.prefs.failed" : "chat.prefs.hint").font(.caption)
                    .foregroundStyle(model.prefsFailed ? Color.dueOverdue : Color.textSecondary)
            }
        }
        .accessibilityIdentifier("chat.prefs")
        .padding(.top, Space.s)
    }
}

struct ChatThreadRow: View {
    let thread: ChatThread
    let selected: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var title: String { thread.kind == .project ? String(localized: "chat.projectChat") : thread.title }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Space.m) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(verbatim: title).font(.headline).foregroundStyle(.primary).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    if let last = ChatWording.lastLine(thread.lastMessage) {
                        Text(verbatim: last).font(.subheadline).foregroundStyle(Color.textSecondary).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    } else if thread.kind == .project {
                        Text("chat.projectSub").font(.subheadline).foregroundStyle(Color.textSecondary)
                    }
                    if let q = ChatWording.questionLabel(thread.openQuestions) {
                        Text(verbatim: q).font(.caption.weight(.semibold)).padding(.horizontal, Space.s).padding(.vertical, Space.xs)
                            .foregroundStyle(Color.questionText).background(Color.questionFill, in: Capsule())
                    }
                    if !thread.canWrite {
                        Text("chat.readOnly").font(.caption).foregroundStyle(Color.textSecondary)
                    }
                }
                Spacer(minLength: Space.xs)
                if let n = ChatWording.newLabel(thread.unread) { NewPill(text: n) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l).padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color.brand.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: Radius.l))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(thread.kind == .project ? "chat.row.project" : "chat.row.card")
    }

    private var spoken: String {
        [title, ChatWording.lastLine(thread.lastMessage), ChatWording.newLabel(thread.unread), ChatWording.questionLabel(thread.openQuestions),
         thread.canWrite ? nil : String(localized: "chat.readOnly")].compactMap { $0 }.joined(separator: ", ")
    }
}

/// "2 neu": brand capsule (white text on the brand blue).
struct NewPill: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.caption.weight(.bold)).monospacedDigit().lineLimit(1).fixedSize()
            .padding(.horizontal, Space.s).padding(.vertical, Space.xs)
            .foregroundStyle(Color.onBrand).background(Color.brand, in: Capsule())
    }
}

extension Color {
    /// "1 Rückfrage offen": amber ground with dark amber text (as in the mock-up), from the asset catalog.
    static let questionFill = Color("QuestionFill")
    static let questionText = Color("QuestionText")
}

// MARK: Conversation

struct ChatConversationView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Bindable var chat: ProjectChatModel
    let thread: ChatThread
    let showBack: Bool
    @State private var model: ChatConversationModel
    @State private var draft = ""

    init(chat: ProjectChatModel, thread: ChatThread, showBack: Bool) {
        self.chat = chat; self.thread = thread; self.showBack = showBack
        _model = State(initialValue: ChatConversationModel(projectID: chat.projectID, key: thread.key))
    }

    private var title: String { thread.kind == .project ? String(localized: "chat.projectChat") : thread.title }
    private var hint: String? { ChatWording.readOnlyHint(role: chat.role, thread: thread) }
    private var lastID: String { "end-\(model.messages.count)-\(model.outbox.count)" }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            messagesView
            Divider()
            if let hint {
                Text(verbatim: hint).font(.footnote).foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(Space.l).background(.bar)
                    .accessibilityIdentifier("chat.readOnlyHint")
            } else {
                ChatMessageComposer(projectID: chat.projectID, thread: thread, draft: $draft, regular: sizeClass == .regular, threads: chat.threads?.threads ?? []) { text in
                    Task { await model.send(text, app) }
                }
            }
        }
        .task {
            await model.load(app)
            if thread.unread > 0 { await chat.markRead(thread.key, app) }
        }
        // New messages of others arrive while the conversation is open: they are read at once.
        .onChange(of: model.messages) { _, _ in
            if (chat.threads?.threads.first { $0.key == thread.key }?.unread ?? 0) > 0 || model.messages.last.map({ $0.sender(me: app.user?.id) != .me }) == true {
                Task { await chat.markRead(thread.key, app) }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Space.m) {
            if showBack {
                Button { chat.selectedKey = nil } label: { Label("chat.back", systemImage: "chevron.backward").labelStyle(.titleAndIcon) }
                    .tapTarget().accessibilityLabel(Text("chat.backLabel")).accessibilityIdentifier("chat.back")
            }
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: title).font(.headline).lineLimit(2).accessibilityAddTraits(.isHeader)
                Text(thread.kind == .project ? "chat.projectSub" : "chat.cardSub").font(.caption).foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: Space.s)
            if thread.kind == .card, let id = thread.taskID {
                Button("chat.openCard") { app.open(.task(taskID: id, projectID: chat.projectID)) }.buttonStyle(.bordered).buttonBorderShape(.capsule).tapTarget()
                    .accessibilityIdentifier("chat.openCard")
            }
        }
        .padding(.horizontal, Space.l).padding(.vertical, Space.s)
        .background(.bar)
    }

    private var messagesView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.m) {
                    if model.loadFailed {
                        EmptyState(symbol: "icloud.slash", title: "chat.loadFailed")
                        Button("chat.retry") { Task { await model.load(app) } }.buttonStyle(.bordered).frame(maxWidth: .infinity)
                    } else if !model.loaded {
                        ProgressView("chat.messagesLoading").frame(maxWidth: .infinity).padding(.top, Space.xxl)
                    } else if model.messages.isEmpty && model.outbox.isEmpty {
                        Text(thread.kind == .project ? "chat.empty" : "chat.emptyThread").font(.subheadline).foregroundStyle(Color.textSecondary)
                            .padding(.top, Space.xl)
                    }
                    ForEach(model.questions) { q in ChatQuestionRow(question: q, thread: thread, chat: chat) }
                    ForEach(model.messages) { m in
                        ChatMessageBubble(message: m, me: app.user?.id)
                            .contextMenu {
                                if thread.kind == .project, m.sender(me: app.user?.id) == .me {
                                    Button("comment.delete", role: .destructive) { Task { await model.delete(m, app) } }
                                }
                            }
                    }
                    ForEach(model.outbox) { o in ChatOutgoingRow(item: o, resend: { Task { await model.resend(o, app) } }, discard: { model.discard(o) }) }
                    Color.clear.frame(height: 1).id(lastID)
                }
                .padding(.horizontal, Space.l).padding(.vertical, Space.m)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: lastID) { _, id in withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
        }
        .accessibilityIdentifier("chat.messages")
    }
}

struct ChatMessageBubble: View {
    let message: ChatMessage
    let me: UUID?
    @Environment(AppModel.self) private var app

    var body: some View {
        let who = message.sender(me: me)
        let mine = who == .me
        VStack(alignment: mine ? .trailing : .leading, spacing: Space.xxs) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: name(who)).font(.caption.weight(.bold)).foregroundStyle(Color.textSecondary)
                ChatRefText(raw: message.body)
            }
            .padding(.horizontal, Space.m).padding(.vertical, Space.s)
            .background(mine ? Color.brand.opacity(0.16) : Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
            if let d = message.createdAt {
                Text(d, style: .relative).font(.caption2).foregroundStyle(Color.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(mine ? "chat.message.mine" : "chat.message.other")
    }

    private func name(_ who: CommentAuthor) -> String {
        switch who {
        case .me: String(localized: "chat.me")
        case .agent(let n): n.map { "\($0) (Agent)" } ?? "Agent"
        case .person(let n): n ?? String(localized: "chat.someone")
        }
    }
}

/// Message text with `#` and `@` chips instead of tokens; a card chip opens the card.
struct ChatRefText: View {
    @Environment(AppModel.self) private var app
    let raw: String

    var text: AttributedString {
        var out = AttributedString()
        for seg in ChatRefs.parse(raw) {
            switch seg {
            case .text(let t): out += AttributedString(t)
            case .card(let title, let id):
                var a = AttributedString("# \(title)")
                a.link = URL(string: "todolino-card://\(id)"); a.foregroundColor = .brand; a.font = .subheadline.weight(.semibold)
                out += a
            case .user(let name, _):
                var a = AttributedString("@\(name)")
                a.foregroundColor = .brand; a.font = .subheadline.weight(.semibold)
                out += a
            }
        }
        return out
    }

    var body: some View {
        Text(text).font(.subheadline).textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { url in
                guard url.scheme == "todolino-card", let host = url.host(), let id = UUID(uuidString: host) else { return .systemAction }
                app.open(.task(taskID: id, projectID: app.tasks.first { $0.id == id }?.projectID))
                return .handled
            })
    }
}

struct ChatOutgoingRow: View {
    let item: ChatOutgoing
    let resend: () -> Void
    let discard: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: Space.xs) {
            Text(verbatim: item.text).font(.subheadline).padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Color.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.l))
            switch item.state {
            case .sending: Text("chat.sending").font(.caption).foregroundStyle(Color.textSecondary)
            case .failed:
                Text("chat.failed").font(.caption).foregroundStyle(Color.dueOverdue).multilineTextAlignment(.trailing)
                actions
            case .rejected(let reason):
                Text(verbatim: String(localized: "chat.rejected \(reason)")).font(.caption).foregroundStyle(Color.dueOverdue).multilineTextAlignment(.trailing)
                actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityIdentifier("chat.outgoing")
    }

    private var actions: some View {
        HStack(spacing: Space.s) {
            Button("chat.resend", action: resend).accessibilityIdentifier("chat.resend")
            Button("chat.discard", role: .destructive, action: discard)
        }
        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
    }
}

/// An open question of the card: answered on the card, where the offered answers stand.
struct ChatQuestionRow: View {
    @Environment(AppModel.self) private var app
    let question: Question
    let thread: ChatThread
    let chat: ProjectChatModel

    var body: some View {
        let name = question.askedByLabel ?? question.askedByName ?? String(localized: "chat.someone")
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(verbatim: thread.openQuestionForMe ? String(localized: "chat.question.me \(name)") : String(localized: "chat.question.other \(name)"))
                .font(.caption.weight(.semibold)).foregroundStyle(Color.questionText)
            Text(verbatim: question.prompt).font(.subheadline)
            if let id = thread.taskID {
                Button("chat.question.answer") { app.open(.task(taskID: id, projectID: chat.projectID)) }.buttonStyle(.bordered).buttonBorderShape(.capsule).tapTarget()
            }
        }
        .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.questionFill, in: RoundedRectangle(cornerRadius: Radius.l))
        .accessibilityIdentifier("chat.question")
    }
}

// MARK: Composer

struct ChatMessageComposer: View {
    @Environment(AppModel.self) private var app
    let projectID: UUID
    let thread: ChatThread
    @Binding var draft: String
    let regular: Bool
    /// Cards with a conversation: offered next to the cards the app already holds.
    let threads: [ChatThread]
    let send: (String) -> Void
    @FocusState private var focused: Bool

    private var trigger: ChatTrigger? { ChatRefs.activeTrigger(in: draft) }
    private var empty: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var knownCards: [(id: UUID, title: String)] {
        var seen = Set<UUID>()
        let own = app.tasks.filter { $0.projectID == projectID }.map { (id: $0.id, title: $0.title) }
        let talked = threads.compactMap { t in t.taskID.map { (id: $0, title: t.title) } }
        return (own + talked).filter { seen.insert($0.id).inserted }
    }
    private var people: [Assignee] { app.directory.people(projectID) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            suggestions
            HStack(alignment: .bottom, spacing: Space.s) {
                TextField(accessible: thread.kind == .project ? "chat.placeholder.project" : "chat.placeholder.card", text: $draft, axis: .vertical)
                    .lineLimit(1...5).textFieldStyle(.roundedBorder).focused($focused)
                    .accessibilityLabel(Text(thread.kind == .project ? "chat.fieldLabel.project" : "chat.fieldLabel.card"))
                    .accessibilityIdentifier("chat.field")
                    #if os(macOS)
                    .onSubmit(submit)
                    #endif
                Button(action: submit) { Text("chat.send").font(.subheadline.weight(.semibold)) }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).tapTarget().disabled(empty)
                    .accessibilityIdentifier("chat.send")
            }
            if regular {
                Text(thread.kind == .project ? "chat.fieldHint.project" : "chat.fieldHint.card").font(.caption).foregroundStyle(Color.textSecondary)
            }
        }
        .padding(.horizontal, Space.l).padding(.vertical, Space.m).background(.bar)
        .task { await app.directory.load(projectID, app) }
    }

    private func submit() {
        guard !empty else { return }
        let text = draft; draft = ""
        send(text)
    }

    @ViewBuilder private var suggestions: some View {
        if let t = trigger {
            let cards = t.kind == .card ? ChatRefs.filterCards(knownCards, query: t.query, title: \.title) : []
            let named = t.kind == .user ? ChatRefs.filterCards(people, query: t.query, title: \.displayName) : []
            if !cards.isEmpty || !named.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.kind == .card ? "chat.pick.card" : "chat.pick.person").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, Space.m).padding(.top, Space.s)
                    ForEach(cards, id: \.id) { c in pick(Text(verbatim: c.title), token: ChatRefs.cardToken(title: c.title, id: c.id), id: "chat.pick.card.\(c.id)") }
                    ForEach(named) { p in pick(Text(verbatim: p.displayName), token: ChatRefs.userToken(name: p.displayName, id: p.userID), id: "chat.pick.person") }
                }
                .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.m))
                .overlay(RoundedRectangle(cornerRadius: Radius.m).strokeBorder(Color.hairline))
                .accessibilityIdentifier("chat.suggestions")
            }
        }
    }

    private func pick(_ label: Text, token: String, id: String) -> some View {
        Button {
            if let t = trigger { draft = ChatRefs.applyPick(to: draft, trigger: t, token: token) }
            focused = true
        } label: { label.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.m).tapTarget() }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}
