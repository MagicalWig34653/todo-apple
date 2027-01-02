#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone tab "Projekte", rebuilt from the phone view of the web app (`ProjectsView.svelte` + `ProjectSections.svelte`,
/// card FB8F2DDA): favourites, own and shared project trees and teams in one module. iPad and Mac keep the sidebar list.
struct PhoneProjectsPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.projectActions) private var actions
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var closed: Set<String> = []
    @State private var closedProjects: Set<UUID> = []
    @State private var pendingDelete: PendingDelete?

    private var counts: [UUID: Int] { Dictionary(grouping: app.tasks.filter { !$0.isDone }, by: \.projectID).mapValues(\.count) }
    private var own: [ProjectNode] { app.tree.filter { $0.project.isOwner } }
    private var shared: [ProjectNode] { app.tree.filter { !$0.project.isOwner } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("view.projects")
                    .font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
                module
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32)
            .foregroundStyle(PWA.text)
            .font(PWA.font(15))
        }
        .background(PWADevice())
        // The bar keeps its title for VoiceOver and the back button of a project; the page shows the big one itself.
        .navigationTitle("view.projects")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) } }
        .refreshable { await app.reload() }
        .deleteConfirmation($pendingDelete)
        .task { await app.reloadTeams(); await app.refreshCommandSummary() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await app.refreshCommandSummary() } } }
    }

    private var module: some View {
        let counts = counts
        let marks = app.commandSummary?.attentionByProject ?? [:]
        return VStack(alignment: .leading, spacing: 4) {
            if app.attentionStale {
                Button { Task { await app.refreshCommandSummary() } } label: {
                    Label("attention.stale", systemImage: "arrow.clockwise").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                }
                .frame(minHeight: 44).padding(.horizontal, 12)
                .accessibilityIdentifier("attentionStale")
            }
            if !app.favoriteProjects.isEmpty {
                section("favorites", "favorites.title") {
                    ForEach(app.favoriteProjects) { row($0, depth: 0, children: false, counts: counts, marks: marks, favorite: true) }
                }
            }
            section("mine", "projects.mine", add: true) {
                if app.tree.isEmpty {
                    Text("projects.none").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).padding(12)
                }
                ForEach(flat(own)) { entry in row(entry.node.project, depth: entry.depth, children: entry.children, counts: counts, marks: marks) }
                if !own.isEmpty { RootDropZone() }
            }
            if !shared.isEmpty {
                section("shared", "projects.shared") {
                    ForEach(flat(shared)) { entry in row(entry.node.project, depth: entry.depth, children: entry.children, counts: counts, marks: marks) }
                }
            }
            if !app.teams.isEmpty {
                section("teams", "sidebar.teams") {
                    ForEach(app.teams) { team in
                        Button { app.selection = .teams } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "person.2").foregroundStyle(PWA.muted).accessibilityHidden(true)
                                Text(verbatim: team.name).font(PWA.font(15, .medium))
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9).frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(8)
        .pwaModule(radius: 16)
    }

    /// A heading with its fold key (and "+" for the own projects) above a well with the rows.
    @ViewBuilder private func section<Rows: View>(_ id: String, _ title: LocalizedStringKey, add: Bool = false, @ViewBuilder rows: () -> Rows) -> some View {
        let open = !closed.contains(id)
        HStack(spacing: 2) {
            PWALabel(text: Text(title))
            Spacer(minLength: 8)
            if add {
                Button { actions.addProject(nil) } label: { Image(systemName: "plus").font(.system(size: 14, weight: .medium)).frame(width: 44, height: 36) }
                    .accessibilityLabel(Text("project.add"))
            }
            Button { if open { closed.insert(id) } else { closed.remove(id) } } label: {
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).rotationEffect(.degrees(open ? 0 : -90))
                    .foregroundStyle(PWA.muted).frame(width: 44, height: 36)
            }
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(open ? "now.block.expanded" : "now.block.collapsed"))
        }
        .buttonStyle(.plain)
        .padding(.leading, 12).padding(.top, 8)
        if open {
            VStack(spacing: 0) { rows() }
                .padding(5)
                .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private struct Entry: Identifiable {
        let node: ProjectNode
        let depth: Int
        var id: UUID { node.id }
        var children: Bool { !(node.children ?? []).isEmpty }
    }

    private func flat(_ nodes: [ProjectNode], depth: Int = 0) -> [Entry] {
        nodes.flatMap { node in
            [Entry(node: node, depth: depth)] + (closedProjects.contains(node.id) ? [] : flat(node.children ?? [], depth: depth + 1))
        }
    }

    private func subtree(_ id: UUID) -> [UUID] { [id] + app.projects.filter { $0.parentID == id }.flatMap { subtree($0.id) } }

    private func row(_ p: Project, depth: Int, children: Bool, counts: [UUID: Int], marks: [UUID: AttentionMark], favorite: Bool = false) -> some View {
        let folded = closedProjects.contains(p.id)
        // A folded parent carries the marks of everything below it.
        let mark = AttentionMark.sum(folded && !favorite ? subtree(p.id) : [p.id], in: marks)
        let count = counts[p.id] ?? 0
        let unread = app.chatUnread?.unread(forProject: p.id) ?? 0
        let large = typeSize.isAccessibilitySize
        return HStack(spacing: 0) {
            if children {
                Button { if folded { closedProjects.remove(p.id) } else { closedProjects.insert(p.id) } } label: {
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).rotationEffect(.degrees(folded ? -90 : 0))
                        .foregroundStyle(app.projectColor(p.id)).frame(width: 30, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: p.name))
                .accessibilityValue(Text(folded ? "now.block.collapsed" : "now.block.expanded"))
                .accessibilityIdentifier("projects.fold")
            } else {
                Circle().fill(app.projectColor(p.id)).frame(width: 9, height: 9).frame(width: 30).accessibilityHidden(true)
            }
            NavigationLink(value: SidebarItem.project(p.id)) {
                let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
                layout {
                    Text(verbatim: p.name).font(PWA.font(15, .medium)).lineLimit(large ? nil : 1).multilineTextAlignment(.leading)
                    if !large { Spacer(minLength: 4) }
                    HStack(spacing: 6) {
                        PhoneMark(mark: mark)
                        if let n = ChatWording.newLabel(unread) {
                            Text(verbatim: n).font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.primaryText)
                                .padding(.horizontal, 9).padding(.vertical, 3).background(PWA.text, in: Capsule()).fixedSize()
                        }
                        if !p.isOwner, depth == 0, !large {
                            Label { Text(verbatim: p.ownerName ?? "") } icon: { Image(systemName: "person.2") }
                                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).lineLimit(1)
                        }
                        if count > 0 { Text(verbatim: AttentionMark.capped(count, max: 99)).font(PWA.mono(13)).foregroundStyle(PWA.text2).fixedSize() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, large ? 8 : 0)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: p.name))
                .accessibilityValue(Text(verbatim: spoken(count: count, mark: mark, unread: unread, project: p)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(favorite ? "projects.favorite" : "projects.row")
            Menu { menu(p) } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)).foregroundStyle(PWA.text2).frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text("project.more"))
            .accessibilityIdentifier("projects.menu.\(p.name)")
        }
        .padding(.leading, CGFloat(depth) * 24)
        .contextMenu { menu(p) }
        .draggable(BoardDrag(kind: .project, id: p.id))
        .modifier(ProjectDropTarget(project: p))
    }

    private func spoken(count: Int, mark: AttentionMark, unread: Int, project: Project) -> String {
        [count > 0 ? String(localized: "agenda.openCount \(count)") : nil, mark.count > 0 ? AttentionBadges.words(mark, total: false) : nil,
         ChatWording.newLabel(unread), project.isOwner ? nil : project.ownerName]
            .compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder private func menu(_ p: Project) -> some View {
        Button { Task { await app.toggleFavorite(p) } } label: {
            Label(p.isFavorite ? "project.unfavorite" : "project.favorite", systemImage: p.isFavorite ? "star.slash" : "star")
        }
        Button { actions.addProject(p.id) } label: { Label("project.addSub", systemImage: "plus") }
        Button { actions.share(p) } label: { Label("project.share", systemImage: "person.badge.plus") }
        Button(role: .destructive) { pendingDelete = .project(p) } label: { Label("project.delete", systemImage: "trash") }
    }
}

/// `AttentionMark.svelte`: what waits in a project, yellow; blocking questions have their own part with an octagon.
private struct PhoneMark: View {
    let mark: AttentionMark

    var body: some View {
        if mark.count > 0 {
            HStack(spacing: 3) {
                if mark.blocking > 0 { pill(["exclamationmark.octagon"], mark.blocking) }
                if mark.open > 0 {
                    let symbols = switch mark.openKind {
                    case .question: ["questionmark.bubble"]
                    case .review: ["checkmark.clipboard"]
                    case .mixed: ["questionmark.bubble", "checkmark.clipboard"]
                    }
                    pill(symbols, mark.open)
                }
                if mark.deploys > 0 { pill([WaitingDeploysSection.symbol], mark.deploys) }
            }
            .fixedSize()
        }
    }

    private func pill(_ symbols: [String], _ n: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(symbols, id: \.self) { Image(systemName: $0) }
            Text(verbatim: AttentionMark.capped(n, max: 9))
        }
        .font(PWA.mono(12)).foregroundStyle(PWA.signalInk)
        .padding(.horizontal, 6).frame(minHeight: 20)
        .background(PWA.signal, in: Capsule())
    }
}

/// The ground of the phone view: the device face, lit from above.
struct PWADevice: View {
    var body: some View {
        LinearGradient(colors: [PWA.deviceTop, PWA.deviceBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

/// Tab "Überblick" of a project on the iPhone (`CommandCenter.svelte` in its phone layout): the whole page scrolls, project
/// head included. Data, actions, sheets and alerts stay in `CommandCenterView`; this is only what is on screen.
struct PhoneOverview: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    @Bindable var cc: CommandCenterModel
    let projectID: UUID
    let head: AnyView
    @Binding var openedDeploy: WaitingDeploy?
    @Binding var showBrief: Bool

    private var summary: CommandSummary? { cc.data.map { app.shown($0.summary) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                head
                Text("pwa.cc.hint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).fixedSize(horizontal: false, vertical: true)
                controls
                sections
                if let summary { summaryLine(summary) }
                if cc.section == .overview { WaitingDeploysSection(items: app.waitingDeploys(under: projectID), opened: $openedDeploy) }
                content
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32)
            .foregroundStyle(PWA.text)
            .font(PWA.font(15))
        }
        .environment(\.pwaLook, true)
        .background(PWADevice())
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await cc.refresh(app) }
        .accessibilityIdentifier("cc.phone")
    }

    private var controls: some View {
        let key = PWAKey(height: 40, radius: 12, fontSize: 13.5, horizontalPadding: 14, fill: false)
        return FlowLayout(spacing: 10) {
            if cc.section == .overview {
                PWASegmented(options: [(CommandCenterModel.Mode.kanban.rawValue, "cc.mode.kanban"), (CommandCenterModel.Mode.list.rawValue, "cc.mode.list")],
                             chosen: cc.mode.rawValue, choose: { cc.mode = CommandCenterModel.Mode(rawValue: $0) ?? .kanban },
                             identifiers: ["kanban": "cc.mode.kanban", "list": "cc.mode.list"])
            }
            Button { Task { await cc.refresh(app) } } label: { Image(systemName: "arrow.clockwise").frame(width: 16) }
                .buttonStyle(key).accessibilityLabel(Text("cc.refresh")).accessibilityIdentifier("cc.refresh")
            Button { showBrief = true } label: { Text("pwa.cc.brief") }
                .buttonStyle(key).accessibilityIdentifier("cc.brief")
        }
    }

    private var sections: some View {
        var notes: [String: String] = [:]
        if let summary {
            if summary.openQuestions > 0 { notes["questions"] = String(summary.openQuestions) }
            if summary.pendingReviews > 0 { notes["reviews"] = String(summary.pendingReviews) }
        }
        return PWASegmented(
            options: [("overview", "pwa.cc.board"), ("questions", "pwa.cc.questions"), ("reviews", "pwa.cc.reviews"), ("updates", "pwa.cc.updates")],
            chosen: cc.section.rawValue, choose: { cc.section = CommandCenterModel.Section(rawValue: $0) ?? .overview },
            perRow: 2, stretch: true, notes: notes,
            identifiers: ["overview": "cc.section.board", "questions": "cc.section.questions", "reviews": "cc.section.reviews", "updates": "cc.section.updates"])
    }

    private func summaryLine(_ summary: CommandSummary) -> some View {
        FlowLayout(spacing: 14) {
            Text("pwa.cc.agents \(summary.activeAgents)")
            if let n = summary.pendingConfirmations, n > 0 { Text("pwa.cc.confirmations \(n)").foregroundStyle(Color.questionText) }
            if let n = summary.plansWaiting, n > 0 { Text("pwa.cc.plans \(n)").foregroundStyle(Color.questionText) }
            Text("pwa.cc.features \(summary.features)")
            Text("pwa.cc.backlog \(summary.backlog)")
            if let at = cc.data?.generatedAt { Text("pwa.cc.updated \(at.formatted(date: .numeric, time: .shortened))") }
        }
        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cc.summary")
    }

    @ViewBuilder private var content: some View {
        if cc.unsupported {
            empty("cc.unsupported", "cc.unsupportedHint")
        } else if cc.data == nil {
            if cc.loading { BoardSkeleton(width: 280) } else { empty("cc.loadFailed", nil) }
        } else {
            switch cc.section {
            case .overview: board
            case .questions: questions
            case .reviews: reviews
            case .updates: updates
            }
        }
    }

    private func empty(_ title: LocalizedStringKey, _ hint: LocalizedStringKey?) -> some View {
        VStack(spacing: 8) {
            Text(title).font(PWA.font(16, .semibold))
            if let hint { Text(hint).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted) }
        }
        .multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity).pwaModule()
        .accessibilityElement(children: .combine)
    }

    // MARK: Board

    @ViewBuilder private var board: some View {
        let filter = app.overviewFilters[projectID] ?? OverviewFilter()
        let hits = filter.isActive ? cc.hits(filter, app, meta) : nil
        OverviewFilterBar(cc: cc, projectID: projectID, count: filter.milestoneID != nil && cc.milestones == nil ? nil : hits?.count)
        if hits?.count == 0 {
            OverviewFilterEmpty(cc: cc, projectID: projectID, compact: false).frame(maxWidth: .infinity)
        } else if cc.mode == .kanban {
            // Lanes side by side like the web app; the page itself scrolls down.
            KanbanLanes(cc: cc, lanes: hits?.lanes ?? cc.lanes, showProject: true, embedded: true).padding(.horizontal, -16)
        } else {
            let items = hits?.items ?? cc.items
            if items.isEmpty { empty("cc.empty", "cc.emptyHint") } else {
                LazyVStack(alignment: .leading, spacing: 8) {
                    CommandRows(cc: cc, items: items, showProject: true)
                    if hits == nil, let total = cc.data?.total, total > items.count {
                        Text("cc.list.more \(total - items.count)").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                    }
                }
            }
        }
    }

    // MARK: Questions and reviews
    // Both use the app's existing cards; the decision stack (card 8D7100AF) replaces them when it is there.

    @ViewBuilder private var questions: some View {
        let open = cc.questions.filter { !app.isSettled($0.id) }
        if open.isEmpty { empty("cc.questions.empty", "cc.questions.emptyHint") }
        LazyVStack(spacing: 12) {
            ForEach(open) { q in
                QuestionAnswerView(prompt: q.prompt, options: q.options, asker: q.askerDisplay, blocking: q.blocking, askedAt: q.createdAt,
                    taskTitle: q.taskTitle, busy: cc.busy.contains(q.id), talkFocus: .question(q.id), draft: app.sentAnswers[q.id] ?? "") { answer in
                    Task { await cc.answer(questionID: q.id, with: answer, app) }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
            }
        }
    }

    @ViewBuilder private var reviews: some View {
        let waiting = cc.allCards.filter { $0.pendingReview != nil }
        if waiting.isEmpty { empty("pwa.cc.noReviews", nil) }
        LazyVStack(spacing: 12) {
            ForEach(waiting) { CommandCardView(cc: cc, card: $0, showProject: true) }
        }
    }

    // MARK: Updates

    @ViewBuilder private var updates: some View {
        if cc.updates.isEmpty && cc.builds.isEmpty { empty("cc.updates.empty", "cc.updates.emptyHint") }
        if !cc.builds.isEmpty {
            PWALabel(text: Text("cc.builds.title"))
            ForEach(cc.builds) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: [group.label ?? group.buildID, group.platform, CommandFormat.relative(group.createdAt)].compactMap { $0 }.joined(separator: " · "))
                        .font(PWA.font(13, .semibold, relativeTo: .footnote))
                    BuildStrip(builds: group.items, total: group.items.count)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
            }
        }
        if !cc.updates.isEmpty {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(cc.updates.enumerated()), id: \.element.id) { index, update in
                    if index > 0 { PWA.line.frame(height: 1) }
                    Button { open(update) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            (CommandFormat.updateKind(update.kind) + Text(verbatim: [update.actorName, CommandFormat.relative(update.createdAt)].compactMap { $0 }.map { " · " + $0 }.joined()))
                                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                            Text(verbatim: update.taskTitle).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                            Text(verbatim: update.projectName).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                            if let text = update.text, !text.isEmpty { MarkdownText(text).font(PWA.font(14, relativeTo: .subheadline)).lineLimit(4) }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PWA.line, lineWidth: 1))
        }
    }

    private func open(_ update: CommandUpdate) {
        let known = app.tasks.first { $0.id == update.taskID }
        app.path = [known ?? TodoTask(id: update.taskID, projectID: update.projectID, title: update.taskTitle)]
    }
}

/// Head of a project on the iPhone: name with its menu and the switch "Board · Liste · Chat · Überblick" of the web app.
struct PhoneProjectHead<Name: View, Menu: View>: View {
    let chosen: String
    let choose: (String) -> Void
    let management: Bool
    let hasDeploy: Bool
    let unread: Int
    @ViewBuilder let name: () -> Name
    @ViewBuilder let menu: () -> Menu

    var body: some View {
        var options: [(id: String, title: LocalizedStringKey)] = [("board", "display.board"), ("list", "display.list"), ("chat", "chat.tab")]
        if management { options.append(("overview", "project.tab.overview")) }
        if hasDeploy { options.append(("deploy", "project.tab.deploy")) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                name()
                SwiftUI.Menu { menu() } label: {
                    Image(systemName: "ellipsis").font(.system(size: 18, weight: .bold)).foregroundStyle(PWA.text).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text("project.menu"))
                .accessibilityIdentifier("project.menu")
            }
            PWASegmented(options: options, chosen: chosen, choose: choose, stretch: true,
                         notes: ChatWording.newLabel(unread).map { ["chat": $0] } ?? [:],
                         identifiers: ["board": "project.tab.board", "list": "project.tab.list", "chat": "project.tab.chat",
                                       "overview": "project.agents", "deploy": "project.tab.deploy"])
        }
    }
}
#endif
