import SwiftUI
import TodoCore

// MARK: Tab "Chat" in a project (card 10a; mock-ups apple-iphone-chat / apple-ipad-chat r3)
// Project chat first, then the conversations at cards with "n neu" and "1 Rückfrage offen". iPhone: list, then the conversation
// replaces it ("‹ Chat"). iPad and Mac (regular width): list left, selected conversation right.

struct ProjectChatView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    let projectID: UUID
    /// True while the project head and the tabs step aside: a conversation fills the whole compact screen, or the keyboard is up on the iPad.
    @Binding var fullScreen: Bool
    @State private var model: ProjectChatModel
    /// iPad: the soft keyboard is up. The project head and the tabs step aside then, so the history keeps room (Abnahme f-f5d4c9d7, Befund 8).
    @State private var keyboardUp = false

    init(projectID: UUID, fullScreen: Binding<Bool> = .constant(false)) {
        self.projectID = projectID
        _fullScreen = fullScreen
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
                compactList
            }
        }
        .background(ground)
        .onChange(of: model.selected != nil && (!split || keyboardUp), initial: true) { _, full in fullScreen = full }
        .onDisappear { fullScreen = false }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        #endif
        .task { await model.load(app) }
        // A tapped chat notification or "Gespräch öffnen" on "Für dich" opens the conversation itself, not just the list.
        .onChange(of: model.loaded, initial: true) { openRequestedConversation() }
        .onChange(of: app.chatConversationRequest) { openRequestedConversation() }
        // Regular width starts with the project chat, as in the mock-up.
        .onChange(of: model.loaded) { _, loaded in
            if loaded, split, model.selectedKey == nil { model.selectedKey = ChatThread.projectKey }
        }
        .onChange(of: split) { _, nowSplit in
            if nowSplit, model.selectedKey == nil { model.selectedKey = ChatThread.projectKey }
        }
    }

    @ViewBuilder private var compactList: some View {
        #if os(iOS)
        if PhoneLook.on { PhoneChatThreadList(model: model) } else { ChatThreadList(model: model, split: false) }
        #else
        ChatThreadList(model: model, split: false)
        #endif
    }

    private var ground: Color {
        #if os(iOS)
        if PhoneLook.on { return PWA.ground }
        #endif
        return .canvas
    }

    private func openRequestedConversation() {
        guard model.loaded, let request = app.chatConversationRequest, request.projectID == projectID else { return }
        app.chatConversationRequest = nil
        model.selectedKey = request.key
        Task {
            // A chat that was already on screen may not list this conversation yet.
            if model.selected == nil { await model.load(app) }
            #if DEBUG
            if model.selected != nil { app.debugOpenedConversation = projectID }
            #endif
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
                VStack(alignment: .trailing, spacing: Space.xs) {
                    if let d = thread.lastMessage?.createdAt {
                        Text(verbatim: ChatWording.clock(d)).font(.caption).foregroundStyle(Color.textSecondary)
                    }
                    if let n = ChatWording.newLabel(thread.unread) { NewPill(text: n) }
                }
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
        [title, ChatWording.lastLine(thread.lastMessage), thread.lastMessage.map { ChatWording.clock($0.createdAt) }, ChatWording.newLabel(thread.unread), ChatWording.questionLabel(thread.openQuestions),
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
    @State private var picks: [String: String] = [:]

    /// `model`: ready-made state (tests and pictures of the states without a server).
    init(chat: ProjectChatModel, thread: ChatThread, showBack: Bool, model: ChatConversationModel? = nil) {
        self.chat = chat; self.thread = thread; self.showBack = showBack
        _model = State(initialValue: model ?? ChatConversationModel(projectID: chat.projectID, key: thread.key))
    }

    private var title: String { thread.kind == .project ? String(localized: "chat.projectChat") : thread.title }
    private var hint: String? { ChatWording.readOnlyHint(role: chat.role, thread: thread) }
    /// Blocked by the role, the way forward is asking for it (as in the web app).
    @ViewBuilder private var roleAsk: some View {
        if let ask = ChatWording.roleAsk(thread) {
            if let asked = chat.openRoleRequest, asked >= ask {
                Text(verbatim: ChatWording.roleAsked(asked)).font(.footnote).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("chat.roleAsked")
            } else {
                Button { Task { await chat.requestRole(ask, app) } } label: { Text(verbatim: ChatWording.roleAskLabel(ask)) }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small).tapTarget().disabled(chat.roleAsking)
                    .accessibilityIdentifier("chat.roleRequest")
            }
            if chat.roleAlreadyThere {
                Text(verbatim: ChatWording.roleAlreadyGranted).font(.footnote).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("chat.roleAlreadyThere")
            }
            if chat.roleAskFailed {
                Text(verbatim: ChatWording.roleAskFailed).font(.footnote).foregroundStyle(Color.dueOverdue).accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("chat.roleAskFailed")
            }
        }
    }

    private var lastID: String { "end-\(model.entries.count)-\(model.outbox.count)" }

    var body: some View {
        VStack(spacing: 0) {
            if PhoneLook.on {
                phoneHeader
            } else {
                header
                Divider()
            }
            messagesView
            Divider()
            if let hint {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(verbatim: hint).font(.footnote).foregroundStyle(Color.textSecondary).accessibilityIdentifier("chat.readOnlyHint")
                    roleAsk
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(Space.l).background(PhoneLook.on ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.bar))
            } else {
                ChatMessageComposer(projectID: chat.projectID, thread: thread, draft: $draft, picks: $picks, regular: sizeClass == .regular, threads: chat.threads?.threads ?? []) { text in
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

    /// The web app's line under the title: who reads along.
    private var phoneSub: String {
        if thread.kind == .card { return String(localized: "chat.cardSub") }
        let people = app.directory.people(chat.projectID).count
        if people > 1 { return String(localized: "pwa.chat.sub.many \(people)") }
        return String(localized: people == 1 ? "pwa.chat.sub.one" : "chat.projectSub")
    }

    @ViewBuilder private var phoneHeader: some View {
        #if os(iOS)
        PhoneChatHeader(title: title, sub: phoneSub,
                        back: { chat.selectedKey = nil },
                        openCard: thread.kind == .card ? thread.taskID.map { id in { app.open(.task(taskID: id, projectID: chat.projectID)) } } : nil)
        #endif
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
                    if model.offline {
                        Label { Text(verbatim: ChatWording.offline) } icon: { Image(systemName: "wifi.slash") }
                            .font(.footnote).foregroundStyle(Color.textSecondary).padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l)).accessibilityIdentifier("chat.offline")
                    }
                    if model.loadFailed {
                        EmptyState(symbol: "icloud.slash", title: "chat.loadFailed")
                        Button("chat.retry") { Task { await model.load(app) } }.buttonStyle(.bordered).frame(maxWidth: .infinity)
                    } else if !model.loaded {
                        ProgressView("chat.messagesLoading").frame(maxWidth: .infinity).padding(.top, Space.xxl)
                    } else if model.messages.isEmpty && model.outbox.isEmpty {
                        Text(thread.kind == .project ? "chat.empty" : "chat.emptyThread").font(.subheadline).foregroundStyle(Color.textSecondary)
                            .padding(.top, Space.xl)
                    }
                    ForEach(model.questions) { q in ChatQuestionRow(question: q, thread: thread, chat: chat, canAnswer: chat.role >= .comment) }
                    ForEach(model.entries) { entry in
                        switch entry {
                        case .message(let m):
                            ChatMessageBubble(message: m, me: app.user?.id)
                                .contextMenu {
                                    if thread.kind == .project, m.sender(me: app.user?.id) == .me {
                                        Button("comment.delete", role: .destructive) { Task { await model.delete(m, app) } }
                                    }
                                }
                        case .event(_, let text, _):
                            ChatEventLine(text: text)
                        }
                    }
                    ForEach(model.outbox) { o in ChatOutgoingRow(item: o, resend: { Task { await model.resend(o, app) } }, discard: { model.discard(o) }) }
                    if let sent = model.lastSent, model.outbox.isEmpty {
                        Text(verbatim: ChatWording.sentHint(kind: thread.kind, time: ChatWording.clock(sent))).font(.caption).foregroundStyle(Color.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing).accessibilityIdentifier("chat.sentHint")
                    }
                    Color.clear.frame(height: 1).id(lastID)
                }
                .padding(.horizontal, Space.l).padding(.vertical, Space.m)
            }
            .defaultScrollAnchor(.bottom)
            .modifier(ShortChatOnTop())
            .onChange(of: lastID) { _, id in withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
        }
        .accessibilityIdentifier("chat.messages")
    }
}

/// One calm line between the messages: review asked, question asked, card done (project chat only).
struct ChatEventLine: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.caption).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.horizontal, Space.m)
            .accessibilityIdentifier("chat.event")
    }
}

struct ChatMessageBubble: View {
    let message: ChatMessage
    let me: UUID?
    @Environment(AppModel.self) private var app

    var body: some View {
        let who = message.sender(me: me)
        let mine = who == .me
        #if os(iOS)
        if PhoneLook.on {
            PhoneChatBubble(mine: mine, sender: [name(who), message.createdAt.map { ChatWording.webTime($0) }].compactMap { $0 }.joined(separator: " · ")) {
                ChatMessageContent(text: message.body, files: message.files)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(mine ? "chat.message.mine" : "chat.message.other")
        } else {
            standard(who, mine: mine)
        }
        #else
        standard(who, mine: mine)
        #endif
    }

    private func standard(_ who: CommentAuthor, mine: Bool) -> some View {
        VStack(alignment: mine ? .trailing : .leading, spacing: Space.xxs) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: name(who)).font(.caption.weight(.bold)).foregroundStyle(Color.textSecondary)
                ChatMessageContent(text: message.body, files: message.files)
            }
            .padding(.horizontal, Space.m).padding(.vertical, Space.s)
            .background(mine ? Color.brand.opacity(0.16) : Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.l))
            if let d = message.createdAt {
                Text(verbatim: ChatWording.clock(d)).font(.caption2).foregroundStyle(Color.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .accessibilityElement(children: .contain)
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

struct ChatOutgoingRow: View {
    let item: ChatOutgoing
    let resend: () -> Void
    let discard: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: Space.xs) {
            ChatMessageContent(text: item.text).padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Color.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.l))
            switch item.state {
            case .sending: Text("chat.sending").font(.caption).foregroundStyle(Color.textSecondary)
            case .failed:
                Text(verbatim: ChatWording.waiting).font(.caption).foregroundStyle(Color.dueOverdue).multilineTextAlignment(.trailing)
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
    let canAnswer: Bool

    var body: some View {
        let name = ChatWording.askerName(type: question.askedByType, label: question.askedByLabel, name: question.askedByName)
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(verbatim: ChatWording.questionIsForMe(addressedToMe: thread.openQuestionForMe, canAnswer: canAnswer) ? String(localized: "chat.question.me \(name)") : String(localized: "chat.question.other \(name)"))
                .font(.caption.weight(.semibold)).foregroundStyle(Color.questionText)
            Text(verbatim: question.prompt).font(.subheadline)
            if !canAnswer {
                Text(verbatim: ChatWording.questionNeedsRole).font(.caption).foregroundStyle(Color.textSecondary)
            } else if let id = thread.taskID {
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppModel.self) private var app
    let projectID: UUID
    let thread: ChatThread
    @Binding var draft: String
    /// Picked references: what the field shows -> the token that is sent.
    @Binding var picks: [String: String]
    let regular: Bool
    /// Cards with a conversation: offered next to the cards the app already holds.
    let threads: [ChatThread]
    let send: (String) -> Void
    @FocusState private var focused: Bool

    private var empty: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var knownCards: [(id: UUID, title: String)] {
        var seen = Set<UUID>()
        let own = app.tasks.filter { $0.projectID == projectID }.map { (id: $0.id, title: $0.title) }
        let talked = threads.compactMap { t in t.taskID.map { (id: $0, title: t.title) } }
        return (own + talked).filter { seen.insert($0.id).inserted }
    }
    private var people: [Assignee] { app.directory.people(projectID) }

    var body: some View {
        #if os(iOS)
        if PhoneLook.on { phone } else { standard }
        #else
        standard
        #endif
    }

    #if os(iOS)
    /// `ChatComposer.svelte`: the pill field with its send key and the hint under it.
    private var phone: some View {
        VStack(alignment: .leading, spacing: 4) {
            ChatPickList(draft: $draft, picks: $picks, cards: knownCards, people: people) {}
            PWAField(placeholder: typeSize.isAccessibilitySize ? "pwa.chat.placeholder.short" : thread.kind == .project ? "chat.placeholder.project" : "chat.placeholder.card", text: $draft, busy: false,
                     sendLabel: "chat.send", fieldID: "chat.field", sendID: "chat.send", send: submit)
            Text(thread.kind == .project ? "chat.fieldHint.project" : "chat.fieldHint.card").font(PWA.font(12, relativeTo: .caption))
                .foregroundStyle(PWA.muted).padding(.horizontal, 12)
        }
        .padding(12).background(PWA.ground)
        .task { await app.directory.load(projectID, app) }
    }
    #endif

    private var standard: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ChatPickList(draft: $draft, picks: $picks, cards: knownCards, people: people) { focused = true }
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
        let text = ChatRefs.expand(draft, picks: picks); draft = ""; picks = [:]
        send(text)
    }
}

/// The cards (`#`) and people (`@`) offered while one is being typed; used by the chat and the assistant field.
/// A pick shows only its title in the field; `picks` remembers the token that goes out with the message.
struct ChatPickList: View {
    @Binding var draft: String
    @Binding var picks: [String: String]
    let cards: [(id: UUID, title: String)]
    /// nil: this field has no `@` (the assistant).
    var people: [Assignee]?
    let picked: () -> Void
    /// Room for about four and a half rows, so a list of eight scrolls above the keyboard instead of pushing the field away.
    @ScaledMetric private var maxRowsHeight: CGFloat = 200
    /// Measured height of the rows: the list is as high as they are, up to `maxRowsHeight`.
    @State private var rowsHeight: CGFloat = 0

    var body: some View {
        if let t = ChatRefs.activeTrigger(in: draft, picked: Set(picks.keys)), t.kind == .card || people != nil {
            let found = t.kind == .card ? ChatRefs.filterCards(cards, query: t.query, title: \.title) : []
            let named = t.kind == .user ? ChatRefs.filterCards(people ?? [], query: t.query, title: \.displayName) : []
            VStack(alignment: .leading, spacing: 0) {
                if found.isEmpty && named.isEmpty {
                    Text(t.kind == .card ? "chat.pick.none.card" : "chat.pick.none.person").font(.subheadline).foregroundStyle(Color.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(Space.m).accessibilityIdentifier("chat.pick.none")
                } else {
                    Text(t.kind == .card ? "chat.pick.card" : "chat.pick.person").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, Space.m).padding(.top, Space.s)
                    ScrollView { rows(t, found, named).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 } }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(height: min(rowsHeight, maxRowsHeight))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.m))
            .overlay(RoundedRectangle(cornerRadius: Radius.m).strokeBorder(Color.hairline))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chat.suggestions")
        }
    }

    private func rows(_ t: ChatTrigger, _ found: [(id: UUID, title: String)], _ named: [Assignee]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(found, id: \.id) { c in pick(t, Text(verbatim: c.title), shown: ChatRefs.shown(.card, label: c.title), token: ChatRefs.cardToken(title: c.title, id: c.id), id: "chat.pick.card.\(c.id)") }
            ForEach(named) { p in pick(t, Text(verbatim: p.displayName), shown: ChatRefs.shown(.user, label: p.displayName), token: ChatRefs.userToken(name: p.displayName, id: p.userID), id: "chat.pick.person") }
        }
    }

    private func pick(_ trigger: ChatTrigger, _ label: Text, shown: String, token: String, id: String) -> some View {
        Button {
            let unique = ChatRefs.uniqueShown(shown, token: token, in: picks)
            picks[unique] = token
            draft = ChatRefs.applyPick(to: draft, trigger: trigger, token: unique)
            picked()
        } label: { label.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.m).tapTarget() }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

/// iPhone (card FC0F92F0): a conversation that fits on the screen starts at the top, as in the web app.
private struct ShortChatOnTop: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *), PhoneLook.on { content.defaultScrollAnchor(.top, for: .alignment) } else { content }
        #else
        content
        #endif
    }
}
