import SwiftUI
import TodoCore

/// First tab: "Für dich". Cards in the app's design system, no list chrome. With `showsAgentOverview` (iPhone tab,
/// navigation variant A) it starts with the agent overview (Läuft, Fragen, Reviews; one tap to the Steuerzentrale),
/// then what needs you, then today's tasks, then the news.
struct FeedView: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    @Environment(\.scenePhase) private var scenePhase
    var showsAgentOverview = true
    /// iPhone tab only; on iPad and Mac the sidebar carries the Lage-Ampel.
    var showsSystemStatus = false
    /// iPhone only (card 59C7CAC4): the page looks like the phone view of the web app, under Apple's tab bar.
    var phoneLook = false
    @State private var model = FeedModel()
    @State private var forMe = ForMeModel()
    @State private var roleAsks = RoleAskModel()
    @State private var shown: FeedImage?
    @State private var openedDeploy: WaitingDeploy?

    /// Today's rows shown inline; the rest is one tap away in "Aufgaben".
    private static let todayLimit = 5

    /// DEBUG only: `TODO_DEBUG_FEED_POSTS=1` hides the needs-you section so screenshots can reach the posts (no touch input in the simulator).
    private static var debugPostsOnly: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["TODO_DEBUG_FEED_POSTS"] == "1"
        #else
        false
        #endif
    }

    /// With the today section below, due and overdue items would show twice; agent items (question, review, blocked) stay.
    private var needsYouItems: [FeedNeedsYou] {
        // What "Für mich" above already lists is not repeated here.
        let needs = forMe.remaining(model.state.needsYou).filter { !app.isSettled($0.questionID) && !app.isSettled($0.reviewID) }
        guard showsAgentOverview else { return needs }
        return needs.filter { $0.kind != "due" && $0.kind != "overdue" }
    }

    private var hasMessagesForYou: Bool { !(app.chatUnread?.forYou.isEmpty ?? true) }

    private var todayTasks: [TodoTask] {
        let overdue = meta.overdue.map(\.task)
        let today = app.today.sorted { ($0.planning.dueAt ?? .distantFuture) < ($1.planning.dueAt ?? .distantFuture) }.map(\.task)
        return (overdue + today).filter { !$0.isDone }
    }

    var body: some View {
        let today = showsAgentOverview ? todayTasks : []
        let deploys = Self.debugPostsOnly ? [] : app.waitingDeploys()
        ScrollViewReader { proxy in
        ScrollView {
            #if os(iOS)
            if phoneLook {
                PhoneForYouPage(model: model, forMe: forMe, roleAsks: roleAsks, deploys: deploys, openedDeploy: $openedDeploy,
                                decision: { decisionCard($0) }, showImage: { shown = $0 }, openTask: openTask, reload: { await reload() })
            } else {
                cards(proxy, deploys: deploys, today: today)
            }
            #else
            cards(proxy, deploys: deploys, today: today)
            #endif
        }
        .modifier(FeedGround(phoneLook: phoneLook))
        .onChange(of: model.decisionCards.map(\.id)) { _, _ in resolveConfirmationFocus(proxy, refreshed: false) }
        .onChange(of: app.confirmationFocus) { _, focus in
            // Already on screen (foreground tap): refresh first, the request may be new.
            guard focus != nil else { return }
            Task { await reload(); resolveConfirmationFocus(proxy, refreshed: true) }
        }
        .onChange(of: app.roleAskFocus) { _, focus in
            guard focus != nil else { return }
            Task { await resolveRoleAskFocus(proxy) }
        }
        .task(id: model.state.loaded) { resolveConfirmationFocus(proxy, refreshed: false) }
        // Start tab on iPhone: capture from here too, like the PWA's global "+" (it was the only main tab without it).
        .quickAdd()
        .navigationTitle("view.feed")
        .refreshable { await reload(clearResults: true) }
        .waitingDeploySheet($openedDeploy)
        .onAppear { model.seed(app); forMe.seed(app); roleAsks.seed(app) }
        .task {
            #if os(iOS)
            model.failureShownOnPage = phoneLook
            #endif
            await reload(); resolveConfirmationFocus(proxy, refreshed: true)
        }
        .task { await resolveRoleAskFocus(proxy) }
        .task { if showsSystemStatus { await app.systemStatus.poll(app) } }
        .onChange(of: scenePhase) { _, phase in if phase == .active, showsAgentOverview { Task { await app.refreshCommandSummary() } } }
        .sheet(item: $shown) { image in
            NavigationStack {
                RemoteImage(attachmentID: image.attachmentID, contentMode: .fit).padding(Space.l)
                    .navigationTitle(Text(verbatim: image.label ?? image.filename))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { shown = nil } } }
            }
            #if os(macOS)
            .frame(minWidth: 420, idealWidth: 520, minHeight: 520, idealHeight: 640)
            #endif
        }
        .alert(LocalizedStringKey(model.errorKey ?? ""), isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil } })) {
            Button("ok") {}
        }
        } // ScrollViewReader
    }

    /// The cards of iPad and Mac.
    private func cards(_ proxy: ScrollViewProxy, deploys: [WaitingDeploy], today: [TodoTask]) -> some View {
        LazyVStack(alignment: .leading, spacing: Space.m) {
            if showsSystemStatus { SystemStatusBar() }
            if showsAgentOverview, !Self.debugPostsOnly { moreViewsJump(proxy) }
            WaitingDeploysSection(items: deploys, opened: $openedDeploy)
            // "Nothing waits for you" would contradict open confirmations or new messages right below it.
            if !Self.debugPostsOnly, ForMe.showsSection(isEmpty: forMe.shownPhase(app) == .empty, hasRequests: !app.assistant.requests.isEmpty || !roleAsks.rows.isEmpty,
                                                          feedLoaded: model.state.loaded || model.failed || model.unsupported,
                                                          hasOtherWaiting: !model.decisionCards.isEmpty || hasMessagesForYou || !deploys.isEmpty) {
                ForMeSection(model: forMe, roleAsks: roleAsks) { await reload() }
            }
            if showsAgentOverview { AgentOverviewCard() }
            // Part of "Für mich"; on its own only where that section is not shown.
            if !app.assistant.requests.isEmpty, forMe.shownPhase(app) == .hidden, !Self.debugPostsOnly { AssistantRequestsSection() }
            if model.unsupported {
                EmptyState(symbol: "icloud.slash", title: "feed.unsupported", message: "feed.unsupportedHint").padding(.top, Space.xxl)
            } else if !model.state.loaded {
                if model.failed { EmptyState(symbol: "wifi.exclamationmark", title: "feed.failed", message: "feed.failedHint").padding(.top, Space.xxl) }
                else { SkeletonRows(count: 5) }
            } else if model.state.isEmpty && today.isEmpty && model.decisionCards.isEmpty && app.assistant.requests.isEmpty && roleAsks.rows.isEmpty && !hasMessagesForYou && deploys.isEmpty {
                EmptyState(symbol: "sparkles", title: "feed.empty", message: "feed.emptyHint").padding(.top, Space.xxl)
            } else {
                if !model.decisionCards.isEmpty, !Self.debugPostsOnly { confirmations }
                if !needsYouItems.isEmpty, !Self.debugPostsOnly { needsYou }
                if !Self.debugPostsOnly { ChatForYouSection() }
                if !today.isEmpty { todaySection(today) }
                if !model.state.posts.isEmpty { posts }
            }
            if showsAgentOverview, !Self.debugPostsOnly { moreViews.id(Self.moreViewsAnchor) }
        }
        .pageMargins().padding(.top, Space.m)
        // Room below the last card.
        .padding(.bottom, Space.xl + Space.m)
        .readableWidth()
    }

    /// A tapped `action_request` push names its request (`AppModel.confirmationFocus`): scroll to the card and outline it.
    /// If the feed does not list the request (decided elsewhere, expired, unknown id) nothing else happens: "Für dich"
    /// simply stays open. `refreshed` marks the call after a reload; before that a missing card may just not be loaded yet.
    private func resolveConfirmationFocus(_ proxy: ScrollViewProxy, refreshed: Bool) {
        guard let id = app.confirmationFocus else { return }
        if let card = model.pendingCardID(containing: id) {
            app.confirmationFocus = nil
            model.highlightedConfirmation = id
            Task {
                try? await Task.sleep(for: .milliseconds(150)) // the card is laid out after the feed state changed
                withAnimation { proxy.scrollTo(card, anchor: .top) }
            }
        } else if refreshed, model.state.loaded, !model.loading {
            app.confirmationFocus = nil
        }
    }

    /// A tapped role request notification (`AppModel.roleAskFocus`): fetch the list, scroll to the request and outline it;
    /// one that is not open any more gets a notice. Without a connection nothing is claimed.
    private func resolveRoleAskFocus(_ proxy: ScrollViewProxy) async {
        guard let focus = app.roleAskFocus, app.client != nil, await roleAsks.load(app), app.roleAskFocus == focus else { return }
        app.roleAskFocus = nil
        guard let ask = RoleAsk.tapped(in: roleAsks.pending, requestID: focus.requestID, projectID: focus.projectID) else {
            app.noticeKey = "notice.roleAskGone"
            return
        }
        roleAsks.highlighted = ask.id
        try? await Task.sleep(for: .milliseconds(400)) // the card is laid out, and "Für mich" above has its height
        withAnimation { proxy.scrollTo(ask.id, anchor: .center) }
    }

    private func reload(clearResults: Bool = false) async {
        async let roles = roleAsks.load(app, clearResults: clearResults)
        async let mine: Void = forMe.load(app)
        async let assistant: Void = app.assistant.loadRequests(app)
        guard showsAgentOverview else { await model.load(app); _ = await (mine, assistant, roles); return }
        async let feed: Void = model.load(app)
        async let summary: Void = app.refreshCommandSummary()
        async let agenda: Void = app.reloadAgenda()
        _ = await (mine, assistant, feed, summary, agenda)
    }

    private func todaySection(_ tasks: [TodoTask]) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("view.today").font(Font.sectionTitle).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader)
                CountBadge(count: tasks.count)
                Spacer(minLength: Space.s)
                Button { app.selection = .today } label: {
                    HStack(spacing: Space.xxs) {
                        Text("forYou.today.all")
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.brandText)
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("forYou.today.all")
            }
            .padding(.top, Space.s)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(tasks.prefix(Self.todayLimit).enumerated()), id: \.element.id) { index, task in
                    if index > 0 { Divider().padding(.leading, TapTarget.minimum) }
                    TaskRow(task: task).padding(.vertical, Space.xxs).padding(.trailing, Space.s)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    /// Agents asking to do something large or irreversible (ADR 0026); first, because nothing happens until decided.
    private var confirmations: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("confirm.section").font(Font.sectionTitle).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader)
            ForEach(model.decisionCards) { card in
                decisionCard(card)
            }
        }
    }

    @ViewBuilder private func decisionCard(_ card: FeedDecisionCard) -> some View {
        switch card {
        case .single(let card):
            ConfirmationCard(item: card.item, outcome: card.result, busy: model.deciding.contains(card.item.id),
                             highlighted: model.highlightedConfirmation == card.item.id && card.result == nil) { confirm in
                if model.highlightedConfirmation == card.item.id { model.highlightedConfirmation = nil }
                Task { await model.decide(card.item, confirm: confirm, app) }
            }
        case .bundle(let card):
            let key = card.bundle.key
            let pending = card.outcome == nil
            BundleCard(bundle: card.bundle, outcome: card.outcome, stillOpen: card.stillOpen,
                       busy: pending && model.decidingBundles.contains(key),
                       error: pending ? model.bundleErrors[key] : nil,
                       highlighted: pending && card.bundle.items.contains { $0.id == model.highlightedConfirmation },
                       expanded: Binding(get: { model.expandedBundles.contains(key) },
                                         set: { if $0 { model.expandedBundles.insert(key) } else { model.expandedBundles.remove(key) } }),
                       deselected: Binding(get: { model.deselected[key] ?? [] }, set: { model.deselected[key] = $0 })) { decision in
                model.highlightedConfirmation = nil
                Task { await model.decide(card.bundle, decision, app) }
            }
        }
    }

    private var needsYou: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text("feed.needsYou").font(Font.sectionTitle).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader)
                // With the agent overview the counters above carry the totals; the server's remainder may be only due items.
                if !showsAgentOverview, model.state.needsYouTotal > model.state.needsYou.count {
                    Text("feed.needsYou.more \(model.state.needsYouTotal - model.state.needsYou.count)").font(.caption).foregroundStyle(Color.textSecondary)
                }
            }
            ForEach(needsYouItems) { item in
                NeedsYouCard(item: item, needsChoice: item.reviewID.map(model.choiceReviewIDs.contains) ?? false, busy: model.busy.contains(item.id)) { action, input in
                    Task { await model.perform(item, action, input: input, app); await forMe.load(app) }
                } open: { openTask(item.taskID, item.projectID, item.taskTitle) }
                    changed: { await reload() }
            }
        }
    }

    /// "Weitere Ansichten" like the PWA: the views that are no tab or sidebar entry of their own (step 1 of the rebuild).
    private var moreViews: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("moreViews.title").font(Font.sectionTitle).foregroundStyle(Color.textSecondary)
                .accessibilityAddTraits(.isHeader).padding(.top, Space.s)
            VStack(spacing: 0) {
                moreRow("moreViews.now", "view.now", .now)
                Divider().padding(.leading, Space.l)
                moreRow("moreViews.overview", "view.commandCenter", .commandCenter)
                Divider().padding(.leading, Space.l)
                moreRow("moreViews.activity", "view.activity", .activity)
                Divider().padding(.leading, Space.l)
                moreRow("moreViews.brain", "view.brain", .brain)
            }
            .cardSurface()
        }
    }

    private static let moreViewsAnchor = "moreViews.anchor"

    /// B3: "Weitere Ansichten" sit at the end of "Für dich" like in the PWA; this line at the top says so and names them,
    /// so Jetzt, Überblick, Aktivität and Brain are two taps away (this line, then the row) without hunting.
    private func moreViewsJump(_ proxy: ScrollViewProxy) -> some View {
        Button { withAnimation { proxy.scrollTo(Self.moreViewsAnchor, anchor: .top) } } label: {
            HStack(spacing: Space.s) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("moreViews.title").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    Text("moreViews.jump.list").font(.footnote).foregroundStyle(Color.textSecondary)
                }
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Space.m)
            .tapTarget()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("moreViews.title"))
        .accessibilityValue(Text("moreViews.jump.list"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("moreViews.jump")
    }

    private func moreRow(_ id: String, _ title: LocalizedStringKey, _ item: SidebarItem) -> some View {
        Button { app.selection = item } label: {
            HStack {
                Text(title).font(.body).foregroundStyle(Color.primary)
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .tapTarget()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var posts: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("feed.posts").font(Font.sectionTitle).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader).padding(.top, Space.s)
            ForEach(model.state.posts) { post in
                PostCard(post: post, showImage: { shown = $0 }) { openTask(post.taskID, post.projectID, post.taskTitle) }
                    .onAppear { if post.id == model.state.posts.last?.id { Task { await model.loadMore(app) } } }
            }
            if model.loadingMore { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    private func openTask(_ id: UUID, _ projectID: UUID, _ title: String) {
        app.path = [app.tasks.first { $0.id == id } ?? TodoTask(id: id, projectID: projectID, title: title)]
    }
}

/// Top of "Für dich": what the agents are doing. The header with the three counters opens the Steuerzentrale
/// (one tap from the start tab); below it up to three running cards with progress, each opening its task.
struct AgentOverviewCard: View {
    @Environment(AppModel.self) private var app

    private var summary: CommandSummary { app.shown(app.commandSummary ?? CommandSummary()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Button { app.selection = .commandCenter } label: {
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text("forYou.agents").font(Font.sectionTitle).foregroundStyle(Color.textSecondary)
                        Spacer(minLength: Space.s)
                        HStack(spacing: Space.xxs) {
                            Text("forYou.openCommandCenter")
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.brandText)
                    }
                    AdaptiveStack(spacing: Space.s) {
                        stat("running", count: summary.running, title: "cc.lane.running")
                        stat("question", count: summary.openQuestions, title: "forYou.questions")
                        stat("review", count: summary.pendingReviews, title: "forYou.reviews")
                    }
                    // Not known yet is not zero.
                    .redacted(reason: app.commandSummary == nil ? .placeholder : [])
                }
                .contentShape(Rectangle())
                .tapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("forYou.openCommandCenter"))
            .accessibilityValue(app.commandSummary == nil ? Text("loading") : Text("forYou.a11y.summary \(summary.running) \(summary.openQuestions) \(summary.pendingReviews)"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("forYou.commandCenter")
            if !app.runningCards.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(app.runningCards.enumerated()), id: \.element.id) { index, card in
                        if index > 0 { Divider() }
                        RunningCardRow(card: card)
                    }
                }
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func stat(_ lane: String, count: Int, title: LocalizedStringKey) -> some View {
        let color = count > 0 ? LanePresentation.color(lane) : Color.textSecondary
        // Count above the label: three tiles fit the iPhone width without truncating "Reviews".
        return VStack(alignment: .leading, spacing: Space.xxs) {
            Text(verbatim: String(count)).font(.title2.weight(.bold)).monospacedDigit()
            HStack(spacing: Space.xs) {
                Image(systemName: LanePresentation.symbol(lane)).font(.caption2).accessibilityHidden(true)
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1)
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
    }
}

/// One card of the "Läuft" lane: title, project and agent, progress, latest note.
private struct RunningCardRow: View {
    @Environment(AppModel.self) private var app
    let card: CommandCard

    private var subtitle: String {
        [card.project.name, card.agent?.claimedLabel].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        Button {
            app.path = [app.tasks.first { $0.id == card.task.id } ?? TodoTask(id: card.task.id, projectID: card.project.id, title: card.task.title)]
        } label: {
            VStack(alignment: .leading, spacing: Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text(verbatim: card.task.title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: Space.s)
                    Text(verbatim: "\(card.progress.percent) %").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.textSecondary)
                }
                ProgressView(value: Double(card.progress.percent), total: 100).tint(.brand).accessibilityHidden(true)
                if let note = card.latestUpdate?.text, !note.isEmpty {
                    MarkdownText(note).font(.footnote).foregroundStyle(Color.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }
                if !subtitle.isEmpty {
                    Text(verbatim: subtitle).font(.caption).foregroundStyle(Color.textSecondary).lineLimit(1)
                }
            }
            .padding(.vertical, Space.s)
            .contentShape(Rectangle())
            .tapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("feed.openTask"))
    }
}

/// The leading action of a card is filled (brand with on-brand text); the others stay quiet and neutral.
private struct ActionStyle: ViewModifier {
    let primary: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if primary {
            content.buttonStyle(.primaryKey)
        } else {
            content.buttonStyle(AnswerChipStyle())
        }
    }
}

private struct NeedsYouCard: View {
    let item: FeedNeedsYou
    /// A review with variants: "Annehmen" is left out, a button leads to the card where the variant is chosen.
    var needsChoice = false
    let busy: Bool
    let act: (FeedAction, String?) -> Void
    let open: () -> Void
    var changed: () async -> Void = {}
    @Environment(AppModel.self) private var app
    @State private var text = ""
    @State private var input: FeedAction?

    /// A review that names somebody else is decided by that person or the project management only.
    private var mayDecide: Bool { item.kind != "review" || app.mayDecideReview(reviewerID: item.assigneeID, projectID: item.projectID) }

    /// Questions and reviews are written by agents in Markdown; task titles stay verbatim.
    private var titleText: Text {
        item.kind == "question" || item.kind == "review" ? Text(MarkdownFormat.attributed(item.title)) : Text(verbatim: item.title)
    }

    private var symbol: String {
        switch item.kind {
        case "question": "questionmark.bubble.fill"
        case "review": "checkmark.seal.fill"
        case "blocked": "exclamationmark.octagon.fill"
        default: "clock.badge.exclamationmark.fill"
        }
    }
    private var tint: Color { item.kind == "overdue" || item.kind == "blocked" ? .dueOverdue : item.kind == "due" ? .dueToday : .priority(2) }
    private var kindLabel: LocalizedStringKey {
        switch item.kind {
        case "question": "feed.kind.question"
        case "review": "feed.kind.review"
        case "blocked": "feed.kind.blocked"
        case "overdue": "feed.kind.overdue"
        default: "feed.kind.due"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button(action: open) {
                HStack(alignment: .top, spacing: Space.s) {
                    Image(systemName: symbol).font(.subheadline).foregroundStyle(tint).scaledSquare(24, relativeTo: .subheadline).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(kindLabel).font(.caption.weight(.semibold)).foregroundStyle(tint)
                        if needsChoice { ChoiceNeededBadge() }
                        titleText.font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                        if let detail = item.detail { MarkdownText(detail).font(.footnote).foregroundStyle(Color.textSecondary).multilineTextAlignment(.leading).lineLimit(3) }
                        Text(verbatim: [item.projectName, item.kind == "question" || item.kind == "review" ? item.taskTitle : nil, due].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Color.textSecondary).multilineTextAlignment(.leading).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .tapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("feed.openTask"))
            // Only servers with responsibility say whom an entry concerns.
            if item.concernsMe != nil, let who = responsibility {
                ResponsibilityLine(kind: who.kind, itemID: who.id, projectID: item.projectID, assigneeID: item.assigneeID,
                                   assigneeName: item.assigneeName, runner: item.actor?.type == "Run", entry: item.title, onChanged: changed)
                    .padding(.leading, 24 + Space.s)
            }
            if !visibleActions.isEmpty || (needsChoice && mayDecide) {
                if item.kind == "question", item.actions.count == 1, item.actions[0].requiresInput {
                    HStack(alignment: .bottom, spacing: Space.s) {
                        TextField(accessible: "cc.question.placeholder", text: $text, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(1...5)
                        Button { act(item.actions[0], text); text = "" } label: { Image(systemName: "paperplane.fill").tapTarget() }
                            .buttonStyle(.primaryKey).disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel(Text("cc.question.send"))
                    }
                } else {
                    FlowLayout(spacing: Space.s) {
                        if needsChoice && mayDecide {
                            Button(action: open) { Label("review.variants.openChoice", systemImage: "hand.tap.fill") }
                                .modifier(ActionStyle(primary: true)).disabled(busy)
                        }
                        // A question's options are its actions: the runner can ask with a repeated option, hence numbered keys.
                        ForEach(visibleActions.uniquelyKeyed { $0.id }) { keyed in
                            let action = keyed.item
                            let primary = !needsChoice && item.kind != "question" && action.id == visibleActions.first?.id
                            Button { if action.requiresInput { input = action } else { act(action, nil) } } label: {
                                Text(verbatim: action.label)
                            }
                            .modifier(ActionStyle(primary: primary)).disabled(busy)
                        }
                    }
                }
            }
            #if os(iOS)
            // Card 18ADA170: every open question in "Braucht dich" offers a conversation about exactly this question.
            if item.kind == "question", let id = item.questionID { PhoneEntryButton(look: .card, focus: .question(id)) }
            #endif
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(Space.s) } }
        // A typed answer that failed to send is in the field again.
        .onAppear { if text.isEmpty, let id = item.questionID, let sent = app.sentAnswers[id], item.actions.first?.requiresInput == true { text = sent } }
        .alert(Text(verbatim: input?.label ?? ""), isPresented: Binding(get: { input != nil }, set: { if !$0 { input = nil } })) {
            TextField(accessible: "feed.note", text: $text)
            Button("save") { if let input { act(input, text) }; text = ""; input = nil }
            Button("cancel", role: .cancel) { text = ""; input = nil }
        }
    }

    private var visibleActions: [FeedAction] {
        guard mayDecide else { return [] }
        return needsChoice ? item.actions.filter { $0.key != "accept" } : item.actions
    }

    private var responsibility: (kind: AssignmentKind, id: UUID)? {
        switch item.kind {
        case "question": item.questionID.map { (.question, $0) }
        case "review": item.reviewID.map { (.review, $0) }
        default: nil
        }
    }

    private var due: String? {
        guard let d = item.dueAt else { return nil }
        return d.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct PostCard: View {
    let post: FeedPost
    let showImage: (FeedImage) -> Void
    let open: () -> Void
    @ScaledMetric(relativeTo: .body) private var singleWidth: CGFloat = 220
    @ScaledMetric(relativeTo: .body) private var multiWidth: CGFloat = 150
    private static let imageAspect: CGFloat = 11.0 / 15.0

    private var title: LocalizedStringKey {
        switch (post.postKind, post.state) {
        case (.progress, _): "feed.post.progress"
        case (.build, _): "feed.post.build"
        case (.done, _): "feed.post.done"
        case (.review, "accepted"): "feed.post.reviewAccepted"
        case (.review, _): "feed.post.reviewChanges"
        case (.question, _): "feed.post.answered"
        case (.comment, _): "feed.post.comment"
        case (.agentRun, "started"): "feed.post.runStarted"
        case (.agentRun, "failed"): "feed.post.runFailed"
        case (.agentRun, "stopped"): "feed.post.runStopped"
        case (.agentRun, _): "feed.post.runFinished"
        case (.plan, _): LocalizedStringKey(post.planTitleKey)
        default: "feed.post.other"
        }
    }
    private var symbol: String {
        switch post.postKind {
        case .progress: "chart.bar.fill"
        case .build: "photo.fill"
        case .done: "checkmark.circle.fill"
        case .review: "checkmark.seal.fill"
        case .question: "bubble.left.and.bubble.right.fill"
        case .comment: "text.bubble.fill"
        case .agentRun: "terminal.fill"
        case .plan: "list.bullet.clipboard.fill"
        case nil: "circle.fill"
        }
    }
    private var actor: String { post.actor.name ?? (post.actor.isAgent ? String(localized: "feed.agent") : "") }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button(action: open) {
                HStack(alignment: .top, spacing: Space.s) {
                    Image(systemName: symbol).font(.subheadline).foregroundStyle(Color.brandText).scaledSquare(24, relativeTo: .subheadline).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        (Text(verbatim: actor.isEmpty ? "" : actor + " ") + Text(title)).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        if let text = post.text, !text.isEmpty { MarkdownText(text).font(.subheadline).multilineTextAlignment(.leading).lineLimit(3).truncationMode(.tail) }
                        if let detail = post.detail { Text(verbatim: "→ " + detail).font(.footnote).foregroundStyle(Color.textSecondary).multilineTextAlignment(.leading).lineLimit(2) }
                        if let p = post.percent { ProgressView(value: Double(p), total: 100).tint(.brand).accessibilityLabel(Text("\(p) %")) }
                        Text(verbatim: [post.projectName, post.taskTitle, CommandFormat.relative(post.createdAt)].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Color.textSecondary).multilineTextAlignment(.leading).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .tapTarget()
            }
            .buttonStyle(.plain)
            if !post.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(post.images) { image in
                            Button { showImage(image) } label: {
                                RemoteImage(attachmentID: image.attachmentID, small: true)
                                    .aspectRatio(Self.imageAspect, contentMode: .fit)
                                    .frame(width: post.images.count == 1 ? singleWidth : multiWidth)
                                    .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Color.hairline, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: image.label ?? image.filename))
                            .accessibilityHint(Text("cc.build.open"))
                        }
                    }
                }
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// Page ground: the app's canvas, or on the iPhone the device surface of the web app without a navigation bar.
private struct FeedGround: ViewModifier {
    let phoneLook: Bool
    func body(content: Content) -> some View {
        #if os(iOS)
        if phoneLook {
            content
                .background(LinearGradient(colors: [PWA.deviceTop, PWA.deviceBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                // Card text must not show through the talk bar and the tabs: the ground below the page is opaque there.
                .overlay {
                    GeometryReader { page in
                        PWA.deviceBottom.frame(height: page.safeAreaInsets.bottom)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                // The head scrolls away with the page like in the web app; the status bar keeps its own ground.
                .overlay(alignment: .top) { PWA.deviceTop.frame(height: 0).ignoresSafeArea(edges: .top) }
        } else {
            content.background(Color.canvas)
        }
        #else
        content.background(Color.canvas)
        #endif
    }
}

// MARK: Previews

private enum FeedPreviewData {
    static let needsYou: FeedNeedsYou? = {
        let json = """
        {"id":"q1","kind":"review","projectID":"\(UUID())","projectName":"Website-Relaunch","taskID":"\(UUID())","taskTitle":"Texte für Startseite freigeben","taskVersion":1,
         "title":"Texte sind eingebaut und getestet.","options":[],"blocking":false,
         "actions":[{"key":"accept","label":"Annehmen","method":"POST","path":"/x","requiresInput":false},{"key":"changes","label":"Änderungen anfordern","method":"POST","path":"/x","requiresInput":true}]}
        """
        return try? JSONDecoder().decode(FeedNeedsYou.self, from: Data(json.utf8))
    }()

    static let post: FeedPost? = {
        let json = """
        {"id":"\(UUID())","kind":"progress","event":"progress.posted","projectID":"\(UUID())","projectName":"Website-Relaunch","taskID":"\(UUID())","taskTitle":"Design-Review vorbereiten",
         "actor":{"type":"Agent","id":"\(UUID())","name":"Claude"},"text":"Farbpalette und Typografie sind im Entwurf.","percent":40,
         "images":[{"attachmentID":"\(UUID())","filename":"a.png","mediaType":"image/png","previewURL":"/x","label":"Entwurf"}]}
        """
        return try? JSONDecoder().decode(FeedPost.self, from: Data(json.utf8))
    }()
}

private enum FeedLongPreviewData {
    static let question: FeedNeedsYou? = {
        let json = """
        {"id":"q2","kind":"question","projectID":"\(UUID())","projectName":"Website-Relaunch","taskID":"\(UUID())","taskTitle":"Design-Review vorbereiten","taskVersion":1,
         "title":"Welche Variante der Arbeitsplatte soll ich für die Küche vorbereiten, und soll ich die Angebote der drei Anbieter vorher noch einmal vergleichen lassen?",
         "options":["Ja, bitte zuerst die Startseite für Mobilgeräte optimieren und danach erst die Desktop-Ansicht samt Tablet-Zwischengrößen überarbeiten, weil die meisten Besucher mobil kommen","Nein","Donaudampfschifffahrtsgesellschaftskapitänsmützenvariante"],"blocking":false,
         "actions":[{"key":"a","label":"Ja, bitte zuerst die Startseite für Mobilgeräte optimieren und danach erst die Desktop-Ansicht samt Tablet-Zwischengrößen überarbeiten, weil die meisten Besucher mobil kommen","method":"POST","path":"/x","requiresInput":false},{"key":"b","label":"Nein","method":"POST","path":"/x","requiresInput":false},{"key":"c","label":"Donaudampfschifffahrtsgesellschaftskapitänsmützenvariante","method":"POST","path":"/x","requiresInput":false}]}
        """
        return try? JSONDecoder().decode(FeedNeedsYou.self, from: Data(json.utf8))
    }()

    static let answered: FeedPost? = {
        let json = """
        {"id":"\(UUID())","kind":"question","event":"question.answered","projectID":"\(UUID())","projectName":"Website-Relaunch","taskID":"\(UUID())","taskTitle":"Texte für Startseite freigeben",
         "actor":{"type":"User","id":"\(UUID())","name":"Lino"},"text":"Ja, bitte kürzen. Die Einleitung ist zu lang und wiederholt sich im zweiten Absatz.\\n\\nZusätzlich sollen die drei Kernaussagen als Liste erscheinen, nicht als Fließtext. Bitte außerdem den Abschnitt zur Firmengeschichte komplett nach unten verschieben und die Überschriften auf maximal sechs Wörter beschränken.\\n\\nUnd bitte nichts am Impressum ändern.","images":[]}
        """
        return try? JSONDecoder().decode(FeedPost.self, from: Data(json.utf8))
    }()
}

private struct FeedLongPreviewCards: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if let item = FeedLongPreviewData.question { NeedsYouCard(item: item, busy: false, act: { _, _ in }, open: {}) }
            if let post = FeedLongPreviewData.answered { PostCard(post: post, showImage: { _ in }, open: {}) }
        }
        .environment(AppModel())
        .pageMargins().padding(.vertical, Space.l).readableWidth().background(Color.canvas)
    }
}

private struct FeedPreviewCards: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if let item = FeedPreviewData.needsYou { NeedsYouCard(item: item, busy: false, act: { _, _ in }, open: {}) }
            if let post = FeedPreviewData.post { PostCard(post: post, showImage: { _ in }, open: {}) }
        }
        .environment(AppModel())
        .pageMargins().padding(.vertical, Space.l).readableWidth().background(Color.canvas)
    }
}

private struct FeedChoicePreview: View {
    var body: some View {
        ScrollView {
            if let item = FeedPreviewData.needsYou {
                NeedsYouCard(item: item, needsChoice: true, busy: false, act: { _, _ in }, open: {}).pageMargins().padding(.vertical, Space.l)
            }
        }
        .background(Color.canvas)
    }
}

#Preview("Feed Wahl nötig, Light") { FeedChoicePreview() }
#Preview("Feed Wahl nötig, Dark") { FeedChoicePreview().preferredColorScheme(.dark) }
#Preview("Feed Wahl nötig, accessibility5") { FeedChoicePreview().dynamicTypeSize(.accessibility5) }

#Preview("Feed Karten, Light") { ScrollView { FeedPreviewCards() } }
#Preview("Feed Karten, Dark") { ScrollView { FeedPreviewCards() }.preferredColorScheme(.dark) }
#Preview("Feed Karten, accessibility5") { ScrollView { FeedPreviewCards() }.dynamicTypeSize(.accessibility5) }
#Preview("Feed, Light") { NavigationStack { FeedView() }.environment(AppModel()).environment(TaskMeta()) }
#Preview("Feed, Dark") { NavigationStack { FeedView() }.environment(AppModel()).environment(TaskMeta()).preferredColorScheme(.dark) }
#Preview("Feed, accessibility5") { NavigationStack { FeedView() }.environment(AppModel()).environment(TaskMeta()).dynamicTypeSize(.accessibility5) }

#Preview("Feed lange Antworten, Light") { ScrollView { FeedLongPreviewCards() } }
#Preview("Feed lange Antworten, Dark") { ScrollView { FeedLongPreviewCards() }.preferredColorScheme(.dark) }
#Preview("Feed lange Antworten, accessibility5") { ScrollView { FeedLongPreviewCards() }.dynamicTypeSize(.accessibility5) }
