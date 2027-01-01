#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone page "Für dich", rebuilt from the phone view of the web app (`ForYouView.svelte`, card 59C7CAC4).
/// Loading, push focus, sheets and alerts stay in `FeedView`; this is only what is on screen.
struct PhoneForYouPage<Decision: View>: View {
    @Environment(AppModel.self) private var app
    let model: FeedModel
    let forMe: ForMeModel
    let roleAsks: RoleAskModel
    let stack: DecisionStackModel
    let deploys: [WaitingDeploy]
    @Binding var openedDeploy: WaitingDeploy?
    @ViewBuilder let decision: (FeedDecisionCard) -> Decision
    let showImage: (FeedImage) -> Void
    let openTask: (UUID, UUID, String) -> Void
    let reload: () async -> Void
    /// "mine" or "all"; chosen once from the first answer, so it never jumps when the last own entry is handled.
    @State private var chosen: String?

    private var mine: ForMe? { forMe.visible(app) }
    private var segment: String { forMe.shownPhase(app) == .hidden ? "all" : chosen ?? "mine" }
    private var needs: [FeedNeedsYou] { model.state.needsYou.filter { !app.isSettled($0.questionID) && !app.isSettled($0.reviewID) } }
    private var chat: [ChatForYouEntry] { app.chatUnread?.forYou ?? [] }
    /// `minePlans` of the web app: a waiting plan of an own card belongs under "Nur an mich".
    private var myPlans: [FeedNeedsYou] {
        let own = Set(mine?.tasks.map(\.id) ?? [])
        return needs.filter { $0.kind == "plan" && $0.concernsMe == true && own.contains($0.taskID) }
    }
    private var hasRequests: Bool { !model.decisionCards.isEmpty || !model.state.accessRequests.isEmpty || !app.assistant.requests.isEmpty || !roleAsks.rows.isEmpty }
    /// The reason as the web app words it; its sentence for an unreachable server is shorter than the app's.
    private var feedFailure: LocalizedStringKey {
        let key = model.failureKey ?? "error.generic"
        return LocalizedStringKey(key == "error.network" ? "pwa.error.network" : key)
    }
    private var nothing: Bool {
        model.state.loaded && forMe.shownPhase(app) != .loading && forMe.shownPhase(app) != .failed
            && (mine?.isEmpty ?? true) && needs.isEmpty && model.state.posts.isEmpty && !hasRequests && chat.isEmpty && deploys.isEmpty
            // The stack stays on the page while it still has something to show or to take back.
            && (!showsStack || (stack.loaded && stack.open(app).isEmpty && !stack.state.canTakeBack))
    }

    /// An older server has no stack and no choice.
    private var showsStack: Bool { stack.asStack && !stack.unsupported }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            WaitingDeploysSection(items: deploys, opened: $openedDeploy)
            if !model.unsupported, !stack.unsupported, model.state.loaded || forMe.data != nil { stackSwitch }
            if model.unsupported {
                emptyCard("feed.unsupported", nil)
                moreViews
            } else if nothing {
                emptyCard("feed.empty", "feed.emptyHint").accessibilityIdentifier("forMe.empty")
                moreViews
            } else if !model.state.loaded, model.failed, forMe.data == nil {
                failure(feedFailure, identifier: "feed.failed") { await reload() }
                moreViews
            } else if !model.state.loaded, forMe.data == nil {
                loading
                moreViews   // reachable while loading, as before
            } else {
                // Own entries are there, the feed is not: say so, or "Ganzes Team" would just look empty.
                if !model.state.loaded, model.failed { failure(feedFailure, identifier: "feed.failed") { await reload() } }
                // Card 8D7100AF: the decision stack replaces the lists, unless the person switched it off.
                if showsStack { stackSection } else { needsSection }
                moreViews
                if !model.state.posts.isEmpty { posts }
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 32)
        .foregroundStyle(PWA.text)
        .font(PWA.font(15))
        .environment(\.pwaLook, true)
        .task { if app.phone.account == nil { await app.phone.load(app) } }
        .onChange(of: forMe.data != nil, initial: true) { _, loaded in
            guard loaded, chosen == nil, let mine else { return }
            chosen = mine.questions.isEmpty && mine.reviews.isEmpty && mine.tasks.isEmpty && myPlans.isEmpty ? "all" : "mine"
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            PhoneHeader().padding(.bottom, 16)
            SystemStatusBar()
            Text("view.feed")
                .font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
                .accessibilityAddTraits(.isHeader)
            Text("pwa.hint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                .padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 20)
    }

    // MARK: States

    private func emptyCard(_ title: LocalizedStringKey, _ hint: LocalizedStringKey?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles").font(.title2).foregroundStyle(PWA.muted).accessibilityHidden(true)
            Text(title).font(PWA.font(16, .semibold))
            if let hint { Text(hint).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).multilineTextAlignment(.center) }
        }
        .padding(24).frame(maxWidth: .infinity)
        .pwaModule()
        .accessibilityElement(children: .combine)
    }

    private func failure(_ title: LocalizedStringKey, identifier: String, retry: @escaping () async -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(PWA.font(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
            Button("forMe.retry") { Task { await retry() } }
                .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                .accessibilityIdentifier("forMe.retry")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var loading: some View {
        VStack(spacing: 12) {
            ForEach(0..<2, id: \.self) { _ in
                SkeletonRows(count: 2).frame(maxWidth: .infinity).padding(16).pwaModule()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("forMe.loading"))
        .accessibilityIdentifier("forMe.loading")
    }

    // MARK: "Braucht dich"

    @ViewBuilder private var needsSection: some View {
        let mineCount = mine.map { $0.questions.count + $0.reviews.count + $0.tasks.count } ?? 0
        if !needs.isEmpty || mineCount > 0 || hasRequests || !chat.isEmpty || forMe.shownPhase(app) != .hidden {
            VStack(alignment: .leading, spacing: 12) {
                needsHeader
                ForEach(model.decisionCards) { decision($0) }
                ForEach(model.state.accessRequests) { request in
                    PhoneAccessCard(request: request, busy: model.decidingAccess.contains(request.id)) { allow in
                        Task { await model.decide(request, allow: allow, app) }
                    }
                }
                if !app.assistant.requests.isEmpty { AssistantRequestsSection() }
                if !roleAsks.rows.isEmpty { RoleAskSection(model: roleAsks) }
                if segment == "mine" {
                    mineEntries
                } else {
                    ForEach(needs) { needCard($0) }
                }
                if !chat.isEmpty { chatSection }
            }
        }
    }

    // MARK: Decision stack

    private var stackSwitch: some View {
        Toggle("stack.switch", isOn: Binding(get: { stack.asStack }, set: { on in Task { await stack.show(asStack: on, app) } }))
            .font(PWA.font(14, .semibold, relativeTo: .subheadline))
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityIdentifier("forMe.stackSwitch")
    }

    /// Requests with controls of their own, as entries of the same pile: decided only by their own buttons.
    private var extras: [DecisionStackExtra] {
        var entries: [DecisionStackExtra] = model.decisionCards.compactMap { card in
            let createdAt: Date?
            switch card {
            case .single(let single): guard single.result == nil else { return nil }; createdAt = single.item.createdAt
            case .bundle(let bundle): guard bundle.outcome == nil else { return nil }; createdAt = bundle.bundle.createdAt
            }
            return DecisionStackExtra(id: "confirmation:\(card.id)", createdAt: createdAt, view: AnyView(decision(card).id(card.id)))
        }
        entries += model.state.accessRequests.map { request in
            DecisionStackExtra(id: "access:\(request.id.uuidString)", createdAt: request.lastAt, view: AnyView(
                PhoneAccessCard(request: request, busy: model.decidingAccess.contains(request.id)) { allow in
                    Task { await model.decide(request, allow: allow, app) }
                }))
        }
        if !app.assistant.requests.isEmpty {
            entries.append(DecisionStackExtra(id: "assistant", createdAt: nil, view: AnyView(AssistantRequestsSection())))
        }
        if !roleAsks.rows.isEmpty {
            entries.append(DecisionStackExtra(id: "roles", createdAt: nil, view: AnyView(RoleAskSection(model: roleAsks))))
        }
        return entries
    }

    /// Confirmations decided here keep their outcome below the pile.
    private var decidedCards: [FeedDecisionCard] {
        model.decisionCards.filter { card in
            switch card {
            case .single(let single): single.result != nil
            case .bundle(let bundle): bundle.outcome != nil
            }
        }
    }

    /// Blocked and due work is not a decision; questions, reviews and plans are in the stack.
    private var otherNeeds: [FeedNeedsYou] { needs.filter { !["question", "review", "plan"].contains($0.kind) } }
    private var myTasks: [TodoTask] {
        let listed = Set(otherNeeds.map(\.taskID))
        return (mine?.tasks ?? []).filter { !listed.contains($0.id) }
    }

    private var stackSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            PWALabel(text: Text("feed.needsYou")).accessibilityIdentifier("forMe.title")
            DecisionStackView(model: stack, extras: extras, showsEmpty: otherNeeds.isEmpty && myTasks.isEmpty,
                              openTask: openTask, changed: reload)
            ForEach(decidedCards) { decision($0) }
            ForEach(otherNeeds) { needCard($0) }
            if forMe.shownPhase(app) == .failed {
                failure("forMe.failed", identifier: "forMe.failed") { await forMe.load(app) }
            } else if forMe.failed {
                Text("forMe.stale").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            // The local copy carries unsent edits (a tick made offline).
            ForEach(myTasks) { task in PhoneTaskCard(task: app.tasks.first { $0.id == task.id } ?? task) }
            if mine?.truncated == true { Text("forMe.truncated").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            if !chat.isEmpty { chatSection }
        }
    }

    private func needCard(_ item: FeedNeedsYou) -> some View {
        PhoneNeedCard(item: item, needsChoice: item.reviewID.map(model.choiceReviewIDs.contains) ?? false,
                      files: item.reviewID.flatMap { model.reviewFiles[$0] } ?? 0,
                      hatched: item.reviewID.map(model.hatchedReviewIDs.contains) ?? false,
                      busy: model.busy.contains(item.id),
                      act: { action, input in Task { await model.perform(item, action, input: input, app); await forMe.load(app) } },
                      answerOwn: { text in Task { await model.answer(item, with: text, app); await forMe.load(app) } },
                      open: { openTask(item.taskID, item.projectID, item.taskTitle) },
                      changed: reload)
    }

    private var needsHeader: some View {
        let title = HStack(alignment: .firstTextBaseline, spacing: 8) {
            PWALabel(text: Text("feed.needsYou")).accessibilityIdentifier("forMe.title")
            if segment == "all", model.state.needsYouTotal > model.state.needsYou.count {
                Text("feed.needsYou.more \(model.state.needsYouTotal - model.state.needsYou.count)")
                    .font(PWA.mono(12, .regular)).foregroundStyle(PWA.muted)
            }
        }
        let segmented = PWASegmented(options: [("mine", "pwa.segment.mine"), ("all", "pwa.segment.all")], chosen: segment) { chosen = $0 }
        return Group {
            if forMe.shownPhase(app) == .hidden {
                title.frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { title.fixedSize(); Spacer(minLength: 8); segmented }
                    VStack(alignment: .leading, spacing: 8) { title; segmented }
                }
            }
        }
    }

    @ViewBuilder private var mineEntries: some View {
        switch forMe.shownPhase(app) {
        case .loading: loading
        case .failed: failure("forMe.failed", identifier: "forMe.failed") { await forMe.load(app) }
        case .empty, .content, .hidden:
            if forMe.failed {
                Text("forMe.stale").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            if let data = mine {
                if data.isEmpty, !hasRequests, myPlans.isEmpty {
                    Text("forMe.empty").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                        .padding(16).frame(maxWidth: .infinity)
                        .pwaModule()
                        .accessibilityIdentifier("forMe.empty")
                }
                ForEach(data.questions) { q in
                    PhoneQuestionCard(question: q, busy: forMe.busy.contains(q.id), changed: reload,
                                      answer: { text, own in Task { await forMe.answer(q, with: text, freeText: own, app) } },
                                      open: { open(q.taskID, q.projectID, q.taskTitle, .question(q.id)) })
                }
                ForEach(data.reviews) { r in
                    PhoneReviewCard(review: r, busy: forMe.busy.contains(r.id), changed: reload,
                                    decide: { d, note, variant in Task { await forMe.decide(r, d, note: note, variantID: variant, app) } },
                                    open: { open(r.taskID, r.projectID, r.taskTitle, .review(r.id)) })
                }
                ForEach(myPlans) { needCard($0) }
                ForEach(data.tasks) { task in
                    // The local copy carries unsent edits (a tick made offline).
                    PhoneTaskCard(task: app.tasks.first { $0.id == task.id } ?? task)
                }
                if data.truncated { Text("forMe.truncated").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            }
        }
    }

    private func open(_ taskID: UUID, _ projectID: UUID?, _ title: String?, _ focus: CardFocus) {
        guard let projectID = projectID ?? app.tasks.first(where: { $0.id == taskID })?.projectID else { return }
        app.cardFocus = .init(taskID: taskID, focus: focus)
        openTask(taskID, projectID, title ?? "")
    }

    // MARK: Chat

    private var chatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWALabel(text: Text("pwa.chat.title \(chat.count)")).accessibilityIdentifier("chat.forYou.title")
            Text("chat.forYou.explain").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(chat) { PhoneChatCard(entry: $0) }
        }
        .padding(.top, 8)
    }

    // MARK: More views

    private var moreViews: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWALabel(text: Text("moreViews.title")).accessibilityIdentifier("moreViews.title")
            VStack(spacing: 0) {
                moreRow("moreViews.now", "view.now", .now)
                moreLine
                moreRow("moreViews.overview", "view.commandCenter", .commandCenter)
                moreLine
                moreRow("moreViews.activity", "view.activity", .activity)
                moreLine
                moreRow("moreViews.brain", "view.brain", .brain)
            }
            .padding(6)
            .pwaModule()
        }
    }

    private var moreLine: some View { PWA.line.frame(height: 1).padding(.horizontal, 12) }

    private func moreRow(_ id: String, _ title: LocalizedStringKey, _ item: SidebarItem) -> some View {
        Button { app.selection = item } label: {
            HStack {
                Text(title).font(PWA.font(14, .medium, relativeTo: .subheadline))
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(PWA.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: News

    private var posts: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            PWALabel(text: Text("feed.posts"))
            ForEach(model.state.posts) { post in
                PhonePostCard(post: post, showImage: showImage) { openTask(post.taskID, post.projectID, post.taskTitle) }
                    .onAppear { if post.id == model.state.posts.last?.id { Task { await model.loadMore(app) } } }
            }
            if model.loadingMore { ProgressView().frame(maxWidth: .infinity) }
        }
    }
}

// MARK: Header

/// Logo, speaker holes and the three keys (assistant, new task, account) like the phone view's device head.
private struct PhoneHeader: View {
    @Environment(AppModel.self) private var app
    @Environment(\.quickAddBox) private var quickAddBox
    @State private var adding = false
    @State private var showHelp = false

    private var initials: String {
        let parts = (app.user?.displayName ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    private var keyValue: String {
        [app.profilePicture == nil ? nil : String(localized: "profile.picture.own"),
         app.teamInvitations.isEmpty ? nil : String(localized: "notifications.invitations \(app.teamInvitations.count)")]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private let key = PWAKey(height: 46, radius: 14, fontSize: 13, horizontalPadding: 0, fill: false)

    var body: some View {
        HStack(spacing: 14) {
            Image("PWALogo").resizable().frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                .accessibilityHidden(true)
            PWASpeakerHoles()
            HStack(spacing: 10) {
                Button { app.toggleAssistant() } label: { Image(systemName: "sparkles").font(.system(size: 18)).frame(width: 46) }
                    .buttonStyle(key)
                    .accessibilityLabel(Text("assistant.title"))
                    .accessibilityValue(app.assistant.isOpen ? Text("assistant.opened") : Text(verbatim: ""))
                    .accessibilityIdentifier("assistant.open")
                Button { Haptics.tap(); adding = true } label: { Image(systemName: "plus").font(.system(size: 20, weight: .medium)).frame(width: 46) }
                    .buttonStyle(key)
                    .accessibilityLabel(Text("task.add"))
                    .accessibilityIdentifier("quickAddButton")
                Menu {
                    AccountMenuItems(showHelp: $showHelp)
                } label: {
                    if app.profilePicture == nil {
                        Text(verbatim: initials).frame(width: 46)
                    } else {
                        AccountAvatar(side: 38).frame(width: 46) // inside the key, like the web app's account menu
                    }
                }
                .menuStyle(.button)
                .buttonStyle(key)
                .overlay(alignment: .topTrailing) {
                    if !app.teamInvitations.isEmpty { Circle().fill(PWA.bad).frame(width: 9, height: 9).accessibilityHidden(true) }
                }
                .accessibilityLabel(Text("account.menu"))
                .accessibilityValue(Text(verbatim: keyValue))
                .accessibilityIdentifier("accountMenu")
            }
            // The keys keep their size; the label of a key is never enlarged out of it (the system shows it large on long press).
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityShowsLargeContentViewer()
        }
        .sheet(isPresented: $adding) { QuickAddSheet(projectID: quickAddBox?.context?.projectID, dueDate: quickAddBox?.context?.dueDate).environment(\.pwaLook, false) }
        .sheet(isPresented: $showHelp) { HelpView().environment(\.pwaLook, false) }
    }
}

// MARK: Cards

/// "A connection wanted a project" (`AccessRequestCard` of the web app, ADR 0028).
private struct PhoneAccessCard: View {
    let request: FeedAccessRequest
    let busy: Bool
    let decide: (Bool) -> Void

    private var role: String {
        String(localized: String.LocalizationValue("pwa.role.\(request.role)"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                PWAStatus(state: .waiting, title: Text("pwa.access.kind"))
                PWABadge(title: Text(verbatim: "MCP"))
            }
            Text("pwa.access.title \(request.connectionName) \(request.projectName)").font(PWA.font(16, .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Group {
                if request.count > 1 {
                    Text("pwa.access.many \(request.count) \(request.lastAt.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("pwa.access.once \(request.lastAt.formatted(date: .abbreviated, time: .shortened))")
                }
                Text("pwa.access.hint \(role)").fixedSize(horizontal: false, vertical: true)
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            HStack(spacing: 8) {
                Button("pwa.access.allow") { decide(true) }.buttonStyle(PWAKey(primary: true)).accessibilityIdentifier("access.allow")
                Button("pwa.access.ignore") { decide(false) }.buttonStyle(PWAKey()).accessibilityIdentifier("access.ignore")
            }
            .disabled(busy)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("access.card")
    }
}

/// "Für <Name> · Jemand anderem geben", the answer controls and the talk button belong to every question card.
private struct PhoneQuestionCard: View {
    @Environment(AppModel.self) private var app
    let question: Question
    let busy: Bool
    let changed: () async -> Void
    /// The answer and whether it is the person's own text (not one of the options).
    let answer: (String, Bool) -> Void
    let open: () -> Void
    @State private var text = ""

    var body: some View {
        let q = question
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                PWAStatus(state: .waiting, title: Text("feed.kind.question")).padding(.bottom, 4)
                context(q.taskTitle, q.projectName)
                if let asker = q.askerDisplay {
                    Text(q.blocking ? "pwa.askedBy.blocking \(asker)" : "pwa.askedBy \(asker)")
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                AuditTimeText(date: q.createdAt, label: "time.asked", identifier: "audit.asked")
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                MarkdownText(q.prompt).font(PWA.font(16, .semibold)).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            ResponsibilityLine(kind: .question, itemID: q.id, projectID: q.projectID, assigneeID: q.assigneeID,
                               assigneeName: q.assigneeName, runner: q.agentQuestionID != nil, onChanged: changed)
            if !q.options.isEmpty {
                PhoneOptions(options: q.options.uniquelyKeyed { $0 }.map { ($0.id, $0.item) }, busy: busy) { answer($1, false) }
            }
            PWAField(placeholder: q.options.isEmpty ? "pwa.answerPlaceholder" : "pwa.ownAnswer", text: $text, busy: busy,
                     sendLabel: "cc.question.send", fieldID: "question.answer", sendID: "question.send") {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !busy else { return }
                answer(value, !q.options.isEmpty)
                text = ""
            }
            PhoneTalkButton(questionID: q.id)
            PhoneCardFooter(id: q.id, open: open)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(8) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("forMe.item.\(q.id.uuidString)")
        .onAppear { if text.isEmpty, q.options.isEmpty { text = app.sentAnswers[q.id] ?? "" } }
    }
}

/// The talk button of a question card; nothing at all (and no gap) while a conversation is not possible.
private struct PhoneTalkButton: View {
    @Environment(AppModel.self) private var app
    let questionID: UUID
    var body: some View {
        if app.phone.account != nil, app.phone.state == .ready { PhoneEntryButton(look: .card, focus: .question(questionID)) }
    }
}

/// "Task in Projekt" above a question or review.
private func context(_ task: String?, _ project: String?) -> some View {
    Text(verbatim: [project, task].compactMap { $0 }.joined(separator: " · "))
        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
}

/// "Details öffnen" under a rule at the foot of a card.
private struct PhoneCardFooter: View {
    let id: UUID
    let open: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            PWA.line.frame(height: 1).padding(.horizontal, -16)
            Button(action: open) {
                HStack {
                    Text("pwa.openDetails")
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .font(PWA.font(12.8, .semibold, relativeTo: .footnote))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("forMe.open.\(id.uuidString)")
        }
        .padding(.bottom, -12)
    }
}

/// The options of a question as keys next to each other, the first one dark.
private struct PhoneOptions: View {
    let options: [(id: String, label: String)]
    var primaryFirst = true
    let busy: Bool
    /// The key and the label of the tapped option.
    let pick: (String, String) -> Void

    @ScaledMetric(relativeTo: .subheadline) private var basis: CGFloat = 128

    var body: some View {
        PWAKeyRow(basis: basis) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                Button { pick(option.id, option.label) } label: { Text(verbatim: option.label) }
                    .buttonStyle(PWAKey(primary: primaryFirst && index == 0))
                    .disabled(busy)
            }
        }
    }
}

/// Note field with "request changes" as its send key, and "Freigeben" below; with text in the field nothing accepts.
private struct PhoneReviewControls: View {
    var variants: [ReviewVariant] = []
    /// False while the choice between variants is made on the card: only the note remains here.
    var withAccept = true
    let busy: Bool
    let decide: (ReviewDecision, String?, String?) -> Void
    @State private var note = ""
    @State private var choosingID: String?
    @State private var noteMissing = false

    private var locked: Bool { !ReviewNote.allows(.accept, draft: note) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !variants.isEmpty {
                ReviewVariantsView(variants: variants, busy: busy, choosingID: choosingID) { id in
                    guard !busy, !locked else { return }
                    choosingID = id
                    decide(.accept, nil, id)
                }
            }
            PWAField(placeholder: "pwa.notePlaceholder", text: $note, busy: busy, sendLabel: "cc.review.requestChanges",
                     fieldID: "review.note", sendID: "review.changes", emptyAllowed: true) {
                guard !busy else { return }
                noteMissing = !ReviewNote.allows(.requestChanges, draft: note)
                guard !noteMissing else { return }
                decide(.requestChanges, note, nil)
                note = ""
            }
            if noteMissing, !locked {
                Text("pwa.noteRequired").font(PWA.font(12, .medium, relativeTo: .caption)).foregroundStyle(PWA.bad)
                    .padding(.horizontal, 16).accessibilityIdentifier("review.noteRequired")
            }
            Text("pwa.sendHint").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).padding(.horizontal, 4)
            if variants.isEmpty && withAccept {
                Button("pwa.accept") {
                    guard !busy, !locked else { return }
                    decide(.accept, nil, nil)
                }
                .buttonStyle(PWAKey(primary: true, height: 48, radius: 14, fontSize: 15))
                .disabled(busy || locked)
                .accessibilityHint(locked ? Text("cc.review.accept.lockedHint") : Text(verbatim: ""))
                .accessibilityIdentifier("review.accept")
                if locked {
                    Text("cc.review.accept.lockedHint").font(PWA.font(12, .medium, relativeTo: .caption)).frame(maxWidth: .infinity)
                }
            }
        }
        .onChange(of: busy) { _, running in if !running { choosingID = nil } }
    }
}

private struct PhoneReviewCard: View {
    @Environment(AppModel.self) private var app
    let review: Review
    let busy: Bool
    let changed: () async -> Void
    let decide: (ReviewDecision, String?, String?) -> Void
    let open: () -> Void

    var body: some View {
        let r = review
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                PWAStatus(state: .waiting, title: Text("feed.kind.review")).padding(.bottom, 4)
                context(r.taskTitle, r.projectName)
                if let by = r.requestedByLabel {
                    Text("pwa.requestedBy \(by)").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                AuditTimeText(date: r.createdAt, label: "time.requested", identifier: "audit.requested")
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                if !r.variants.isEmpty { ChoiceNeededBadge() }
                MarkdownText(r.summary).font(PWA.font(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(r.attachmentIDs, id: \.self) { file in
                Button(action: open) {
                    RemoteImage(attachmentID: file, contentMode: .fit)
                        .frame(maxWidth: .infinity).frame(height: 192)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("pwa.reviewFile"))
                .accessibilityIdentifier("review.file")
            }
            ResponsibilityLine(kind: .review, itemID: r.id, projectID: r.projectID, assigneeID: r.reviewerID,
                               assigneeName: r.assigneeName, runner: r.agentJobID != nil, onChanged: changed)
            if app.mayDecideReview(reviewerID: r.reviewerID, projectID: r.projectID) {
                PhoneReviewControls(variants: r.variants, busy: busy, decide: decide)
                    .environment(\.variantTaskID, r.taskID)
            }
            PhoneCardFooter(id: r.id, open: open).padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule(hatched: !r.attachmentIDs.isEmpty || !r.variants.isEmpty)
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(8) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("forMe.item.\(r.id.uuidString)")
    }
}

/// An own card without question or review. Ticking off stays reachable by long press and as a VoiceOver action.
private struct PhoneTaskCard: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.undoManager) private var undoManager
    let task: TodoTask

    private var detail: String {
        let project = app.projects.first { $0.id == task.projectID }?.name
        let status: String? = switch TaskStatus(rawValue: task.status) {
        case .open: String(localized: "pwa.status.open")
        case .inProgress: String(localized: "pwa.status.inProgress")
        case .inReview: String(localized: "pwa.status.inReview")
        case .done: String(localized: "pwa.status.done")
        default: nil
        }
        let due = meta.planning(for: task.id)?.dueAt.map { $0.formatted(date: .abbreviated, time: .shortened) }
        return [project, status, due].compactMap { $0 }.joined(separator: " · ")
    }

    private func toggle() {
        Haptics.check()
        app.setDone(task.id, !task.isDone, undoManager: undoManager)
    }

    var body: some View {
        Button { app.path = [task] } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("pwa.kind.task").font(PWA.mono(12)).foregroundStyle(PWA.muted)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .pwaWell(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(verbatim: task.title).font(PWA.font(16, .semibold)).strikethrough(task.isDone).lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
                Text(verbatim: detail).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pwaModule()
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: "checkmark.circle") }
            Button { app.path = [task] } label: { Label("task.open", systemImage: "arrow.up.forward.square") }
        }
        .accessibilityAction(named: Text(task.isDone ? "task.markOpen" : "task.markDone")) { toggle() }
        .accessibilityIdentifier("forMe.item.\(task.id.uuidString)")
    }
}

/// One entry of "Ganzes Team": question, review, blocked, overdue or soon due (`needCard` of the web app).
private struct PhoneNeedCard: View {
    @Environment(AppModel.self) private var app
    let item: FeedNeedsYou
    let needsChoice: Bool
    /// Files the pending review asks to look at.
    var files = 0
    var hatched = false
    let busy: Bool
    let act: (FeedAction, String?) -> Void
    let answerOwn: (String) -> Void
    let open: () -> Void
    let changed: () async -> Void
    @State private var text = ""
    @State private var input: FeedAction?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var mayDecide: Bool { item.kind != "review" || app.mayDecideReview(reviewerID: item.assigneeID, projectID: item.projectID) }

    private var state: PWAStatus.State {
        switch item.kind {
        case "question", "review", "plan": .waiting
        case "blocked", "overdue": .late
        default: .open
        }
    }

    private var kindKey: LocalizedStringKey {
        switch item.kind {
        case "question": "feed.kind.question"
        case "review": "feed.kind.review"
        case "plan": "pwa.kind.plan"
        case "blocked": "feed.kind.blocked"
        case "overdue": "feed.kind.overdue"
        default: "feed.kind.due"
        }
    }

    private var timeKey: LocalizedStringKey {
        item.kind == "question" ? "time.asked" : item.kind == "review" ? "time.requested" : "time.created"
    }

    /// Headline and the rest: the first sentence leads, like `previewParts` of the web app.
    private var preview: (lead: String, rest: String) {
        let markdown = item.kind == "question" || item.kind == "review"
        let plain = markdown ? String(MarkdownFormat.attributed(item.title).characters) : item.title
        let detail = item.detail.map { String(MarkdownFormat.attributed($0).characters) } ?? ""
        var lead = plain, rest = ""
        if let end = plain.range(of: "(?<=[.?!])\\s+", options: .regularExpression) {
            lead = String(plain[..<end.lowerBound])
            rest = String(plain[end.upperBound...])
        }
        return (lead, [rest, detail].filter { !$0.isEmpty }.joined(separator: " "))
    }

    private var meta: String {
        let task = item.kind == "question" || item.kind == "review" ? item.taskTitle : nil
        let due = item.dueAt.map { $0.formatted(date: .abbreviated, time: .shortened) }
        return [item.projectName, task, due].compactMap { $0 }.joined(separator: " · ")
    }

    private var responsibility: (kind: AssignmentKind, id: UUID)? {
        switch item.kind {
        case "question": item.questionID.map { (.question, $0) }
        case "review": item.reviewID.map { (.review, $0) }
        default: nil
        }
    }

    private var actions: [FeedAction] {
        guard mayDecide else { return [] }
        return needsChoice ? item.actions.filter { $0.key != "accept" } : item.actions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    // With accessibility text the badge would break inside its word beside the time: below it, nothing cut.
                    let large = typeSize.isAccessibilitySize
                    let head = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
                    head {
                        PWAStatus(state: state, title: Text(kindKey))
                        AuditTimeText(date: item.createdAt, label: timeKey, identifier: "audit.need", menu: false)
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).lineLimit(large ? nil : 1)
                    }
                    if needsChoice { ChoiceNeededBadge() }
                    let parts = preview
                    Text(verbatim: parts.lead).font(PWA.font(16, .semibold)).lineLimit(large ? nil : 2)
                    if !parts.rest.isEmpty {
                        Text(verbatim: parts.rest).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).lineLimit(large ? nil : 3)
                    }
                    if files > 0 {
                        Text("pwa.lookAt \(files)").font(PWA.font(12, .semibold, relativeTo: .caption)).accessibilityIdentifier("need.lookAt")
                    }
                    Text(verbatim: meta).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("feed.openTask"))
            // Only servers with responsibility say whom an entry concerns.
            if item.concernsMe != nil, let who = responsibility {
                ResponsibilityLine(kind: who.kind, itemID: who.id, projectID: item.projectID, assigneeID: item.assigneeID,
                                   assigneeName: item.assigneeName, runner: item.actor?.type == "Run", onChanged: changed)
            }
            controls
            if item.kind == "question", let id = item.questionID { PhoneTalkButton(questionID: id) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule(hatched: hatched)
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(8) } }
        // A typed answer that failed to send is in the field again.
        .onAppear { if text.isEmpty, let id = item.questionID, let sent = app.sentAnswers[id], item.kind == "question" { text = sent } }
        .alert(Text(verbatim: input?.label ?? ""), isPresented: Binding(get: { input != nil }, set: { if !$0 { input = nil } })) {
            TextField(accessible: "feed.note", text: $text)
            Button("save") { if let input { act(input, text) }; text = ""; input = nil }
            Button("cancel", role: .cancel) { text = ""; input = nil }
        }
    }

    @ViewBuilder private var controls: some View {
        if item.kind == "review", mayDecide, let accept = item.actions.first(where: { $0.key == "accept" }) ?? item.actions.first,
           let changes = item.actions.first(where: { $0.requiresInput }) {
            if needsChoice {
                Button("review.variants.openChoice", action: open).buttonStyle(PWAKey(primary: true)).disabled(busy)
            }
            PhoneReviewControls(withAccept: !needsChoice, busy: busy) { decision, note, _ in
                if decision == .accept { act(accept, nil) } else { act(changes, note) }
            }
        } else if item.kind == "question", item.actions.count == 1, item.actions[0].requiresInput {
            PWAField(placeholder: "pwa.answerPlaceholder", text: $text, busy: busy, sendLabel: "cc.question.send",
                     fieldID: "question.answer", sendID: "question.send") {
                act(item.actions[0], text); text = ""
            }
        } else if !actions.isEmpty {
            // A runner can ask with a repeated option, hence numbered keys.
            let keyed = actions.uniquelyKeyed { $0.id }
            PhoneOptions(options: keyed.map { ($0.id, $0.item.label) }, busy: busy) { id, _ in
                guard let action = keyed.first(where: { $0.id == id })?.item else { return }
                if action.requiresInput { input = action } else { act(action, nil) }
            }
            if item.kind == "question", item.questionID != nil, !item.options.isEmpty {
                PWAField(placeholder: "pwa.ownAnswer", text: $text, busy: busy, sendLabel: "cc.question.send",
                         fieldID: "question.answer", sendID: "question.send") {
                    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty, !busy else { return }
                    answerOwn(value)
                    text = ""
                }
            }
        }
    }
}

private struct PhoneChatCard: View {
    @Environment(AppModel.self) private var app
    let entry: ChatForYouEntry

    private var title: String { entry.key == ChatThread.projectKey ? String(localized: "chat.projectChat") : entry.title }
    private var context: String {
        let project = String(localized: "chat.forYou.in \(entry.projectName)")
        let reason = entry.reason == .mention ? String(localized: "chat.forYou.mention") : String(localized: "chat.forYou.reply")
        return "\(project) · \(reason)"
    }

    var body: some View {
        let words = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(verbatim: title).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                if let new = ChatWording.newLabel(entry.unread) {
                    Text(verbatim: new).font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.primaryText)
                        .padding(.horizontal, 8).padding(.vertical, 1)
                        .background(PWA.primaryBottom, in: Capsule())
                }
            }
            Text(verbatim: context).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            if let message = entry.lastMessage, let line = ChatWording.lastLine(message) {
                Text(verbatim: line).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        let button = Button("chat.forYou.open") { app.openConversation(projectID: entry.projectID, key: entry.key) }
            .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
            .accessibilityLabel(Text("chat.forYou.openNamed \(title) \(entry.projectName)"))
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { words.frame(minWidth: 150, idealWidth: 150); button.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { words; button }
        }
        .padding(16)
        .pwaModule()
    }
}

private struct PhonePostCard: View {
    let post: FeedPost
    let showImage: (FeedImage) -> Void
    let open: () -> Void

    private var title: LocalizedStringKey {
        switch (post.postKind, post.state) {
        case (.progress, _): "feed.post.progress"
        case (.build, _): "feed.post.build"
        case (.done, _): "pwa.post.done"
        case (.review, "accepted"): "pwa.post.reviewAccepted"
        case (.review, _): "pwa.post.reviewChanges"
        case (.question, _): "pwa.post.answered"
        case (.comment, _): "feed.post.comment"
        case (.agentRun, "started"): "feed.post.runStarted"
        case (.agentRun, "failed"): "feed.post.runFailed"
        case (.agentRun, "stopped"): "feed.post.runStopped"
        case (.agentRun, _): "feed.post.runFinished"
        default: "feed.post.other"
        }
    }
    private var actor: String { post.actor.name ?? (post.actor.isAgent ? String(localized: "feed.agent") : "") }
    private func plain(_ markdown: String) -> String { String(MarkdownFormat.attributed(markdown).characters) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 4) {
                    (Text(verbatim: actor.isEmpty ? "" : actor + " ") + Text(title)).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                    if let text = post.text, !text.isEmpty { Text(verbatim: plain(text)).font(PWA.font(14, relativeTo: .subheadline)).lineLimit(3) }
                    if let detail = post.detail { Text(verbatim: "→ " + plain(detail)).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).lineLimit(2) }
                    Text(verbatim: [post.projectName, post.taskTitle, CommandFormat.relative(post.createdAt)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("feed.openTask"))
            if let percent = post.percent {
                HStack(spacing: 12) {
                    PWATicks(percent: percent)
                    Text(verbatim: "\(percent) %").font(PWA.font(12, relativeTo: .caption)).monospacedDigit().foregroundStyle(PWA.muted)
                        .accessibilityHidden(true)
                }
            }
            if !post.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(post.images) { image in
                            Button { showImage(image) } label: {
                                RemoteImage(attachmentID: image.attachmentID)
                                    .frame(width: 256, height: 192)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .padding(4)
                                    .pwaWell(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: image.label ?? image.filename))
                            .accessibilityHint(Text("cc.build.open"))
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
    }
}
#endif
