import SwiftUI
import TodoCore
#if os(macOS)
import AppKit
#endif

/// Shared metrics so tile rows and project rows have the same height and icon column (scaled with Dynamic Type at the use site).
enum SidebarMetrics {
    static let rowMinHeight: CGFloat = 32
    static let iconColumn: CGFloat = 26
    static let avatar: CGFloat = 28
    static let popoverMinWidth: CGFloat = 240
    static let columnMin: CGFloat = 240, columnIdeal: CGFloat = 280, columnMax: CGFloat = 360
}

/// Sidebar (iPad/Mac) and the project list of the iPhone "Projekte" tab. The sidebar follows the iPhone tabs
/// (navigation variant A): Für dich and Steuerzentrale, Suche, Planen (Heute, Anstehend, Eingang, Etiketten), then
/// favorites, the project tree and teams. Account, teams, agents and activity sit in the avatar menu.
struct SidebarList: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.projectActions) private var actions
    @Environment(\.scenePhase) private var scenePhase
    let linking: Bool
    /// iPhone "Projekte" tab: favorites, project tree and teams only (the other entries are tabs there).
    var projectsOnly = false
    @State private var projectsExpanded = true
    @State private var favoritesExpanded = true
    @State private var teamsExpanded = true
    @State private var openProjects: Set<UUID> = []
    @ScaledMetric(relativeTo: .body) private var rowMinHeight = SidebarMetrics.rowMinHeight

    private var openCounts: [UUID: Int] {
        Dictionary(grouping: model.tasks.filter { !$0.isDone }, by: \.projectID).mapValues(\.count)
    }
    private var favoriteProjects: [Project] { model.favoriteProjects }

    @State private var macPhoneInfo = false
    @State private var pendingDelete: PendingDelete?

    var body: some View {
        @Bindable var model = model
        let counts = openCounts
        List(selection: $model.selection) {
            if !projectsOnly {
                // Lage-Ampel; hidden without a report. Clear row background: the bar draws its own card surface.
                Section { SystemStatusBar().listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: Space.xs, leading: Space.s, bottom: Space.xs, trailing: Space.s)) }
                Section {
                    Button { actions.addTask() } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Color.brandText)
                            Text("task.add").font(.body.weight(.semibold)).foregroundStyle(Color.brandText)
                            Spacer()
                        }
                        .frame(minHeight: rowMinHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sidebar.create")
                    .listRowBackground(Color.clear)
                    #if os(iOS)
                    // Card 18ADA170: always there; what is missing (right, limit, Mac) stands right below it.
                    PhoneEntryButton(look: .row).listRowBackground(Color.clear)
                    #else
                    // The call screen is iOS-only for now: the entry stays visible on the Mac and says so (card 18ADA170).
                    Button { macPhoneInfo = true } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "phone.fill").foregroundStyle(Color.brandText)
                            Text("phone.button").font(.body.weight(.semibold))
                            Spacer()
                        }
                        .frame(minHeight: rowMinHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("phone.entry")
                    .listRowBackground(Color.clear)
                    Text("phone.mac.note").font(.caption).foregroundStyle(Color.textSecondary).lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("phone.entry.note")
                        .listRowBackground(Color.clear)
                    .alert("phone.mac.title", isPresented: $macPhoneInfo) { Button("phone.entry.close", role: .cancel) {} } message: { Text("phone.mac.text") }
                    #endif
                }
                // The four areas of the PWA; Jetzt, Überblick, Aktivität and Brain are "Weitere Ansichten" in Für dich.
                Section {
                    feedRow
                    row(.tasks, "view.plan", "checklist", .tileGreen, count: model.today.count + meta.overdue.count, id: "sidebar.tasks")
                    row(.projects, "view.projects", "folder.fill", .tileOrange, id: "sidebar.projects")
                    row(.search, "view.search", "magnifyingglass", .tileGray, id: "sidebar.search")
                    #if os(macOS)
                    row(.runner, "thismac.title", "cpu", .brand, id: "sidebar.thismac")
                    #endif
                }
            }
            if !favoriteProjects.isEmpty {
                Section(isExpanded: $favoritesExpanded) {
                    ForEach(favoriteProjects) { p in
                        projectLabel(p, count: counts[p.id] ?? 0, mark: model.commandSummary?.attentionByProject[p.id] ?? AttentionMark())
                            .contentShape(Rectangle())
                            .onTapGesture { model.selectedProjectID = p.id }
                            .accessibilityAddTraits(.isButton)
                            .listRowBackground(model.selectedProjectID == p.id ? Color.brand.opacity(0.12) : Color.clear)
                            .contextMenu { projectMenu(p) }
                    }
                } header: { Text("favorites.title") }
            }
            // In the iPhone tab the own projects are the content: a collapsible section only hid them there (card
            // 3694F5FE: any tap on the heading closed it, and the chevron beside the plus did not open it again).
            if projectsOnly {
                Section { projectRows(counts) } header: { projectsHeader }
            } else {
                Section(isExpanded: $projectsExpanded) { projectRows(counts) } header: { projectsHeader }
            }
            if !model.teams.isEmpty {
                Section(isExpanded: $teamsExpanded) {
                    ForEach(model.teams) { team in
                        Button { model.selection = .teams } label: {
                            Label { Text(verbatim: team.name) } icon: { Image(systemName: "person.2.fill").foregroundStyle(Color.priority(1)) }
                        }
                        .buttonStyle(.plain)
                    }
                } header: { Text("sidebar.teams") }
            }
        }
        .listStyle(.sidebar)
        .deleteConfirmation($pendingDelete)
        #if os(iOS)
        // The iPad draws its focus ring around a row in the list's tint: grey, because red is for blocking only.
        .tint(linking ? Color.brand : Color.gray)
        #endif
        .scrollContentBackground(.hidden)
        .background(Color.canvasRaised)
        .safeAreaInset(edge: .top, spacing: 0) { if !projectsOnly { SidebarTitleBar() } }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !projectsOnly { AccountFooter() } }
        .task { if !projectsOnly { await model.systemStatus.poll(model) } }
        .task { await model.reloadTeams(); await model.refreshCommandSummary() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.refreshCommandSummary() } } }
    }

    @ViewBuilder private func projectRows(_ counts: [UUID: Int]) -> some View {
        if model.attentionStale {
            Button { Task { await model.refreshCommandSummary() } } label: {
                Label("attention.stale", systemImage: "arrow.clockwise").font(.footnote).foregroundStyle(Color.textSecondary)
            }
            .accessibilityIdentifier("attentionStale")
        }
        let marks = model.commandSummary?.attentionByProject ?? [:]
        ForEach(model.tree) { node in projectNode(node, counts, marks) }
        .onDrop(of: [.json], isTargeted: nil) { _ in false }
        if !model.tree.isEmpty {
            RootDropZone()
        }
        if model.tree.isEmpty {
            Text("projects.none").font(.subheadline).foregroundStyle(Color.textSecondary)
        }
    }

    /// One project with its sub-projects. Own recursion instead of `OutlineGroup`, which does not tell whether a row is
    /// open: a closed parent carries the marks of everything below it.
    private func projectNode(_ node: ProjectNode, _ counts: [UUID: Int], _ marks: [UUID: AttentionMark]) -> AnyView {
        let open = openProjects.contains(node.id)
        let mark = AttentionMark.sum(open ? [node.id] : subtree(node), in: marks)
        let row = link(.project(node.id)) { projectLabel(node.project, count: counts[node.id] ?? 0, mark: mark) }
            .contextMenu { projectMenu(node.project) }
            .draggable(BoardDrag(kind: .project, id: node.id))
            .modifier(ProjectDropTarget(project: node.project))
        guard let children = node.children, !children.isEmpty else { return AnyView(row) }
        let expanded = Binding(get: { openProjects.contains(node.id) },
                               set: { if $0 { openProjects.insert(node.id) } else { openProjects.remove(node.id) } })
        return AnyView(DisclosureGroup(isExpanded: expanded) {
            ForEach(children) { projectNode($0, counts, marks) }
        } label: { row })
    }

    private func subtree(_ node: ProjectNode) -> [UUID] { [node.id] + (node.children ?? []).flatMap(subtree) }

    private var feedRow: some View {
        let mark = model.attentionMark
        let count = mark.count
        return link(.feed) {
            HStack(spacing: Space.m) {
                IconTile(symbol: "sparkles", tint: .tileBlue, size: SidebarMetrics.iconColumn)
                Text("view.feed").font(.body.weight(.medium))
                Spacer(minLength: Space.xs)
                if count > 0 { AttentionBadges(mark: mark, total: true) }
            }
            .frame(minHeight: rowMinHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("view.feed"))
            .accessibilityIdentifier("sidebar.forYou")
            .accessibilityValue(Text(verbatim: count > 0 ? AttentionBadges.words(mark, total: true) : ""))
            .help(count > 0 ? AttentionBadges.words(mark, total: true) : "")
        }
    }

    private var projectsHeader: some View {
        HStack {
            Text("projects.mine")
            Spacer()
            Button { actions.addProject(nil) } label: { Image(systemName: "plus").tapTarget() }
                .buttonStyle(.plain).foregroundStyle(Color.textSecondary)
                .accessibilityLabel(Text("project.add"))
        }
    }

    private func projectLabel(_ p: Project, count: Int, mark: AttentionMark) -> some View {
        ProjectRowLabel(name: p.name, color: model.projectColor(p.id), count: count, mark: mark, unread: model.chatUnread?.unread(forProject: p.id) ?? 0)
    }

    @ViewBuilder private func projectMenu(_ p: Project) -> some View {
        Button { Task { await model.toggleFavorite(p) } } label: {
            Label(p.isFavorite ? "project.unfavorite" : "project.favorite", systemImage: p.isFavorite ? "star.slash" : "star")
        }
        Button { actions.addProject(p.id) } label: { Label("project.addSub", systemImage: "plus") }
        Button { actions.share(p) } label: { Label("project.share", systemImage: "person.badge.plus") }
        Button(role: .destructive) { pendingDelete = .project(p) } label: { Label("project.delete", systemImage: "trash") }
    }

    /// Sidebar rows select through the list; on iPhone (Browse tab) they push through NavigationLink.
    @ViewBuilder private func link<Content: View>(_ item: SidebarItem, @ViewBuilder _ content: () -> Content) -> some View {
        if linking { NavigationLink(value: item) { content() } } else { content().sidebarSelection(model.selection == item).tag(item) }
    }

    private func row(_ item: SidebarItem, _ title: LocalizedStringKey, _ symbol: String, _ tint: Color, count: Int = 0, badgeTint: Color = Color.textSecondary, id: String = "") -> some View {
        link(item) {
            HStack(spacing: Space.m) {
                IconTile(symbol: symbol, tint: tint, size: SidebarMetrics.iconColumn)
                Text(title).font(.body.weight(.medium))
                Spacer(minLength: Space.xs)
                if count > 0 { CountBadge(count: count, tint: badgeTint) }
            }
            .frame(minHeight: rowMinHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(verbatim: count > 0 ? String(localized: "agenda.openCount \(count)") : ""))
            .accessibilityIdentifier(id)
        }
    }
}

/// Top of the sidebar like the PWA: app name and the notification bell (pending team invitations). The sidebar toggle
/// comes from the split view.
struct SidebarTitleBar: View {
    @Environment(AppModel.self) private var model
    @State private var showNotifications = false

    var body: some View {
        HStack(spacing: Space.s) {
            Text("app.title").font(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
            Button { showNotifications = true } label: {
                Image(systemName: model.teamInvitations.isEmpty ? "bell" : "bell.badge").symbolRenderingMode(.multicolor).tapTarget()
            }
            .buttonStyle(.plain).foregroundStyle(Color.textSecondary)
            .accessibilityLabel(Text("notifications.title"))
            .accessibilityValue(Text(verbatim: model.teamInvitations.isEmpty ? "" : String(localized: "notifications.invitations \(model.teamInvitations.count)")))
            .popover(isPresented: $showNotifications) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("notifications.title").font(.headline)
                    if model.teamInvitations.isEmpty {
                        Text("notifications.empty").font(.subheadline).foregroundStyle(Color.textSecondary)
                    } else {
                        Button { showNotifications = false; model.selection = .teams } label: {
                            Label { Text("notifications.invitations \(model.teamInvitations.count)") } icon: { Image(systemName: "person.2.badge.plus") }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Space.l).frame(minWidth: SidebarMetrics.popoverMinWidth, alignment: .leading)
                .presentationCompactAdaptation(.popover)
            }
        }
        .padding(.horizontal, Space.page).padding(.vertical, Space.xs)
        .background(Color.canvasRaised)
    }
}

/// Bottom of the sidebar like the PWA: the account (avatar, name) with its menu: Einstellungen, Teams, Agenten & Runner, Hilfe.
struct AccountFooter: View {
    @Environment(AppModel.self) private var model
    @State private var showHelp = false
    @ScaledMetric(relativeTo: .body) private var avatarSide = SidebarMetrics.avatar

    private var initials: String {
        let parts = (model.user?.displayName ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var body: some View {
        HStack(spacing: Space.s) {
            Menu {
                AccountMenuItems(showHelp: $showHelp)
            } label: {
                HStack(spacing: Space.s) {
                    Text(verbatim: initials).font(.caption.weight(.bold)).foregroundStyle(Color.onBrand)
                        .frame(width: avatarSide, height: avatarSide).background(Color.brand, in: Circle())
                    Text(verbatim: model.user?.displayName ?? "").font(.body.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: Space.xs)
                    Image(systemName: "chevron.up").font(.caption2.weight(.bold)).foregroundStyle(Color.textSecondary)
                }
                .tapTarget()
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel(Text("account.menu"))
            .accessibilityIdentifier("accountMenu")
        }
        .padding(.horizontal, Space.page).padding(.vertical, Space.xs)
        .background(Color.canvasRaised)
        .sheet(isPresented: $showHelp) { HelpView() }
    }
}

/// Entries of the avatar menu (sidebar header and the iPhone tab roots): everything about the account and the
/// workspace that is not a daily destination.
struct AccountMenuItems: View {
    @Environment(AppModel.self) private var model
    @Binding var showHelp: Bool

    var body: some View {
        Text(verbatim: model.user?.displayName ?? "")
        Button { model.selection = .account } label: { Label("view.account", systemImage: "gearshape") }
        Button { model.selection = .teams } label: {
            Label(model.teamInvitations.isEmpty ? String(localized: "view.teams") : String(localized: "notifications.invitations \(model.teamInvitations.count)"),
                  systemImage: model.teamInvitations.isEmpty ? "person.2" : "person.2.badge.plus")
        }
        Button { model.selection = .runner } label: { AgentsView.label }
        Button { showHelp = true } label: { Label("help.title", systemImage: "questionmark.circle") }
        Divider()
        Button("logout", role: .destructive) { Task { await model.requestLogout() } }
    }
}

/// iPhone: round avatar in the toolbar of each tab root; opens the account menu. A dot marks team invitations.
struct AccountMenuButton: View {
    @Environment(AppModel.self) private var model
    @State private var showHelp = false
    @ScaledMetric(relativeTo: .body) private var avatarSide = SidebarMetrics.avatar

    private var initials: String {
        let parts = (model.user?.displayName ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var body: some View {
        Menu {
            AccountMenuItems(showHelp: $showHelp)
        } label: {
            Text(verbatim: initials).font(.caption.weight(.bold)).foregroundStyle(Color.onBrand)
                .frame(width: avatarSide, height: avatarSide).background(Color.brand, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if !model.teamInvitations.isEmpty {
                        Circle().fill(Color.statusAlarm).frame(width: Space.s, height: Space.s).accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel(Text("account.menu"))
        .accessibilityValue(Text(verbatim: model.teamInvitations.isEmpty ? "" : String(localized: "notifications.invitations \(model.teamInvitations.count)")))
        .accessibilityIdentifier("accountMenu")
        .sheet(isPresented: $showHelp) { HelpView() }
    }
}

extension View {
    /// Adds the avatar menu to the navigation bar (iPhone tab roots).
    func accountMenu() -> some View {
        #if os(iOS)
        modifier(RootBar())
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Bar of an iPhone tab root: "+" and avatar, top right (like the PWA). The "+" opens the quick-add sheet with the context
/// the screen below reported (`QuickAddContext`: project, date).
private struct RootBar: ViewModifier {
    @State private var box = QuickAddContextBox()
    @State private var show = false

    func body(content: Content) -> some View {
        content
            .environment(\.quickAddBox, box)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    AssistantButton()
                    Button { Haptics.tap(); show = true } label: { Label("task.add", systemImage: "plus") }
                        .accessibilityIdentifier("quickAddButton")
                    AccountMenuButton()
                }
            }
            .sheet(isPresented: $show) { QuickAddSheet(projectID: box.context?.projectID, dueDate: box.context?.dueDate) }
            #if DEBUG
            .task { if DebugLaunch.openQuickAdd { try? await Task.sleep(for: .seconds(4)); show = true } }
            #endif
    }
}
#endif

/// iPhone "Projekte" tab: favorites, project tree and teams, without the entries that are tabs of their own.
struct ProjectsHome: View {
    var body: some View {
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            PhoneProjectsPage()
        } else {
            list
        }
        #else
        list
        #endif
    }

    private var list: some View {
        SidebarList(linking: true, projectsOnly: true)
            .navigationTitle("view.projects")
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                Section("help.tips") {
                    Label("help.tip.quickAdd", systemImage: "plus.circle")
                    Label("help.tip.board", systemImage: "rectangle.split.3x1")
                    Label("help.tip.offline", systemImage: "icloud.slash")
                }
                Section("help.about") {
                    LabeledContent("login.server") { Text(verbatim: model.serverURL).font(.footnote).textSelection(.enabled) }
                    LabeledContent("help.version") { Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") }
                }
            }
            .navigationTitle("help.title")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("ok") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 480, minHeight: 380, idealHeight: 480)
        #endif
    }
}

/// The screen for a sidebar / browse destination.
struct SidebarScreen: View {
    let item: SidebarItem?

    var body: some View {
        switch item {
        case .feed, nil: FeedView()
        case .projects: ProjectsHome().quickAdd()
        case .tasks, .today, .upcoming, .inbox, .calendar: PlanView()
        case .search: SearchView().quickAdd()
        case .teams: TeamsView()
        case .labels: LabelsView()
        case .label(let id): LabelTasksView(labelID: id)
        case .account: AccountView()
        case .runner: AgentsView()
        case .activity: ActivityView()
        case .brain: BrainView()
        case .commandCenter: CommandCenterView(projectID: nil)
        case .now: OverviewNowView()
        case .projectCommandCenter(let id): projectOverview(id).id(id)
        case .project(let id): ProjectView(projectID: id).id(id)
        }
    }

    /// iPhone: the overview of a project is a tab of its page, so links lead there.
    @ViewBuilder private func projectOverview(_ id: UUID) -> some View {
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            ProjectView(projectID: id, initialTab: .overview)
        } else {
            CommandCenterView(projectID: id)
        }
        #else
        CommandCenterView(projectID: id)
        #endif
    }
}

/// The selected row of the iPad and Mac sidebar has its own neutral ground instead of the accent colour (red here): on
/// accent red a red blocking mark was the weaker one and "Für dich" looked blocked all the time (card 652BCAD4).
private extension View {
    func sidebarSelection(_ selected: Bool) -> some View {
        foregroundStyle(Color.primary)
            .environment(\.backgroundProminence, .standard)
        #if os(macOS)
            .background(NoSystemHighlight())
        #endif
            .listRowBackground(RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                .fill(selected ? Color.sidebarSelected : Color.clear)
                .padding(.horizontal, Space.s))
    }
}

#if os(macOS)
/// SwiftUI has no way to recolour the sidebar selection on the Mac, so the table stops drawing its own.
private struct NoSystemHighlight: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.apply() }

    final class Probe: NSView {
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
        func apply() {
            DispatchQueue.main.async { [weak self] in
                var view = self?.superview
                while let v = view, !(v is NSTableView) { view = v.superview }
                (view as? NSTableView)?.selectionHighlightStyle = .none
            }
        }
    }
}
#endif

// MARK: Filter und Etiketten

struct LabelsView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @State private var renaming: TaskLabel?
    @State private var deleting: TaskLabel?

    var body: some View {
        List {
            Section {
                ForEach(meta.allLabels) { l in
                    Button { model.selection = .label(l.id) } label: {
                        HStack {
                            Label { Text(verbatim: l.name) } icon: { Image(systemName: "tag").foregroundStyle(Color.project(l.id)) }
                            Spacer()
                            Text(verbatim: String(meta.taskCount(for: l))).font(.caption).foregroundStyle(Color.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).taskRowInsets()
                    .labelRowActions(l, rename: { renaming = l }, delete: { deleting = l })
                }
            } header: { SectionHeaderLabel(title: "task.labels") }
        }
        .taskListStyle()
        .overlay { if meta.allLabels.isEmpty { EmptyState(symbol: "tag", title: "labels.empty", message: "labels.emptyHint", tint: .tileTeal) } }
        .navigationTitle("view.labels")
        .sheet(item: $renaming) { LabelRenameSheet(label: $0) }
        // An alert, not a confirmation dialog: on iPhone the dialog came up as a popover without a cancel button.
        .alert(
            Text("label.delete.title \(deleting?.name ?? "")"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting
        ) { l in
            Button("label.delete.cancel", role: .cancel) {}
            Button("label.delete.confirm", role: .destructive) { Task { await model.deleteLabel(l) } }
        } message: { l in
            Text("label.delete.message \(meta.taskCount(for: l))")
        }
    }
}

struct LabelTasksView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    let labelID: UUID
    @State private var hits: [TodoTask] = []

    private var label: TaskLabel? { meta.allLabels.first { $0.id == labelID } }

    var body: some View {
        List { ForEach(hits) { TaskRow(task: $0).taskRowInsets() } }
            .taskListStyle()
            .overlay { if hits.isEmpty { EmptyState(symbol: "tag", title: "labels.noTasks") } }
            .navigationTitle(label?.name ?? "")
            .task(id: model.tasks.count) {
                guard let client = model.client else { return }
                hits = ((try? await client.search(nil, labelID: labelID, limit: 100).items) ?? []).compactMap(\.task)
            }
            .quickAdd()
    }
}

// MARK: Konto, Agenten/Runner

/// Settings hub (avatar menu "Einstellungen"): account, appearance, notifications, passkeys, sessions, connections, runner.
struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var hub = SettingsHubModel()

    var body: some View {
        List {
            Section {
                LabeledContent("account.name") { Text(verbatim: model.user?.displayName ?? "") }
                if let u = model.user?.username { LabeledContent("account.username") { Text(verbatim: u) } }
                LabeledContent("login.server") { Text(verbatim: model.serverURL).textSelection(.enabled) }
            } header: { Text("settings.account") }
            SettingsHubSections(model: hub)
            Section {
                Button("logout", role: .destructive) { Task { await model.requestLogout() } }
            }
        }
        .navigationTitle("view.account")
        .modifier(ProjectGroupsSheets(model: hub))
        .task { await hub.load(model) }
        .refreshable { await hub.load(model) }
    }
}

/// Drop target on a sidebar project row: upper quarter = before, lower quarter = after, middle = into (child).
struct ProjectDropTarget: ViewModifier {
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var zone: ProjectDropZone?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) { if zone == .before { line } }
            .overlay(alignment: .bottom) { if zone == .after { line } }
            .background(zone == .into ? Color.brand.opacity(0.15) : Color.clear)
            .dropDestination(for: BoardDrag.self) { items, location in
                guard let drag = items.first else { return false }
                switch drag.kind {
                case .project:
                    let z = Self.zone(at: location.y)
                    Task { await model.dropProject(drag.id, on: project, zone: z) }
                    return true
                case .task:
                    // A task dropped on a project moves into it (same mutation as "move" in the detail view).
                    guard let task = model.tasks.first(where: { $0.id == drag.id }) else { return false }
                    Haptics.success()
                    Task { await model.moveTask(task, toProject: project.id) }
                    return true
                default: return false
                }
            } isTargeted: { targeted in if !targeted { zone = nil } else if zone == nil { zone = .into } }
    }

    private var line: some View { Rectangle().fill(Color.brand).frame(height: 2) }

    static func zone(at y: CGFloat) -> ProjectDropZone { y < 10 ? .before : (y > 26 ? .after : .into) }
}

/// Dropping here makes a project a top-level project at the end.
struct RootDropZone: View {
    @Environment(AppModel.self) private var model
    @State private var targeted = false
    @ScaledMetric(relativeTo: .caption) private var minHeight = TapTarget.minimum
    var body: some View {
        Text("projects.dropRoot").font(.caption).foregroundStyle(Color.textSecondary)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(targeted ? Color.brand.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: Radius.s))
            .dropDestination(for: BoardDrag.self) { items, _ in
                guard let drag = items.first, drag.kind == .project else { return false }
                Task { await model.moveProject(drag.id, toParent: nil, at: nil) }
                return true
            } isTargeted: { targeted = $0 }
    }
}

/// Sidebar project row; selected or not it looks the same, only the ground differs.
struct ProjectRowLabel: View {
    let name: String
    let color: Color
    let count: Int
    var mark = AttentionMark()
    /// "n neu" of the project chat (card 10a).
    var unread = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var rowMinHeight = SidebarMetrics.rowMinHeight
    @ScaledMetric(relativeTo: .body) private var iconColumn = SidebarMetrics.iconColumn

    var body: some View {
        HStack(spacing: Space.m) {
            Text(verbatim: "#").font(.system(.headline, design: .rounded)).foregroundStyle(color).frame(width: iconColumn)
            if mark.count > 0 || unread > 0 {
                // Narrow sidebar (iPad, Mac) or large text: the mark moves below, it never shortens the name.
                // There the name takes as many lines as it needs.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.m) {
                        Text(verbatim: name).lineLimit(1).fixedSize()
                        Spacer(minLength: Space.xs)
                        trailing
                    }
                    VStack(alignment: .leading, spacing: Space.xs / 2) {
                        Text(verbatim: name).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Space.s) { trailing }
                    }
                    .padding(.vertical, Space.xs / 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(verbatim: name).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Spacer(minLength: Space.xs)
                trailing
            }
        }
        .frame(minHeight: rowMinHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: spoken))
        .help(mark.count > 0 ? AttentionBadges.words(mark, total: false) : "")
    }

    @ViewBuilder private var trailing: some View {
        if let n = ChatWording.newLabel(unread) { NewPill(text: n) }
        if mark.count > 0 { AttentionBadges(mark: mark) }
        if count > 0 {
            HStack(spacing: 2) {
                // Always with its own symbol, as in the PWA: a bare number reads like a mark.
                Image(systemName: "checklist").accessibilityHidden(true)
                Text(verbatim: String(count)).monospacedDigit()
            }
            .font(.caption).foregroundStyle(Color.textSecondary)
            .fixedSize()
        }
    }

    private var spoken: String {
        [count > 0 ? String(localized: "agenda.openCount \(count)") : nil, mark.count > 0 ? AttentionBadges.words(mark, total: false) : nil, ChatWording.newLabel(unread)]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

// MARK: Previews

#if DEBUG
private struct SidebarPreviewHost<Content: View>: View {
    @State private var model = AppModel()
    @State private var meta = TaskMeta()
    @ViewBuilder var content: () -> Content
    var body: some View { content().environment(model).environment(meta) }
}

#Preview("Sidebar light") { SidebarPreviewHost { NavigationStack { SidebarList(linking: true) } }.preferredColorScheme(.light) }
#Preview("Sidebar dark") { SidebarPreviewHost { NavigationStack { SidebarList(linking: true) } }.preferredColorScheme(.dark) }
#Preview("Sidebar accessibility5") { SidebarPreviewHost { NavigationStack { SidebarList(linking: true) } }.dynamicTypeSize(.accessibility5) }

#Preview("Sidebar title light") { SidebarPreviewHost { SidebarTitleBar() }.preferredColorScheme(.light) }
#Preview("Account footer light") { SidebarPreviewHost { AccountFooter() }.preferredColorScheme(.light) }
#Preview("Sidebar title dark") { SidebarPreviewHost { SidebarTitleBar() }.preferredColorScheme(.dark) }
#Preview("Account footer dark") { SidebarPreviewHost { AccountFooter() }.preferredColorScheme(.dark) }
#Preview("Sidebar title accessibility5") { SidebarPreviewHost { SidebarTitleBar() }.dynamicTypeSize(.accessibility5) }
#Preview("Account footer accessibility5") { SidebarPreviewHost { AccountFooter() }.dynamicTypeSize(.accessibility5) }

#Preview("Help light") { SidebarPreviewHost { HelpView() }.preferredColorScheme(.light) }
#Preview("Help dark") { SidebarPreviewHost { HelpView() }.preferredColorScheme(.dark) }
#Preview("Help accessibility5") { SidebarPreviewHost { HelpView() }.dynamicTypeSize(.accessibility5) }

#Preview("Project row light") { List { ProjectRowLabel(name: "Website-Relaunch", color: .brand, count: 4, mark: AttentionMark(count: 3, blocking: 1)) }.preferredColorScheme(.light) }
#Preview("Project row dark") { List { ProjectRowLabel(name: "Website-Relaunch", color: .brand, count: 4) }.preferredColorScheme(.dark) }
#Preview("Project row accessibility5") { List { ProjectRowLabel(name: "Datenschutzgrundverordnung", color: .brand, count: 12) }.dynamicTypeSize(.accessibility5) }
// Screen previews (card A6B0D5E3): every screen reachable from the sidebar, light / dark / accessibility5.
@MainActor private func sidebarScreen<V: View>(_ screen: V) -> some View { SidebarPreviewHost { NavigationStack { screen } } }
#Preview("Projekte light") { sidebarScreen(ProjectsHome()).preferredColorScheme(.light) }
#Preview("Projekte dark") { sidebarScreen(ProjectsHome()).preferredColorScheme(.dark) }
#Preview("Projekte accessibility5") { sidebarScreen(ProjectsHome()).dynamicTypeSize(.accessibility5) }
#Preview("Projekte klein", traits: .fixedLayout(width: 320, height: 568)) { sidebarScreen(ProjectsHome()) }
#Preview("Etiketten light") { sidebarScreen(LabelsView()).preferredColorScheme(.light) }
#Preview("Etiketten dark") { sidebarScreen(LabelsView()).preferredColorScheme(.dark) }
#Preview("Etiketten accessibility5") { sidebarScreen(LabelsView()).dynamicTypeSize(.accessibility5) }
#Preview("Etikett-Aufgaben light") { sidebarScreen(LabelTasksView(labelID: UUID())).preferredColorScheme(.light) }
#Preview("Etikett-Aufgaben dark") { sidebarScreen(LabelTasksView(labelID: UUID())).preferredColorScheme(.dark) }
#Preview("Etikett-Aufgaben accessibility5") { sidebarScreen(LabelTasksView(labelID: UUID())).dynamicTypeSize(.accessibility5) }
#Preview("Konto light") { sidebarScreen(AccountView()).preferredColorScheme(.light) }
#Preview("Konto dark") { sidebarScreen(AccountView()).preferredColorScheme(.dark) }
#Preview("Konto accessibility5") { sidebarScreen(AccountView()).dynamicTypeSize(.accessibility5) }
#endif
