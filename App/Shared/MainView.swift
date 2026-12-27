import SwiftUI
import TodoCore

/// Actions the project screens trigger on the root view (sheets and alerts live there).
struct ProjectActions {
    var addProject: (UUID?) -> Void = { _ in }
    var share: (Project) -> Void = { _ in }
    var addTask: () -> Void = {}
}

private struct ProjectActionsKey: EnvironmentKey { static let defaultValue = ProjectActions() }
extension EnvironmentValues {
    var projectActions: ProjectActions {
        get { self[ProjectActionsKey.self] }
        set { self[ProjectActionsKey.self] = newValue }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var ownMeta = TaskMeta()
    /// Filled from the last run before the first screen, when there was one.
    private var meta: TaskMeta { model.coldStart.meta ?? ownMeta }
    @State private var newProjectParent: UUID??  // .some(nil) = new root project
    @State private var newProjectName = ""
    @State private var shareProject: Project?
    @State private var showQuickAdd = false

    /// Task detail as a sheet: compact width, and on iPad with accessibility text sizes, where list, sidebar and
    /// inspector side by side would leave each of them a few characters wide.
    private var detailAsSheet: Bool {
        #if os(iOS)
        compact || typeSize.isAccessibilitySize
        #else
        false
        #endif
    }

    private var compact: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    private var newProjectPresented: Binding<Bool> {
        Binding<Bool>(get: { newProjectParent != nil }, set: { shown in if !shown { newProjectParent = nil } })
    }

    private var conflictPresented: Binding<Bool> {
        Binding<Bool>(get: { model.conflict != nil }, set: { _ in })
    }

    var body: some View {
        Group {
            if compact { PhoneTabs() } else { SplitLayout() }
        }
        #if os(iOS)
        .modifier(PhoneEntryHost())
        #endif
        .reviewUndoBar(model.path.last == nil)
        .tint(.brandText)
        #if os(iOS)
        .toggleStyle(SwitchToggleStyle(tint: .brand))   // switches carry the accent
        #endif
        .environment(meta)
        .environment(\.projectActions, ProjectActions(
            addProject: { newProjectName = ""; newProjectParent = .some($0) },
            share: { shareProject = $0 },
            addTask: { showQuickAdd = true }))
        .onChange(of: model.quickAddRequests) { _, _ in showQuickAdd = true }
        .modifier(LiveRefreshLifecycle())
        .onChange(of: model.newProjectRequests) { _, _ in newProjectName = ""; newProjectParent = .some(nil) }
        .sheet(isPresented: $showQuickAdd) { QuickAddSheet(projectID: model.selectedProjectID, dueDate: nil).environment(model).environment(meta) }
        .task(id: TaskMeta.refreshKey(model)) { await meta.refresh(model) }
        .onChange(of: model.outboxSnapshot, initial: true) { _, new in meta.overlay = new }
        .onChange(of: model.feedPlanning, initial: true) { _, _ in meta.adoptFeed(model) }
        .onChange(of: model.feedLabels, initial: true) { _, _ in meta.adoptFeed(model) }
        .onChange(of: model.metaFromFeed) { _, _ in meta.adoptFeed(model) }
        .onChange(of: detailAsSheet, initial: true) { _, new in model.detailAsSheet = new }
        // Compact width: task detail as a sheet. Regular width (iPad, Mac): inspector column in `SplitLayout`.
        // Only a dismissal of the presentation in use closes the task: a text size change swaps sheet and inspector, and
        // the one that goes away must not take the open task with it.
        // Regular width with the assistant in the right column: a card opened from there comes as a sheet, the column stays.
        .sheet(item: Binding(get: { detailAsSheet ? model.path.last : model.cardOverAssistant }, set: { if $0 == nil { model.closeDetailSheet(compact: detailAsSheet) } })) { task in
            NavigationStack { TaskDetailView(task: task) }.modifier(NoticeAlert(active: true))
                // iPhone: the assistant for this card lies over its sheet.
                .modifier(AssistantSheet(shown: detailAsSheet))
                .environment(model).environment(meta)
                // Sheets do not inherit the root tint; without this, bordered buttons in the detail turned system blue.
                .tint(.brandText)
                #if os(macOS)
                .frame(minWidth: 520, idealWidth: 560, minHeight: 600, idealHeight: 680)
                #endif
                .presentationDragIndicator(.visible)
        }
        .modifier(AssistantSheet(shown: detailAsSheet && model.path.last == nil))
        .sheet(item: $shareProject) { ShareView(project: $0) }
        // Card 80738AEA: a sheet instead of an alert, so the new project can join groups right away.
        .sheet(isPresented: newProjectPresented) { NewProjectSheet(parentID: newProjectParent ?? nil).environment(model).tint(.brandText) }
        .alert("sync.conflict.title", isPresented: conflictPresented) {
            Button("sync.conflict.keepMine") { Task { await model.resolveConflict(keepMine: true) } }
            Button("sync.conflict.useServer", role: .destructive) { Task { await model.resolveConflict(keepMine: false) } }
        } message: {
            Text("sync.conflict.message")
        }
        // While a card lies over the app as a sheet, the sheet shows the notice; an alert from here would close it.
        .modifier(NoticeAlert(active: (detailAsSheet ? model.path.last : model.cardOverAssistant) == nil))
    }
}

/// A change the server refused: the reason, and which entry was taken back.
private struct NoticeAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    let active: Bool

    func body(content: Content) -> some View {
        content.alert(LocalizedStringKey(model.noticeKey ?? ""), isPresented: Binding(get: { active && model.noticeKey != nil }, set: { if !$0 { model.noticeKey = nil } })) {
            Button("ok") {}
        } message: {
            if let entry = model.noticeSubject, !entry.isEmpty { Text("notice.notSaved \(entry)") }
        }
    }
}

/// Offline / pending-changes indicator; shown in the sidebar and under the detail stack (on iPhone only one is visible).
struct SyncStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.syncStatus == .offline || model.unsentChanges > 0 {
            HStack(spacing: Space.s) {
                Image(systemName: model.syncStatus == .offline ? "icloud.slash" : "arrow.triangle.2.circlepath")
                if model.syncStatus == .offline { Text("sync.offline") }
                if model.unsentChanges > 0 {
                    Text(verbatim: String(model.unsentChanges))
                    Text("sync.pending")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(model.syncStatus == .offline ? Color.dueTomorrow : Color.textSecondary)
            .padding(.horizontal, Space.m).padding(.vertical, Space.s)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
            .padding(.bottom, Space.xs)
            .frame(maxWidth: .infinity)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: iPad / Mac: sidebar + detail

private enum InspectorMetrics {
    static let min: CGFloat = 340, ideal: CGFloat = 420, max: CGFloat = 560
    /// Width the task list should keep beside the iPad's detail column; on narrower screens the column takes `min`.
    static let listMin: CGFloat = 360
}

struct SplitLayout: View {
    private var isIOS: Bool { #if os(iOS)
        true
        #else
        false
        #endif
    }
    @Environment(AppModel.self) private var model
    /// Sidebar width follows the text size so entries wrap at word boundaries instead of mid-word; capped so the detail keeps room.
    @ScaledMetric(relativeTo: .body) private var sidebarMin = SidebarMetrics.columnMin
    @ScaledMetric(relativeTo: .body) private var sidebarIdeal = SidebarMetrics.columnIdeal
    @Environment(\.dynamicTypeSize) private var typeSize

    /// False while `MainView` shows the detail as a sheet instead (iPad with accessibility text sizes).
    private var showsInspector: Bool { !(isIOS && typeSize.isAccessibilitySize) }

    /// Whole width, for the iPad's detail column.
    @State private var width: CGFloat = 0
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarList(linking: false)
                #if os(iOS)
                .navigationTitle("")   // the title bar of the list below already says "Todolino"
                #else
                .navigationTitle("app.title")
                #endif
                .navigationSplitViewColumnWidth(
                    min: min(sidebarMin, sidebarCap), ideal: min(sidebarIdeal, sidebarCap), max: max(SidebarMetrics.columnMax, min(sidebarIdeal, sidebarCap)))
                .safeAreaInset(edge: .bottom) { SyncStatusBar() }
        } detail: {
            NavigationStack {
                SidebarScreen(item: model.selection)
                    .toolbar { ToolbarItem(placement: .primaryAction) { AssistantButton() } }
            }
            .safeAreaInset(edge: .bottom) { SyncStatusBar() }
            .modifier(DetailInspector(placed: !isPad, shows: showsInspector))
        }
        .modifier(PadDetailColumn(placed: isPad, shows: showsInspector,
                                  width: width < InspectorMetrics.ideal + InspectorMetrics.listMin ? InspectorMetrics.min : InspectorMetrics.ideal))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // iPad at accessibility sizes: the sidebar lies over the content; choosing an area closes it again (it covered the chosen screen).
        .onChange(of: model.selection) { if isPad && typeSize.isAccessibilitySize { columnVisibility = .detailOnly } }
    }

    /// Wider at accessibility sizes so "Für dich" and "Aufgabe erstellen" break between words, not inside them.
    private var sidebarCap: CGFloat { typeSize.isAccessibilitySize ? 620 : 400 }

    /// Constant per device, so the branches in `DetailInspector` and `PadDetailColumn` never change view identity.
    private var isPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }
}

/// iPad: the open task as a column of its own beside the whole split view, so the list is laid out next to it and can
/// never lie under it; the narrower split view moves its sidebar out of the way by itself. Not the system inspector: on
/// the split view it lay over the list once the sidebar button had been used, and on the detail column that column's
/// navigation bar swallowed taps on the panel's upper part.
private struct PadDetailColumn: ViewModifier {
    let placed: Bool
    let shows: Bool
    let width: CGFloat
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        if placed {
            HStack(spacing: 0) {
                content
                if shows, model.assistant.isOpen {
                    Divider().ignoresSafeArea()
                    AssistantPanel(style: .column).frame(width: width)
                } else if shows, let task = model.path.last {
                    Divider().ignoresSafeArea()
                    NavigationStack { TaskDetailView(task: task) }
                        .id(task.id)
                        .frame(width: width)
                }
            }
        } else {
            content
        }
    }
}

/// Mac and wide iPhone: the open task (`model.path.last`) beside the list.
private struct DetailInspector: ViewModifier {
    /// False: this is not the place for the inspector on this device, the content stays untouched.
    let placed: Bool
    let shows: Bool
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        if placed {
            content.inspector(isPresented: Binding(get: { shows && (model.assistant.isOpen || model.path.last != nil) }, set: {
                guard !$0, !model.detailAsSheet else { return }
                if model.assistant.isOpen { model.assistant.close() } else { model.path = [] }
            })) {
                // Empty while hidden: leftover content would keep its bar buttons behind the sheet (and load the task twice).
                if shows, model.assistant.isOpen {
                    AssistantPanel(style: .column)
                        .inspectorColumnWidth(min: InspectorMetrics.min, ideal: InspectorMetrics.ideal, max: InspectorMetrics.max)
                } else if shows, let task = model.path.last {
                    NavigationStack { TaskDetailView(task: task) }
                        .id(task.id)
                        .inspectorColumnWidth(min: InspectorMetrics.min, ideal: InspectorMetrics.ideal, max: InspectorMetrics.max)
                }
            }
        } else {
            content
        }
    }
}

// MARK: iPhone: bottom tab bar

/// The four iPhone tabs, in the order of the PWA (design/app-wie-pwa/konzept.md, step 1): Für dich, Aufgaben, Projekte,
/// Suche. "Jetzt", Überblick, Aktivität and Brain are "Weitere Ansichten" at the end of "Für dich"; account, teams and
/// agents sit behind the avatar menu.
enum PhoneTab: Hashable { case forYou, tasks, projects, search }

/// Segments of the list view of "Aufgaben", in the order of the PWA (Heute, Anstehend, Als Nächstes, Eingang).
enum PlanSection: String, CaseIterable, Identifiable {
    case today, upcoming, upNext, inbox
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self { case .today: "view.today"; case .upcoming: "view.upcoming"; case .upNext: "view.upNext"; case .inbox: "view.inbox" }
    }
}

/// "Aufgaben" shows a list or the calendar.
enum PlanMode: String, CaseIterable, Identifiable {
    case list, calendar
    var id: String { rawValue }
    var title: LocalizedStringKey { self == .list ? "plan.mode.list" : "plan.mode.calendar" }
}

/// Where a navigation target lives on iPhone. `nil` = no fixed home: it is pushed onto the tab that is open.
enum PhoneRouting {
    static func tab(for item: SidebarItem) -> PhoneTab? {
        switch item {
        case .feed, .commandCenter, .brain, .now, .activity: .forYou
        case .projects, .project, .projectCommandCenter: .projects
        case .tasks, .today, .upcoming, .inbox, .labels, .label, .calendar: .tasks
        case .search: .search
        case .teams, .account, .runner: nil
        }
    }

    /// Items that are the root screen of their tab (no push).
    static func isRoot(_ item: SidebarItem) -> Bool {
        switch item {
        case .feed, .projects, .tasks, .today, .upcoming, .inbox, .calendar, .search: true
        default: false
        }
    }

    /// The navigation path of `current` after selecting `item`: an item already on the stack pops back to it, an item for the open tab is pushed, otherwise the stack is replaced.
    static func path(after item: SidebarItem, current: [SidebarItem], sameTab: Bool) -> [SidebarItem] {
        if isRoot(item) { return [] }
        if let i = current.firstIndex(of: item) { return Array(current[...i]) }
        return sameTab ? current + [item] : [item]
    }
}

struct PhoneTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @State private var tab: PhoneTab = .forYou
    @State private var paths: [PhoneTab: [SidebarItem]] = [:]
    /// Voice messages recorded with the talk key in the bar.
    @State private var talk = BrainModel()

    private func pathBinding(_ t: PhoneTab) -> Binding<[SidebarItem]> {
        Binding(get: { paths[t] ?? [] }, set: { paths[t] = $0 })
    }

    private func rootItem(_ t: PhoneTab) -> SidebarItem {
        switch t {
        case .forYou: .feed
        case .tasks: .tasks
        case .projects: .projects
        case .search: .search
        }
    }

    var body: some View {
        barred
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SyncStatusBar()
        }
        #if os(iOS)
        .background(TabBadgeColors(colors: [0: .signal, 1: .signal, 2: .signal], text: .signalInk,
                                   refresh: "\(model.attentionMark.tabBadge ?? "") \(tab) \(model.today.count + meta.overdue.count) \(model.chatUnread?.total ?? 0)"))
        #endif
        .onAppear { syncFromSelection(model.selection) }
        .onChange(of: model.selection) { _, new in syncFromSelection(new) }
        .onChange(of: tab) { _, new in reportSelection(of: new) }
        .onChange(of: paths) { _, _ in reportSelection(of: tab) }
    }

    /// From iOS 26 the day meter and the talk key sit in the bar's accessory, and the bar folds away while scrolling.
    @ViewBuilder private var barred: some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            accessorized
                .tabBarMinimizeBehavior(.onScrollDown)
                .modifier(TalkSheets(brain: talk))
        } else {
            tabView
        }
        #else
        tabView
        #endif
    }

    #if os(iOS)
    @available(iOS 26, *)
    @ViewBuilder private var accessorized: some View {
        if #available(iOS 26.1, *) {
            // #brain has its own microphone under the text field.
            tabView.tabViewBottomAccessory(isEnabled: model.selection != .brain) { TalkAccessory(brain: talk) }
        } else {
            tabView.tabViewBottomAccessory { TalkAccessory(brain: talk) }
        }
    }
    #endif

    /// The iOS 18 tab API, only for VoiceOver (card A3A7ACFA): a `tabItem` takes no value of its own and iOS reads the bare
    /// number as "2 Objekte". iOS 17 has no other way and keeps that.
    @ViewBuilder private var tabView: some View {
        if #available(iOS 18, macOS 15, *) {
            TabView(selection: $tab) {
                spokenTab(.forYou, "view.feed", "tab.foryou")
                spokenTab(.tasks, "view.plan", "tab.tasks")
                spokenTab(.projects, "view.projects", "tab.projects")
                spokenTab(.search, "view.search", "tab.search")
            }
        } else {
            TabView(selection: $tab) {
                itemTab(.forYou, "view.feed", "tab.foryou")
                itemTab(.tasks, "view.plan", "tab.tasks")
                itemTab(.projects, "view.projects", "tab.projects")
                itemTab(.search, "view.search", "tab.search")
            }
        }
    }

    @available(iOS 18, macOS 15, *)
    private func spokenTab(_ t: PhoneTab, _ title: LocalizedStringKey, _ symbol: String) -> some TabContent<PhoneTab> {
        // The search tab stands apart at the end of the bar (from iOS 26 as its own round key).
        Tab(title, image: symbol, value: t, role: t == .search ? .search : nil) { grounded(screen(t)) }
            .badge(badge(t))
            .accessibilityValue(Text(verbatim: spoken(t) ?? ""), isEnabled: spoken(t) != nil)
    }

    private func itemTab(_ t: PhoneTab, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        grounded(screen(t)).tabItem { Label(title, image: symbol) }.tag(t).badge(badge(t))
    }

    /// Solid ground behind the tab bar, the day meter and the talk key: their glass lets page text shine through, and the
    /// scroll edge effects only dim it (card 17A4E197). The inset keeps a gap above the meter, its fill reaches down to the
    /// screen edge.
    private func grounded(_ page: some View) -> some View {
        page.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: Space.s).background(Color.canvas)
        }
        .scrollEdgeEffectHiddenIfAvailable()
    }

    @ViewBuilder private func screen(_ t: PhoneTab) -> some View {
        switch t {
        case .forYou: stack(t, bar: !phoneLook) { FeedView(showsAgentOverview: true, showsSystemStatus: true, phoneLook: phoneLook) }
        case .tasks: stack(t) { PlanView() }
        case .projects: stack(t) { ProjectsHome() }
        case .search: stack(t) { SearchView() }
        }
    }

    private func badge(_ t: PhoneTab) -> Text? {
        let number: String? = switch t {
        case .forYou: model.attentionMark.tabBadge
        // Card 59C7CAC4: the iPhone counts like the web app, which has no number at "Aufgaben" (the day meter has it).
        case .tasks: !phoneLook && model.today.count + meta.overdue.count > 0 ? (model.today.count + meta.overdue.count).formatted() : nil
        case .projects: model.chatUnread?.tabBadge
        case .search: nil
        }
        return number.map { Text(verbatim: $0) }
    }

    /// The words of the PWA's tabs ("2 warten auf dich", "3 neu"). The PWA has no number at "Aufgaben", so iOS words that one.
    private func spoken(_ t: PhoneTab) -> String? {
        switch t {
        case .forYou: model.attentionMark.count > 0 ? AttentionBadges.words(model.attentionMark, total: true) : nil
        case .projects: ChatWording.newLabel(model.chatUnread?.total ?? 0)
        case .tasks, .search: nil
        }
    }

    /// Card 59C7CAC4: only the iPhone takes the web app's look; an iPad in a narrow window keeps its own.
    private var phoneLook: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    /// `bar`: the page below brings its own head with the same keys.
    private func stack<Root: View>(_ t: PhoneTab, bar: Bool = true, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack(path: pathBinding(t)) {
            root()
                #if os(iOS)
                // Card 18ADA170: fixed on every tab root, inside the tab's own safe area so the floating tab bar never covers it.
                .modifier(PhoneEntryBar())
                #endif
                // Tab roots only: pushed screens keep their own toolbar (project actions, command-center mode).
                .modifier(RootKeys(shown: bar))
                .navigationDestination(for: SidebarItem.self) { SidebarScreen(item: $0) }
        }
    }

    /// Tab switch, back navigation or a pushed link: the model selection follows what is on screen, so a later
    /// selection of the same item (favorite, breadcrumb, menu) still changes the value and navigates.
    private func reportSelection(of t: PhoneTab) {
        let shown = paths[t]?.last ?? rootItem(t)
        if model.selection != shown { model.selection = shown }
    }

    private func syncFromSelection(_ item: SidebarItem?) {
        guard let item else {
            // Signed out or reset: back to the start tab.
            tab = .forYou; paths = [:]
            return
        }
        let target = PhoneRouting.tab(for: item) ?? tab
        let current = paths[target] ?? []
        let next = PhoneRouting.path(after: item, current: current, sameTab: target == tab)
        if next != current { paths[target] = next }
        if tab != target { tab = target }
    }
}

#if os(iOS)
/// Before iOS 26 there is no bar accessory: "Mit dem Brain sprechen" stays fixed above the tabs.
private struct PhoneEntryBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                // Card 152847DF: capped like other bar chrome. Uncapped, the largest text sizes covered half the screen.
                PhoneEntryButton(look: .bar).dynamicTypeSize(...DynamicTypeSize.accessibility1).padding(.horizontal, Space.page).padding(.vertical, Space.xs).frame(maxWidth: .infinity).background(Color.canvas)
            }
        }
    }
}
#endif

/// "Aufgaben": list (Heute, Anstehend, Als Nächstes, Eingang as segments) or calendar; labels and filters from the toolbar.
struct PlanView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.planMode {
            case .calendar: CalendarScreen()
            case .list:
                switch model.planSection {
                case .today: TodayView()
                case .upcoming: UpcomingView()
                case .upNext: UpNextView()
                case .inbox: InboxView()
                }
            }
        }
        // Liste: the controls sit in the list, under the title "Aufgaben" (like the PWA). Kalender has no list header, so they stay on top.
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.planMode == .calendar {
                PlanControls().pageMargins().padding(.vertical, Space.s).readableWidth().background(Color.canvas)
            }
        }
    }
}

/// Liste/Kalender, "Filter und Etiketten" and the four sections of "Aufgaben". At accessibility text sizes the pieces stack and the
/// pickers become menus, so nothing is cut off and the calendar stays reachable.
struct PlanControls: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var model = model
        let large = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: Space.s) {
            if large {
                modePicker($model.planMode, large: true)
                labelsLink
            } else {
                HStack(spacing: Space.m) { modePicker($model.planMode, large: false); labelsLink }
            }
            if model.planMode == .list {
                Picker("view.plan", selection: $model.planSection) {
                    ForEach(PlanSection.allCases) { Text($0.title).tag($0) }
                }
                .modifier(PlanPickerStyle(menu: large))
                .accessibilityIdentifier("planSection")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func modePicker(_ selection: Binding<PlanMode>, large: Bool) -> some View {
        Picker("plan.mode", selection: selection) {
            ForEach(PlanMode.allCases) { Text($0.title).tag($0) }
        }
        .modifier(PlanPickerStyle(menu: large))
        .accessibilityIdentifier("planMode")
    }

    // Filter und Etiketten: not in the bar, where "+" and the avatar stand alone.
    private var labelsLink: some View {
        NavigationLink(value: SidebarItem.labels) { Label("view.labels", systemImage: "tag").font(.subheadline).tapTarget() }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("plan.labels")
    }
}

private struct PlanPickerStyle: ViewModifier {
    let menu: Bool
    func body(content: Content) -> some View {
        if menu { content.pickerStyle(.menu).labelsHidden() } else { content.pickerStyle(.segmented).labelsHidden() }
    }
}

/// A list row that holds `PlanControls` right under the page title.
extension PlanControls {
    static var row: some View {
        PlanControls().modifier(PageRowInsets(top: Space.xs, bottom: Space.s)).listRowSeparator(.hidden).listRowBackground(Color.canvas)
    }
}

// MARK: Project and Eingang lists

/// "Eingang": open tasks that have no due date yet, across all projects.
struct InboxView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta

    private var items: [TodoTask] { model.tasks.filter { !$0.isDone && !meta.isSubtask($0.id) && meta.planning(for: $0.id)?.dueAt == nil } }

    var body: some View {
        List {
            ScreenHeader(title: "view.plan", subtitle: items.isEmpty ? nil : String(localized: "agenda.openCount \(items.count)"))
            PlanControls.row
            ForEach(items) { TaskRow(task: $0).taskRowInsets() }
        }
        .taskListStyle()
        .overlay { if items.isEmpty { EmptyState(symbol: "tray", title: "inbox.empty", message: "inbox.emptyHint", tint: .tileBlue) } }
        .toolbarTitleDisplayMode(.inline)
        .navigationTitle(TodayView.barTitle)
        .refreshable { await model.reload() }
        .quickAdd()
    }
}

// MARK: Previews

#if DEBUG
private struct NavPreviewHost<Content: View>: View {
    @State private var model: AppModel
    @MainActor init(model: AppModel? = nil, @ViewBuilder content: @escaping () -> Content) { _model = State(initialValue: model ?? AppModel()); self.content = content }
    @State private var meta = TaskMeta()
    @ViewBuilder var content: () -> Content
    var body: some View { content().environment(model).environment(meta) }
}

#Preview("Sync bar light") { NavPreviewHost { SyncStatusBar() }.preferredColorScheme(.light) }
#Preview("Sync bar dark") { NavPreviewHost { SyncStatusBar() }.preferredColorScheme(.dark) }
#Preview("Sync bar accessibility5") { NavPreviewHost { SyncStatusBar() }.dynamicTypeSize(.accessibility5) }

#Preview("Split light") { NavPreviewHost { SplitLayout() }.preferredColorScheme(.light) }
#Preview("Split dark") { NavPreviewHost { SplitLayout() }.preferredColorScheme(.dark) }
#Preview("Split accessibility5") { NavPreviewHost { SplitLayout() }.dynamicTypeSize(.accessibility5) }

#Preview("Tabs light") { NavPreviewHost { PhoneTabs() }.preferredColorScheme(.light) }
#Preview("Tabs dark") { NavPreviewHost { PhoneTabs() }.preferredColorScheme(.dark) }
#Preview("Tabs accessibility5") { NavPreviewHost { PhoneTabs() }.dynamicTypeSize(.accessibility5) }

#Preview("Inbox light") { NavPreviewHost { NavigationStack { InboxView() } }.preferredColorScheme(.light) }
#Preview("Inbox dark") { NavPreviewHost { NavigationStack { InboxView() } }.preferredColorScheme(.dark) }
#Preview("Inbox accessibility5") { NavPreviewHost { NavigationStack { InboxView() } }.dynamicTypeSize(.accessibility5) }
private struct PlanPreview: View {
    @State private var model = AppModel()
    init(_ section: PlanSection, _ mode: PlanMode = .list) { let m = AppModel(); m.planSection = section; m.planMode = mode; _model = State(initialValue: m) }
    var body: some View { NavPreviewHost(model: model) { NavigationStack { PlanView() } } }
}
#Preview("Plan Heute light") { PlanPreview(.today).preferredColorScheme(.light) }
#Preview("Plan Heute dark") { PlanPreview(.today).preferredColorScheme(.dark) }
#Preview("Plan Heute accessibility5") { PlanPreview(.today).dynamicTypeSize(.accessibility5) }
#Preview("Plan Als Nächstes light") { PlanPreview(.upNext).preferredColorScheme(.light) }
#Preview("Plan Anstehend light") { PlanPreview(.upcoming).preferredColorScheme(.light) }
#Preview("Plan Eingang dark") { PlanPreview(.inbox).preferredColorScheme(.dark) }
#Preview("Plan Kalender light") { PlanPreview(.today, .calendar).preferredColorScheme(.light) }
#endif

/// The keys of a tab root's navigation bar, unless the page has its own head.
private struct RootKeys: ViewModifier {
    let shown: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if shown { content.accountMenu() } else { content }
    }
}

private extension View {
    @ViewBuilder func scrollEdgeEffectHiddenIfAvailable() -> some View {
        if #available(iOS 26, macOS 26, *) { scrollEdgeEffectHidden(true, for: .bottom) } else { self }
    }
}
