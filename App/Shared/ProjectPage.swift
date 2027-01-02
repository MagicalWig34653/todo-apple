import SwiftUI
import TodoCore

/// Project page: breadcrumb toolbar, large editable title, inline description, then list or board.
struct ProjectView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.projectActions) private var actions
    @Environment(\.horizontalSizeClass) private var sizeClass
    let projectID: UUID
    @State private var board: BoardModel
    @State private var showOptions = false
    /// iPhone: an open chat conversation uses the whole screen (card 10a, §10.3), so the project head and the tabs step aside.
    @State private var chatFull = false
    @State private var tab: ProjectTab = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TODO_DEBUG_PROJECT_TAB"] == "chat" { return .chat }
        #endif
        return .tasks
    }()
    @State private var showGroups = false
    @State private var showDeploy = false
    @State private var pendingDelete: PendingDelete?
    /// The plan the deploy sheet opens on (from a notification); nil = the target list.
    @State private var deployPlanID: UUID?
    @State private var title = ""
    @State private var descriptionText = ""
    @FocusState private var titleFocus: Bool
    @FocusState private var descriptionFocus: Bool

    /// iPhone: the page is built like the phone view of the web app (`PhoneProjects.swift`).
    private var phone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }
    @State private var hasDeployTargets = false

    init(projectID: UUID, initialTab: ProjectTab? = nil) {
        self.projectID = projectID
        if let initialTab { _tab = State(initialValue: initialTab) }
        _board = State(initialValue: BoardModel(projectID: projectID))
    }

    private var project: Project? { model.projects.first { $0.id == projectID } }
    private var options: ProjectDisplayPrefs { model.prefs(for: projectID) }
    private var mode: ProjectDisplayPrefs.View { options.viewMode }
    private var children: [Project] { model.projects.filter { $0.parentID == projectID } }
    private var ancestors: [Project] {
        var chain: [Project] = []
        var current = project?.parentID
        while let id = current, let p = model.projects.first(where: { $0.id == id }), !chain.contains(where: { $0.id == id }) {
            chain.insert(p, at: 0); current = p.parentID
        }
        return chain
    }
    private var refreshKey: Int {
        var h = Hasher()
        h.combine(projectID)
        for t in model.tasks where t.projectID == projectID { h.combine(t.id); h.combine(t.version); h.combine(t.status); h.combine(t.columnID); h.combine(t.boardPosition) }
        for c in model.columns where c.projectID == projectID { h.combine(c) }
        return h.finalize()
    }

    var body: some View {
        Group {
            if let project {
                VStack(alignment: .leading, spacing: 0) {
                    if !(tab == .chat && chatFull) && !(phone && tab == .overview) { header(project) }
                    switch tab {
                    case .chat: ProjectChatView(projectID: projectID, fullScreen: $chatFull)
                    #if os(iOS)
                    case .overview where phone: CommandCenterView(projectID: projectID, phoneHead: AnyView(header(project)))
                    #endif
                    default:
                        switch mode {
                        case .list: ProjectListView(projectID: projectID, board: board, options: options)
                        case .board: BoardView(board: board, showCompleted: options.showCompleted)
                        }
                    }
                }
                .background(Color.canvas)
            } else {
                EmptyState(symbol: "folder.badge.plus", title: "projects.none")
            }
        }
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbarContent }
        .deleteConfirmation($pendingDelete)
        #if os(iOS)
        // iPhone, open conversation: "‹ Chat" is the one way back, so the bar with its second back button and "Meine Projekte /" steps aside.
        .toolbar(tab == .chat && chatFull && sizeClass != .regular ? .hidden : .automatic, for: .navigationBar)
        #endif
        .task(id: refreshKey) { await board.load(model) }
        .task { if phone, let client = model.client { hasDeployTargets = !((try? await client.deployTargets(projectID: projectID))?.isEmpty ?? true) } }
        .onAppear { title = project?.name ?? ""; descriptionText = project?.description ?? "" }
        .onChange(of: model.projectChatRequest, initial: true) {
            if model.projectChatRequest == projectID { tab = .chat; model.projectChatRequest = nil }
        }
        .onChange(of: model.deployPlanRequest, initial: true) {
            guard let request = model.deployPlanRequest, request.projectID == projectID else { return }
            deployPlanID = request.planID; showDeploy = true; model.deployPlanRequest = nil
        }
        .onChange(of: project?.description) { _, new in if !descriptionFocus { descriptionText = new ?? "" } }
        .sheet(isPresented: $showGroups) { if let project { ProjectGroupsOfProjectSheet(project: project).environment(model).tint(.brandText) } }
        .sheet(isPresented: $showDeploy, onDismiss: { deployPlanID = nil }) {
            if let project { DeployTargetsSheet(project: project, planID: deployPlanID).id(deployPlanID).environment(model).tint(.brandText) }
        }
        .onChange(of: project?.name) { _, new in if !titleFocus { title = new ?? "" } }
        .refreshable { await model.reload() }
        .quickAdd(projectID: projectID)
    }

    @ViewBuilder private func header(_ project: Project) -> some View {
        #if os(iOS)
        if phone { phoneHeader(project) } else { wideHeader(project) }
        #else
        wideHeader(project)
        #endif
    }

    #if os(iOS)
    private func phoneHeader(_ project: Project) -> some View {
        PhoneProjectHead(
            chosen: tab == .tasks ? mode.rawValue : tab == .chat ? "chat" : "overview",
            choose: { picked in
                switch picked {
                case "chat": tab = .chat
                case "overview": tab = .overview
                case "deploy": showDeploy = true
                default: model.setPrefs(ProjectPrefsPatch(view: picked), for: projectID); tab = .tasks
                }
            },
            management: model.mode(for: projectID) == .management, hasDeploy: hasDeployTargets,
            unread: model.chatUnread?.unread(forProject: projectID) ?? 0,
            name: {
                VStack(alignment: .leading, spacing: 4) {
                    titleField(project).font(PWA.font(32, relativeTo: .largeTitle)).tracking(-0.8)
                    if !(project.description ?? "").isEmpty || descriptionFocus { descriptionField(project) }
                }
            },
            menu: {
                Button { showOptions = true } label: { Label("project.display", systemImage: "line.3.horizontal.decrease.circle") }
                projectMenuItems(project)
            })
            .sheet(isPresented: $showOptions) {
                DisplayOptions(projectID: projectID, hasColumns: board.hasOwnColumns || mode == .board).presentationDetents([.medium])
            }
            .padding(.horizontal, tab == .overview ? 0 : 16).padding(.bottom, tab == .overview ? 0 : 8)
    }
    #endif

    private func titleField(_ project: Project) -> some View {
        TextField(accessible: "project.name", text: $title, axis: .vertical)
            .lineLimit(1...4).fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2).textFieldStyle(.plain).focused($titleFocus)
            .onSubmit { commitTitle(project) }
            .onChange(of: title) { _, new in
                // The wrapping field turns Return into a line break: treat it as "done".
                if new.contains("\n") { title = new.replacingOccurrences(of: "\n", with: " "); titleFocus = false }
            }
            .onChange(of: titleFocus) { _, f in if !f { commitTitle(project) } }
    }

    private func descriptionField(_ project: Project) -> some View {
        TextField(accessible: "project.descriptionPlaceholder", text: $descriptionText, axis: .vertical)
            .font(.body).foregroundStyle(Color.textSecondary).textFieldStyle(.plain).lineLimit(1...4).fixedSize(horizontal: false, vertical: true).focused($descriptionFocus)
            .onChange(of: descriptionFocus) { _, f in if !f { commitDescription(project) } }
    }

    private func wideHeader(_ project: Project) -> some View {
        let content = VStack(alignment: .leading, spacing: Space.xs) {
            // The dot font is wide: past this size a long name no longer fits its four lines (see `titleField`).
            titleField(project).screenTitleStyle()
            descriptionField(project)
            tabBar
            if tab != .chat { viewSwitcher }
        }
        // Same page margin as the list rows below, so the title lines up with the row content.
        .pageMargins().padding(.top, Space.s).padding(.bottom, Space.m)
        // List mode uses the readable column; the board keeps its full width and starts at the same margin.
        return Group {
            if mode == .list { content.readableWidth() } else { content.frame(maxWidth: .infinity, alignment: .leading) }
        }
    }

    /// Labeled switch between list and board (the agent overview is the "Überblick" tab).
    private var viewSwitcher: some View {
        AdaptiveStack(spacing: Space.s) {
            Picker("display.layout", selection: Binding(get: { model.prefs(for: projectID).view }, set: { model.setPrefs(ProjectPrefsPatch(view: $0), for: projectID) })) {
                Label("display.list", systemImage: "list.bullet").tag(ProjectDisplayPrefs.View.list.rawValue)
                Label("display.board", systemImage: "rectangle.split.3x1").tag(ProjectDisplayPrefs.View.board.rawValue)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .accessibilityIdentifier("project.layout")
        }
        .padding(.top, Space.xs)
    }

    /// The four areas of the PWA: Aufgaben, Überblick, Chat (with "n neu"), Deploy. Aufgaben and Chat show in place; Überblick and
    /// Deploy open their existing screens. Classic projects are plain to-do lists: no agent overview (PWA: project mode, per account).
    private var tabBar: some View {
        let tabs: [ProjectTab] = model.mode(for: projectID) == .management ? [.tasks, .overview, .chat, .deploy] : [.tasks, .chat, .deploy]
        return ProjectTabBar(tabs: tabs, selected: tab, unread: model.chatUnread?.unread(forProject: projectID) ?? 0) { picked in
            switch picked {
            case .overview: model.selection = .projectCommandCenter(projectID)
            case .deploy: showDeploy = true
            case .tasks, .chat: tab = picked
            }
        }
        .padding(.top, Space.xs)
    }

    private func commitDescription(_ project: Project) {
        let t = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if t != (project.description ?? "") { Task { await model.updateProject(project, ProjectUpdate(description: t)) } }
    }

    private func commitTitle(_ project: Project) {
        let t = title.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { title = project.name } else if t != project.name { Task { await model.renameProject(project, to: t) } }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        #if os(iOS)
        // iPhone: the trail only says something for a sub-project; the back button leads to "Projekte".
        ToolbarItem(placement: .principal) { if !phone || !ancestors.isEmpty { breadcrumb } else { Text(verbatim: "") } }
        #else
        ToolbarItem(placement: .navigation) { breadcrumb }
        #endif
        // While a task is open in the iPad inspector its own bar is shown; the project actions would pile up next to it.
        #if os(iOS)
        // Regular width has the button on the detail column (`SplitLayout`).
        if sizeClass != .regular { ToolbarItem(placement: .primaryAction) { AssistantButton() } }
        #endif
        // iPhone: these stand in the menu beside the project name.
        if let project, model.path.isEmpty, !phone {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { showOptions = true } label: { Label("project.display", systemImage: "line.3.horizontal.decrease.circle") }
                    .popover(isPresented: $showOptions, arrowEdge: .bottom) {
                        DisplayOptions(projectID: projectID, hasColumns: board.hasOwnColumns || mode == .board)
                            .presentationCompactAdaptation(.popover)
                    }
                // Rarely used actions with text labels in one menu instead of a row of unlabeled symbols.
                Menu {
                    projectMenuItems(project)
                } label: { Label("project.more", systemImage: "ellipsis") }
            }
        }
    }

    @ViewBuilder private func projectMenuItems(_ project: Project) -> some View {
                    Button { actions.share(project) } label: { Label("project.share", systemImage: "person.badge.plus") }
                    Button { showGroups = true } label: { Label("project.groups", systemImage: "square.stack.3d.up") }
                    Button { showDeploy = true } label: { Label("deploy.title", systemImage: "arrow.left.arrow.right") }
                    Divider()
                    Button { Task { await model.toggleFavorite(project) } } label: {
                        Label(project.isFavorite ? "project.unfavorite" : "project.favorite", systemImage: project.isFavorite ? "star.slash" : "star")
                    }
                    Menu {
                        ForEach(Color.columnPalette, id: \.hex) { entry in
                            Button { Task { await model.setProjectColor(project, hex: entry.hex) } } label: { Label(LocalizedStringKey("color.\(entry.name)"), systemImage: "circle.fill") }
                        }
                        Button { Task { await model.setProjectColor(project, hex: "") } } label: { Label("color.none", systemImage: "circle.slash") }
                    } label: { Label("project.color", systemImage: "paintpalette") }
                    Button { actions.addProject(project.id) } label: { Label("project.addSub", systemImage: "plus") }
                    Divider()
                    Button(role: .destructive) { pendingDelete = .project(project) } label: { Label("project.delete", systemImage: "trash") }
    }

    private var breadcrumb: some View {
        HStack(spacing: Space.xs) {
            Text("projects.mine").foregroundStyle(Color.textSecondary)
            ForEach(ancestors) { p in
                Text(verbatim: "/").foregroundStyle(.tertiary)
                Button { model.selectedProjectID = p.id } label: { Text(verbatim: p.name).tapTarget() }.buttonStyle(.plain).foregroundStyle(Color.textSecondary)
            }
            if !ancestors.isEmpty || project != nil { Text(verbatim: "/").foregroundStyle(.tertiary) }
        }
        .font(.subheadline.weight(.medium)).lineLimit(1).fixedSize()
    }
}

struct DisplayOptions: View {
    @Environment(AppModel.self) private var model
    let projectID: UUID
    let hasColumns: Bool
    @ScaledMetric(relativeTo: .body) private var minWidth: CGFloat = 300
    @ScaledMetric(relativeTo: .body) private var maxWidth: CGFloat = 420

    var body: some View {
        let p = model.prefs(for: projectID)
        func binding<T>(_ get: @escaping (ProjectDisplayPrefs) -> T, _ patch: @escaping (T) -> ProjectPrefsPatch) -> Binding<T> {
            Binding(get: { get(model.prefs(for: projectID)) }, set: { model.setPrefs(patch($0), for: projectID) })
        }
        return VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("mode.title").font(.caption.weight(.semibold)).foregroundStyle(Color.textSecondary)
                Picker("mode.title", selection: binding({ $0.projectMode }, { ProjectPrefsPatch(mode: $0.rawValue) })) {
                    Text("mode.classic").tag(ProjectMode.classic)
                    Text("mode.management").tag(ProjectMode.management)
                }
                .pickerStyle(.segmented).labelsHidden()
                .accessibilityIdentifier("project.mode")
                Text(p.projectMode == .classic ? "mode.classic.hint" : "mode.management.hint")
                    .font(.caption).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Picker("display.layout", selection: binding(\.view, { ProjectPrefsPatch(view: $0) })) {
                Label("display.list", systemImage: "list.bullet").tag(ProjectDisplayPrefs.View.list.rawValue)
                Label("display.board", systemImage: "rectangle.split.3x1").tag(ProjectDisplayPrefs.View.board.rawValue)
            }
            .pickerStyle(.segmented)
            Picker("display.sort", selection: binding(\.sort, { ProjectPrefsPatch(sort: $0) })) {
                Text("sort.manual").tag(ProjectDisplayPrefs.Sort.manual.rawValue)
                Text("sort.name").tag(ProjectDisplayPrefs.Sort.title.rawValue)
                Text("sort.due").tag(ProjectDisplayPrefs.Sort.due.rawValue)
                Text("sort.priority").tag(ProjectDisplayPrefs.Sort.priority.rawValue)
            }
            Picker("display.group", selection: binding(\.grouping, { ProjectPrefsPatch(grouping: $0) })) {
                Text("group.none").tag(ProjectDisplayPrefs.Grouping.none.rawValue)
                Text("group.column").tag(ProjectDisplayPrefs.Grouping.column.rawValue)
                Text("group.priority").tag(ProjectDisplayPrefs.Grouping.priority.rawValue)
                Text("group.due").tag(ProjectDisplayPrefs.Grouping.due.rawValue)
            }
            Toggle("display.completed", isOn: binding(\.showCompleted, { ProjectPrefsPatch(showCompleted: $0) }))
        }
        .padding(Space.l).frame(minWidth: minWidth, maxWidth: maxWidth)
        .id(p.revision)
    }
}

private enum Metrics {
    /// Base side of the folder tile in sub-project rows (scales with Dynamic Type inside `IconTile`).
    static let folderTile: CGFloat = 26
}

/// List layout: sorted/grouped sections plus sub-projects and a "completed" section.
struct ProjectListView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    let projectID: UUID
    let board: BoardModel
    let options: ProjectDisplayPrefs
    /// The reader's own choice; nil follows "show completed", which only sets the starting state.
    @State private var doneToggled: Bool?
    private var doneExpanded: Bool { doneToggled ?? options.showCompleted }
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// `taskRowInsets` indent rows by `Space.page`; on regular width the page margin is larger, so the list adds the difference.
    private var rowMargin: CGFloat { sizeClass == .regular ? Space.pageRegular - Space.page : 0 }

    private var children: [Project] { model.projects.filter { $0.parentID == projectID } }
    private var mine: [TodoTask] { model.tasks.filter { $0.projectID == projectID } }
    private var open: [TodoTask] { sorted(mine.filter { !$0.isDone && !meta.isSubtask($0.id) }) }
    private var done: [TodoTask] { sorted(mine.filter(\.isDone)) }

    private func sorted(_ tasks: [TodoTask]) -> [TodoTask] {
        switch options.sortMode {
        case .manual: return tasks
        case .title: return tasks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .due: return tasks.sorted { (meta.planning(for: $0.id)?.dueAt ?? .distantFuture) < (meta.planning(for: $1.id)?.dueAt ?? .distantFuture) }
        case .priority: return tasks.sorted { (meta.planning(for: $0.id)?.priority ?? 0) > (meta.planning(for: $1.id)?.priority ?? 0) }
        }
    }

    private struct Group: Identifiable { let id: String; let title: Text?; let tasks: [TodoTask] }

    private var groups: [Group] {
        switch options.groupMode {
        case .none: return [Group(id: "all", title: nil, tasks: open)]
        case .column:
            let cols = board.columns.map { c -> Group in
                let ids = Set(c.tasks.map(\.id))
                let t = BoardModel.isUnassigned(c) ? Text("board.unassigned") : Text(verbatim: c.name)
                return Group(id: c.stableID, title: t, tasks: open.filter { ids.contains($0.id) })
            }
            return cols.filter { !$0.tasks.isEmpty }
        case .due:
            let cal = Calendar.current
            let byDay = Dictionary(grouping: open) { t in meta.planning(for: t.id)?.dueAt.map { cal.startOfDay(for: $0) } }
            let days = byDay.keys.compactMap { $0 }.sorted()
            let dated = days.map { d in Group(id: "d\(d.timeIntervalSince1970)", title: Text(verbatim: DueFormat.text(d)), tasks: byDay[d] ?? []) }
            let none = byDay[nil].map { [Group(id: "nodate", title: Text("due.none"), tasks: $0)] } ?? []
            return dated + none
        case .priority:
            return [3, 2, 1, 0].map { p in
                Group(id: "p\(p)", title: p == 0 ? Text("priority.0") : Text(LocalizedStringKey("priority.\(p)")),
                    tasks: open.filter { (meta.planning(for: $0.id)?.priority ?? 0) == p })
            }.filter { !$0.tasks.isEmpty }
        }
    }

    var body: some View {
        List {
            if !children.isEmpty {
                Section {
                    ForEach(children) { child in
                        Button { model.selectedProjectID = child.id } label: {
                            HStack(spacing: Space.m) {
                                IconTile(symbol: "folder.fill", tint: model.projectColor(child.id), size: Metrics.folderTile)
                                Text(verbatim: child.name).font(.body.weight(.medium))
                                Spacer()
                                let n = model.tasks.filter { $0.projectID == child.id && !$0.isDone }.count
                                if n > 0 { CountBadge(count: n) }
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .tapTarget()
                        }
                        .buttonStyle(.plain).taskRowInsets()
                    }
                }
            }
            ForEach(groups) { g in
                Section {
                    ForEach(g.tasks) { TaskRow(task: $0, showProject: false).taskRowInsets() }
                } header: {
                    if let t = g.title { t.font(.sectionTitle).foregroundStyle(Color.primary).textCase(nil) }
                }
            }
            if !done.isEmpty {
                Section {
                    if doneExpanded { ForEach(done) { TaskRow(task: $0, showProject: false).taskRowInsets() } }
                } header: {
                    Button { withAnimation { doneToggled = !doneExpanded } } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "chevron.right").rotationEffect(.degrees(doneExpanded ? 90 : 0)).font(.caption.weight(.bold))
                            Text("task.completed")
                            Text(verbatim: String(done.count)).fontWeight(.regular)
                            Spacer()
                        }
                        .font(.subheadline.weight(.bold)).foregroundStyle(Color.textSecondary).textCase(nil)
                        .tapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(Text(doneExpanded ? "now.block.expanded" : "now.block.collapsed"))
                }
            }
        }
        .taskListStyle()
        .contentMargins(.horizontal, rowMargin, for: .scrollContent)
        .readableWidth()
        .onChange(of: options.showCompleted) { doneToggled = nil }
        .overlay { if open.isEmpty && done.isEmpty && children.isEmpty { EmptyState(symbol: "checklist", title: "project.empty", message: "project.emptyHint", tint: model.projectColor(projectID)) } }
    }
}

// MARK: Previews

#if DEBUG
@MainActor private enum ProjectPreviewData {
    static let projectID = UUID()
    static let model: AppModel = {
        let m = AppModel()
        m.projects = [Project(id: projectID, parentID: nil, name: "Wohnungsumzug mit Donaudampfschifffahrtsgesellschaft", version: 1, description: "Alles rund um den Umzug im Herbst")]
        m.tasks = [
            TodoTask(id: UUID(), projectID: projectID, title: "Kartons besorgen und beschriften"),
            TodoTask(id: UUID(), projectID: projectID, title: "Nachsendeauftrag einrichten", status: "done"),
        ]
        return m
    }()
}

private struct ProjectPreview: View {
    var body: some View {
        NavigationStack { ProjectView(projectID: ProjectPreviewData.projectID) }
            .environment(ProjectPreviewData.model).environment(TaskMeta())
    }
}

#Preview("Project light") { ProjectPreview().preferredColorScheme(.light) }
#Preview("Project dark") { ProjectPreview().preferredColorScheme(.dark) }
#Preview("Project accessibility5") { ProjectPreview().dynamicTypeSize(.accessibility5) }
#Preview("Display options light") { DisplayOptions(projectID: ProjectPreviewData.projectID, hasColumns: true).environment(ProjectPreviewData.model).preferredColorScheme(.light) }
#Preview("Display options dark") { DisplayOptions(projectID: ProjectPreviewData.projectID, hasColumns: true).environment(ProjectPreviewData.model).preferredColorScheme(.dark) }
#Preview("Display options accessibility5") { DisplayOptions(projectID: ProjectPreviewData.projectID, hasColumns: true).environment(ProjectPreviewData.model).dynamicTypeSize(.accessibility5) }
#endif


enum ProjectTab: Hashable {
    case tasks, overview, chat, deploy

    var title: LocalizedStringKey {
        switch self {
        case .tasks: "project.tab.tasks"
        case .overview: "project.tab.overview"
        case .chat: "chat.tab"
        case .deploy: "project.tab.deploy"
        }
    }
    var identifier: String {
        switch self {
        case .tasks: "project.tab.tasks"
        case .overview: "project.agents"
        case .chat: "project.tab.chat"
        case .deploy: "project.tab.deploy"
        }
    }
}

/// Segmented bar of the project areas, built like the PWA's: the active area raised, "n neu" as a brand capsule at Chat.
struct ProjectTabBar: View {
    let tabs: [ProjectTab]
    let selected: ProjectTab
    let unread: Int
    let pick: (ProjectTab) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.xs))
        layout {
            ForEach(tabs, id: \.self) { tab in
                Button { pick(tab) } label: {
                    HStack(spacing: Space.xs) {
                        Text(tab.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if tab == .chat, let n = ChatWording.newLabel(unread) { NewPill(text: n) }
                    }
                    .frame(maxWidth: .infinity).tapTarget()
                    .foregroundStyle(tab == selected ? Color.primary : Color.textSecondary)
                    .background(tab == selected ? Color.canvasRaised : Color.clear, in: RoundedRectangle(cornerRadius: Radius.m))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityValue(Text(verbatim: tab == .chat ? ChatWording.newLabel(unread) ?? "" : ""))
                .accessibilityIdentifier(tab.identifier)
            }
        }
        .padding(Space.xs)
        .background(Color.hairline.opacity(0.5), in: RoundedRectangle(cornerRadius: Radius.m + Space.xs))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("project.tabs"))
        .accessibilityIdentifier("project.tabs")
    }
}
