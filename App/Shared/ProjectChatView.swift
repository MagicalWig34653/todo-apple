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
                ChatThreadList(model: model, split: false)
            }
        }
        .background(Color.canvas)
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

    private var lastID: String { "end-\(model.messages.count)-\(model.outbox.count)" }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            messagesView
            Divider()
            if let hint {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(verbatim: hint).font(.footnote).foregroundStyle(Color.textSecondary).accessibilityIdentifier("chat.readOnlyHint")
                    roleAsk
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(Space.l).background(.bar)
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
                    ForEach(model.messages) { m in
                        ChatMessageBubble(message: m, me: app.user?.id)
                            .contextMenu {
                                if thread.kind == .project, m.sender(me: app.user?.id) == .me {
                                    Button("comment.delete", role: .destructive) { Task { await model.delete(m, app) } }
                                }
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

/// Message text with `#` and `@` chips (outlined capsules, as in the mock-up) instead of tokens; a card chip opens the card.
struct ChatRefText: View {
    @Environment(AppModel.self) private var app
    let raw: String
    /// Assistant answers: bold, italic, code and links around the chips work too.
    var markdown = false
    var font: Font = .subheadline
    /// Gap between two words of a line with chips: the width of a space, which the system's text is smaller on the Mac.
    @ScaledMetric(relativeTo: .subheadline) private var wordGap = ChatRefText.space
    #if os(macOS)
    private static let space: CGFloat = 3
    #else
    private static let space: CGFloat = 4
    #endif

    private enum Piece: Identifiable {
        case word(Int, AttributedString), lineBreak(Int), card(Int, title: String, id: UUID), person(Int, name: String)
        var id: Int {
            switch self { case .word(let i, _), .lineBreak(let i), .card(let i, _, _), .person(let i, _): i }
        }
    }

    private var pieces: [Piece] {
        var out: [Piece] = []
        func add(_ make: (Int) -> Piece) { out.append(make(out.count)) }
        func card(_ title: String, _ id: String) {
            if let uuid = UUID(uuidString: id) { add { .card($0, title: title, id: uuid) } } else { add { .word($0, AttributedString("# \(title)")) } }
        }
        if markdown {
            for piece in MarkdownFormat.pieces(raw) {
                switch piece {
                case .word(let w): add { .word($0, w) }
                case .lineBreak: add { .lineBreak($0) }
                case .card(let title, let id): card(title, id)
                case .person(let name): add { .person($0, name: name) }
                }
            }
            return out
        }
        for seg in ChatRefs.parse(raw) {
            switch seg {
            case .text(let t):
                let lines = t.components(separatedBy: "\n")
                for (n, line) in lines.enumerated() {
                    if n > 0 { add { .lineBreak($0) } }
                    for w in line.split(separator: " ", omittingEmptySubsequences: true) { add { .word($0, AttributedString(String(w))) } }
                }
            case .card(let title, let id): card(title, id)
            case .user(let name, _): add { .person($0, name: name) }
            }
        }
        return out
    }

    private var hasRefs: Bool { ChatRefs.parse(raw).contains { if case .text = $0 { false } else { true } } }

    var body: some View {
        if hasRefs { flow } else { Text(verbatim: raw).font(font).textSelection(.enabled) }
    }

    private var flow: some View {
        ChatFlowLayout(spacing: wordGap, lineSpacing: 4, centered: markdown) {
            ForEach(pieces) { piece in
                switch piece {
                case .word(_, let w):
                    // Punctuation sticks to what stands before it ("… Chip." without a gap).
                    Text(w).font(font).layoutValue(key: ChatGlue.self, value: w.characters.first.map { ".,;:!?)".contains($0) } ?? false)
                case .lineBreak: Color.clear.frame(width: 0, height: 0).layoutValue(key: ChatLineBreak.self, value: true)
                case .card(_, let title, let id):
                    Button { app.open(.task(taskID: id, projectID: app.tasks.first { $0.id == id }?.projectID)) } label: { chip("#", title) }
                        .buttonStyle(.plain).focusEffectDisabled().accessibilityLabel(Text(verbatim: title)).accessibilityHint(Text("chat.ref.hint"))
                        .accessibilityAddTraits(.isLink).accessibilityIdentifier("chat.ref.card")
                case .person(_, let name):
                    chip("@", name).accessibilityLabel(Text(verbatim: "@\(name)")).accessibilityIdentifier("chat.ref.person")
                }
            }
        }
    }

    private func chip(_ mark: String, _ title: String) -> some View {
        Text(verbatim: "\(mark) \(title)").font(.footnote.weight(.semibold)).foregroundStyle(Color.brand)
            .padding(.horizontal, Space.s).padding(.vertical, 3).frame(minHeight: 26)
            .background(Color.brand.opacity(0.10), in: Capsule())
            .overlay(Capsule().inset(by: 0.5).stroke(Color.brand.opacity(0.55), lineWidth: 1))
    }
}

private struct ChatLineBreak: LayoutValueKey { static let defaultValue = false }
private struct ChatGlue: LayoutValueKey { static let defaultValue = false }

/// Words and chips left to right, wrapping at the proposed width; a `ChatLineBreak` view starts a new line.
struct ChatFlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    /// Centers every item in its line, so words sit level with the taller reference capsules.
    var centered = false

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0, lineStart = 0
        func centerLine() {
            guard centered else { return }
            for i in lineStart..<frames.count { frames[i].origin.y += (lineHeight - frames[i].height) / 2 }
        }
        for v in subviews {
            if v[ChatLineBreak.self] {
                centerLine()
                frames.append(CGRect(x: x, y: y, width: 0, height: 0))
                y += lineHeight + lineSpacing; x = 0; lineHeight = 0; lineStart = frames.count
                continue
            }
            let size = v.sizeThatFits(.unspecified)
            if v[ChatGlue.self], x > 0 { x -= spacing - 1 }
            if x > 0, x + size.width > width + 0.5 { centerLine(); y += lineHeight + lineSpacing; x = 0; lineHeight = 0; lineStart = frames.count }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + spacing; lineHeight = max(lineHeight, size.height); maxX = max(maxX, x - spacing)
        }
        centerLine()
        return (frames, CGSize(width: maxX, height: y + lineHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let laidOut = arrange(bounds.width, subviews)
        for (v, f) in zip(subviews, laidOut.frames) {
            v.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading, proposal: ProposedViewSize(width: f.width, height: f.height))
        }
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
    @Environment(AppModel.self) private var app
    let projectID: UUID
    let thread: ChatThread
    @Binding var draft: String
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
        VStack(alignment: .leading, spacing: Space.xs) {
            ChatPickList(draft: $draft, cards: knownCards, people: people) { focused = true }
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
}

/// The cards (`#`) and people (`@`) offered while one is being typed; used by the chat and the assistant field.
struct ChatPickList: View {
    @Binding var draft: String
    let cards: [(id: UUID, title: String)]
    var people: [Assignee] = []
    let picked: () -> Void

    var body: some View {
        if let t = ChatRefs.activeTrigger(in: draft) {
            let found = t.kind == .card ? ChatRefs.filterCards(cards, query: t.query, title: \.title) : []
            let named = t.kind == .user ? ChatRefs.filterCards(people, query: t.query, title: \.displayName) : []
            if !found.isEmpty || !named.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.kind == .card ? "chat.pick.card" : "chat.pick.person").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, Space.m).padding(.top, Space.s)
                    ForEach(found, id: \.id) { c in pick(t, Text(verbatim: c.title), token: ChatRefs.cardToken(title: c.title, id: c.id), id: "chat.pick.card.\(c.id)") }
                    ForEach(named) { p in pick(t, Text(verbatim: p.displayName), token: ChatRefs.userToken(name: p.displayName, id: p.userID), id: "chat.pick.person") }
                }
                .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.m))
                .overlay(RoundedRectangle(cornerRadius: Radius.m).strokeBorder(Color.hairline))
                .accessibilityIdentifier("chat.suggestions")
            }
        }
    }

    private func pick(_ trigger: ChatTrigger, _ label: Text, token: String, id: String) -> some View {
        Button {
            draft = ChatRefs.applyPick(to: draft, trigger: trigger, token: token)
            picked()
        } label: { label.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.m).tapTarget() }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}
