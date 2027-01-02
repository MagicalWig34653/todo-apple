#if os(iOS)
import SwiftUI
import TodoCore

/// The project list of the phone view (`TaskPanel.svelte` with `listLogic.ts`): groups with a small mono head, one card
/// per task and a quick-add line under each column.
struct PhoneList<Head: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    let projectID: UUID
    let board: BoardModel
    let prefs: ProjectDisplayPrefs
    @ViewBuilder let head: Head
    /// The add line being typed in, by its row id.
    @State private var typingIn: String?

    private struct Group: Identifiable {
        let id: String
        var title: String?
        var color: Color?
        var column: BoardColumn?
        let tasks: [TodoTask]
    }

    private var tasks: [TodoTask] {
        let mine = model.tasks.filter { $0.projectID == projectID && (prefs.showCompleted || !$0.isDone) }
        switch prefs.sortMode {
        case .manual: return mine
        case .title: return mine.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .due: return mine.sorted { due($0) ?? .distantFuture < due($1) ?? .distantFuture }
        case .priority: return mine.sorted { priority($0) > priority($1) }
        }
    }

    private func due(_ task: TodoTask) -> Date? { meta.planning(for: task.id)?.dueAt }
    private func priority(_ task: TodoTask) -> Int { meta.planning(for: task.id)?.priority ?? 0 }

    private var groups: [Group] {
        let all = tasks
        switch prefs.groupMode {
        case .column where board.hasOwnColumns:
            var placed: Set<UUID> = []
            var out = board.columns.filter(\.isReal).map { column -> Group in
                let order = Dictionary(uniqueKeysWithValues: column.tasks.enumerated().map { ($1.id, $0) })
                var members = all.filter { order[$0.id] != nil }
                if prefs.sortMode == .manual { members.sort { order[$0.id, default: 0] < order[$1.id, default: 0] } }
                placed.formUnion(members.map(\.id))
                return Group(id: column.stableID, title: column.name, color: Color(hex: column.color), column: column, tasks: members)
            }
            let loose = all.filter { !placed.contains($0.id) }
            if !loose.isEmpty { out.insert(Group(id: "none", title: String(localized: "board.unassigned"), tasks: loose), at: 0) }
            return out
        case .priority:
            return [3, 2, 1, 0].map { p in
                Group(id: "p\(p)", title: String(localized: String.LocalizationValue("priority." + String(p))), tasks: all.filter { priority($0) == p })
            }.filter { !$0.tasks.isEmpty }
        case .due:
            let start = DueFormat.startOfToday()
            let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
            let buckets: [(String, String.LocalizationValue, (Date?) -> Bool)] = [
                ("overdue", "pwa.list.overdue", { $0.map { $0 < start } ?? false }),
                ("today", "due.today", { $0.map { $0 >= start && $0 < end } ?? false }),
                ("later", "pwa.list.later", { $0.map { $0 >= end } ?? false }),
                ("none", "due.none", { $0 == nil }),
            ]
            return buckets.map { id, title, holds in Group(id: id, title: String(localized: title), tasks: all.filter { holds(due($0)) }) }
                .filter { !$0.tasks.isEmpty }
        default:
            return [Group(id: "all", column: board.columns.first, tasks: all)]
        }
    }

    var body: some View {
        let groups = groups
        ScrollViewReader { proxy in
            list(groups)
                // The list only brings the text itself above the keyboard; the whole line has to be there.
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in reveal(proxy) }
                .onChange(of: typingIn) { _, _ in reveal(proxy) }
                .onChange(of: groups.map(\.tasks.count)) { _, _ in reveal(proxy) }
        }
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        guard let typingIn else { return }
        // One turn later the row is laid out where it belongs.
        Task { @MainActor in withAnimation { proxy.scrollTo(typingIn, anchor: .bottom) } }
    }

    private func list(_ groups: [Group]) -> some View {
        List {
            head.phoneRow(top: 0, bottom: 0, side: 0)
            if groups.allSatisfy({ $0.tasks.isEmpty }) && !board.hasOwnColumns {
                VStack(spacing: 8) {
                    Image(systemName: "checklist").font(.title2).foregroundStyle(PWA.muted).accessibilityHidden(true)
                    Text("project.empty").font(PWA.font(16, .semibold))
                    Text("project.emptyHint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).multilineTextAlignment(.center)
                }
                .padding(24).frame(maxWidth: .infinity).pwaModule()
                .accessibilityElement(children: .combine)
                .phoneRow()
            }
            ForEach(groups) { group in
                if let title = group.title {
                    HStack(spacing: 8) {
                        if let color = group.color { Circle().fill(color).frame(width: 10, height: 10).accessibilityHidden(true) }
                        Text(verbatim: "\(title) \(group.tasks.count)").font(PWA.mono(12)).tracking(0.48).foregroundStyle(PWA.muted)
                    }
                    .accessibilityAddTraits(.isHeader)
                    .phoneRow(top: 12, bottom: 4)
                }
                ForEach(group.tasks) { task in
                    PhoneTaskLine(task: task).phoneRow()
                }
                if group.column != nil || (group.id == "all" && !board.hasOwnColumns) {
                    let line = "add-\(group.id)"
                    PhoneAddLine(board: board, column: group.column, line: line, typingIn: $typingIn).phoneRow(bottom: 8).id(line)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollDismissesKeyboard(.interactively)
    }
}

private extension View {
    /// A list row without the list's own ground and lines, 14 points from the screen edges like the web page.
    func phoneRow(top: CGFloat = 4, bottom: CGFloat = 4, side: CGFloat = 14) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: side, bottom: bottom, trailing: side))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

private struct PhoneAddLine: View {
    @Environment(AppModel.self) private var model
    let board: BoardModel
    let column: BoardColumn?
    let line: String
    @Binding var typingIn: String?
    @State private var draft = ""
    @FocusState private var focus: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").foregroundStyle(PWA.text2).frame(width: 16).accessibilityHidden(true)
            TextField("", text: $draft, prompt: Text("board.task.add").foregroundStyle(PWA.muted))
                .font(PWA.font(14, relativeTo: .subheadline)).focused($focus).submitLabel(.done)
                .padding(.horizontal, 14).frame(minHeight: 40)
                .pwaWell(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityLabel(Text("board.task.add"))
                .accessibilityIdentifier("list.addTask")
                .onChange(of: focus) { _, on in
                    if on { typingIn = line } else if typingIn == line { typingIn = nil }
                }
                .onSubmit {
                    let title = draft.trimmingCharacters(in: .whitespaces)
                    guard !title.isEmpty else { return }
                    draft = ""
                    focus = true
                    Task {
                        if let column { await board.addTask(title: title, in: column, model) }
                        else { _ = await model.createTask(projectID: board.projectID, title: title) }
                    }
                }
        }
    }
}

/// `TaskLine.svelte` as the project list shows it: check mark, title with state, planning chips and a short description.
private struct PhoneTaskLine: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.undoManager) private var undoManager
    let task: TodoTask
    @State private var pendingDelete: PendingDelete?
    @State private var scheduling = false
    @ScaledMetric(relativeTo: .subheadline) private var mark: CGFloat = 20

    private var planning: PlanningData? { meta.planning(for: task.id) }
    private var late: Bool { !task.isDone && planning?.dueAt.map { $0 < Date() } == true }
    private var shareText: String { task.description.isEmpty ? task.title : task.title + "\n" + task.description }
    private var hasChips: Bool {
        guard let planning else { return false }
        return planning.priority > 0 || planning.dueAt != nil || planning.plannedAt != nil || planning.recurrence != nil || !planning.reminders.isEmpty
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { toggle() } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: min(mark, 30), weight: .light))
                    .foregroundStyle(task.isDone ? PWA.tickOn : PWA.text2)
                    .contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(task.isDone ? "task.markOpen" : "task.markDone"))
            Button { model.path = [task] } label: { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: task.title))
                .accessibilityValue(Text(verbatim: spoken))
                .accessibilityAddTraits(.isButton)
            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).foregroundStyle(PWA.text2)
                    .frame(width: 24, height: mark).contentShape(Rectangle().inset(by: -10))
            }
            .menuStyle(.button).buttonStyle(.plain)
            .accessibilityLabel(Text("pwa.task.more \(task.title)"))
            .accessibilityIdentifier("task.more")
        }
        .padding(12)
        .pwaModule(radius: 19)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: task.isDone ? "arrow.uturn.backward" : "checkmark") }.tint(Color.tileGreen)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // No destructive role: the list would animate the row away before the question is answered.
            Button { pendingDelete = .task(task) } label: { Label("task.delete", systemImage: "trash") }.tint(.red)
            Button { scheduling = true } label: { Label("task.schedule", systemImage: "calendar") }.tint(Color.tileOrange)
        }
        .deleteConfirmation($pendingDelete)
        .confirmationDialog("task.schedule", isPresented: $scheduling) {
            ForEach(DuePreset.allCases) { preset in
                Button(preset.title) { Task { await meta.schedule(task, to: preset.date, model) } }
            }
            Button("due.none", role: .destructive) { Task { await meta.schedule(task, to: nil, model) } }
            Button("cancel", role: .cancel) {}
        }
        .contextMenu { actions }
        .draggable(BoardDrag(kind: .task, id: task.id))
        .task(id: task.id) { await model.prefetch(task.id) }
    }

    /// The same entries behind the card's "…" (as in the web app) and behind a long press.
    @ViewBuilder private var actions: some View {
        Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: "checkmark.circle") }
        Button { model.path = [task] } label: { Label("task.open", systemImage: "arrow.up.forward.square") }
        Menu {
            ForEach(DuePreset.allCases) { preset in
                Button { Task { await meta.schedule(task, to: preset.date, model) } } label: { Label(preset.title, systemImage: preset.icon) }
            }
            Button(role: .destructive) { Task { await meta.schedule(task, to: nil, model) } } label: { Label("due.none", systemImage: "calendar.badge.minus") }
        } label: { Label("task.schedule", systemImage: "calendar") }
        Menu {
            ForEach([3, 2, 1, 0], id: \.self) { p in
                Button { Task { await meta.setPriority(task, to: p, model) } } label: { Label(TaskRow.priorityName(p), systemImage: (planning?.priority ?? 0) == p ? "checkmark" : "flag.fill") }
            }
        } label: { Label("task.priority", systemImage: "flag") }
        ShareLink(item: shareText) { Label("task.share", systemImage: "square.and.arrow.up") }
        Button(role: .destructive) { pendingDelete = .task(task) } label: { Label("task.delete", systemImage: "trash") }
}

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: task.title).font(PWA.font(14, .medium, relativeTo: .subheadline))
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? PWA.muted : PWA.text)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let assignee = task.assigneeID { PhoneAvatar(id: assignee, projectID: task.projectID) }
            }
            if task.status == "in_progress" || task.status == "in_review" {
                HStack(spacing: 6) {
                    Image(systemName: task.status == "in_review" ? "questionmark.circle" : "circle.lefthalf.filled").accessibilityHidden(true)
                    Text(LocalizedStringKey("status." + task.status))
                }
                .font(PWA.font(12, .medium, relativeTo: .caption)).foregroundStyle(PWA.color(0x6e4400, 0xffc81f))
            }
            if let planning, hasChips {
                FlowLayout(spacing: 6) {
                    if planning.priority > 0 { PhoneChip(symbol: "flag", text: String(localized: String.LocalizationValue("priority." + String(planning.priority))), tint: planning.priority == 3 ? PWA.bad : nil, mono: true) }
                    if let due = planning.dueAt {
                        PhoneChip(symbol: late ? "exclamationmark.triangle" : "clock", text: String(localized: "pwa.chip.due \(Self.when(due))"), tint: late ? PWA.bad : nil, mono: true)
                    }
                    if let planned = planning.plannedAt { PhoneChip(symbol: "calendar", text: String(localized: "pwa.chip.planned \(Self.when(planned))"), mono: true) }
                    if planning.recurrence != nil { PhoneChip(symbol: "repeat", text: String(localized: "pwa.chip.recurrence"), mono: true) }
                    if !planning.reminders.isEmpty { PhoneChip(symbol: "bell", text: String(planning.reminders.count), mono: true) }
                }
                .padding(.top, 4)
            }
            let description = task.description.trimmingCharacters(in: .whitespacesAndNewlines)
            if !description.isEmpty {
                Text(verbatim: description).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
        }
        .contentShape(Rectangle())
    }

    private static func when(_ date: Date) -> String {
        date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().hour().minute())
    }

    private var spoken: String {
        var parts: [String] = []
        if task.isDone { parts.append(String(localized: "a11y.done")) }
        if let agent = meta.agentState(for: task) { parts.append(LanePresentation.name(agent.rawValue)) }
        if let p = planning?.priority, p > 0 { parts.append(TaskRow.priorityText(p)) }
        if let due = planning?.dueAt { parts.append(String(localized: "a11y.due \(DueFormat.text(due))")) }
        if !task.description.isEmpty { parts.append(task.description) }
        return parts.joined(separator: ", ")
    }

    private func toggle() {
        if task.isDone { Haptics.tap() } else { Haptics.check() }
        model.setDone(task.id, !task.isDone, undoManager: undoManager)
    }
}
#endif
