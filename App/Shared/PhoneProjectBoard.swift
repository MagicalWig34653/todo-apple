#if os(iOS)
import SwiftUI
import TodoCore

/// Two columns side by side (`ProjectBoard.svelte` below the menu breakpoint): a dark count screen heads each column, a
/// tap on it opens the column menu, a long press on a card the card menu.
struct PhoneBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let board: BoardModel
    let showCompleted: Bool

    /// The web app's `calc(50vw - 20px)`; with accessibility text sizes one column fills the screen.
    private func width(_ available: CGFloat) -> CGFloat {
        typeSize.isAccessibilitySize ? available - 40 : available / 2 - 20
    }

    var body: some View {
        if !board.isLoaded {
            BoardSkeleton(columnWidth: width)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if !board.hasOwnColumns && !board.unsupported { statusHint }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(board.columns, id: \.stableID) { column in
                            PhoneLane(board: board, column: column, showCompleted: showCompleted)
                                .containerRelativeFrame(.horizontal) { available, _ in width(available) }
                        }
                    }
                    .padding(.top, 4).padding(.bottom, 16)
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 14, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .accessibilityIdentifier("board")
            }
        }
    }

    private var statusHint: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("pwa.board.statusTitle").font(PWA.font(14, .medium, relativeTo: .subheadline))
            Text("pwa.board.statusHint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button("board.column.template") { Task { await board.applyStatusTemplate(model) } }
                .buttonStyle(PWAKey(primary: true, height: 40, fill: false))
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .padding(.horizontal, 14)
    }
}

private struct PhoneLane: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    let board: BoardModel
    let column: BoardColumn
    let showCompleted: Bool
    @State private var adding = false
    @State private var draft = ""
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var targeted = false
    @FocusState private var focus: Bool

    private var tasks: [TodoTask] { showCompleted || column.isDone ? column.tasks : column.tasks.filter { !$0.isDone } }
    private var name: String { BoardModel.isUnassigned(column) ? String(localized: "board.unassigned") : column.name }
    private var realColumns: [BoardColumn] { board.columns.filter(\.isReal) }
    /// The dots take the signal colour as soon as something in the column is being worked on.
    private var tone: Color {
        if column.isDone { return PhoneScreen.ink2 }
        return tasks.contains { $0.status == "in_progress" } ? PWA.signal : PhoneScreen.ink
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            screen
            ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                PhoneBoardCard(task: task, board: board, column: column, visible: tasks)
                    .draggable(BoardDrag(kind: .task, id: task.id))
                    .dropDestination(for: BoardDrag.self) { items, _ in
                        guard let drag = items.first, drag.kind == .task, drag.id != task.id else { return false }
                        let from = column.tasks.firstIndex { $0.id == drag.id }
                        let target = column.tasks.firstIndex { $0.id == task.id } ?? index
                        let final = (from.map { $0 < target } ?? false) ? target - 1 : target
                        Task { await board.move(taskID: drag.id, to: column, index: final, model) }
                        return true
                    }
            }
            if board.columns.allSatisfy(\.tasks.isEmpty) && column.stableID == board.columns.first?.stableID && !adding {
                Button("pwa.board.firstTask") { startAdding() }.buttonStyle(PWAKey(primary: true, height: 44))
            } else if tasks.isEmpty && !adding {
                Text("pwa.board.empty").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.text2).padding(.horizontal, 4)
            }
            if adding { addLine }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .background(targeted ? PWA.signal.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .dropDestination(for: BoardDrag.self) { items, _ in
            guard let drag = items.first else { return false }
            switch drag.kind {
            case .task:
                Task { await board.move(taskID: drag.id, to: column, index: nil, model) }
            case .column:
                guard column.isReal else { return false }
                Task { await board.moveColumn(drag.id, before: column, model) }
            case .project:
                return false
            }
            return true
        } isTargeted: { targeted = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: name))
        .alert("board.column.rename", isPresented: $renaming) {
            TextField(accessible: "board.column.name", text: $renameText)
            Button("save") { Task { await board.update(column, name: renameText, model) } }
            Button("cancel", role: .cancel) {}
        }
        .confirmationDialog("board.column.deleteConfirm", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("board.column.delete", role: .destructive) { Task { await board.delete(column, model) } }
            Button("cancel", role: .cancel) {}
        } message: { Text("board.column.deleteHint") }
    }

    @ViewBuilder private var screen: some View {
        let count = PhoneScreen(name: name, color: Color(hex: column.color), count: tasks.count, tone: tone)
        if let id = column.id, column.isReal {
            Menu {
                Button { startAdding() } label: { Label("board.task.add", systemImage: "plus") }
                Button { renameText = column.name; renaming = true } label: { Label("board.column.rename", systemImage: "pencil") }
                Button { Task { await board.update(column, isDone: !column.isDone, model) } } label: {
                    Label(column.isDone ? "board.column.notDone" : "board.column.isDone", systemImage: "checkmark")
                }
                Button { shift(-1) } label: { Label("pwa.board.moveLeft", systemImage: "arrow.left") }
                    .disabled(realColumns.first?.id == id)
                Button { shift(1) } label: { Label("pwa.board.moveRight", systemImage: "arrow.right") }
                    .disabled(realColumns.last?.id == id)
                Menu {
                    ForEach(Color.columnPalette, id: \.hex) { entry in
                        Button { Task { await board.update(column, color: entry.hex, model) } } label: { Label(LocalizedStringKey("color." + entry.name), systemImage: "circle.fill") }
                    }
                    Button { Task { await board.update(column, color: "", model) } } label: { Label("color.none", systemImage: "circle.slash") }
                } label: { Label("board.column.color", systemImage: "paintpalette") }
                Divider()
                Button(role: .destructive) { confirmDelete = true } label: { Label("board.column.delete", systemImage: "trash") }
            } label: { count }
            .menuStyle(.button).buttonStyle(.plain)
            .draggable(BoardDrag(kind: .column, id: id))
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(Text("a11y.board.cards \(tasks.count)"))
            .accessibilityHint(Text("board.column.menu"))
            .accessibilityIdentifier("column.menu")
        } else if board.hasOwnColumns || !board.unsupported {
            Button { startAdding() } label: { count }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityValue(Text("a11y.board.cards \(tasks.count)"))
                .accessibilityHint(Text("board.task.add"))
        } else {
            count.accessibilityElement(children: .combine)
        }
    }

    private func shift(_ step: Int) {
        guard let index = board.columns.firstIndex(where: { $0.stableID == column.stableID }) else { return }
        Task { await board.update(column, index: index + step, model) }
    }

    private func startAdding() { adding = true; focus = true }

    private var addLine: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus").foregroundStyle(PWA.text2).accessibilityHidden(true)
            TextField("", text: $draft, prompt: Text("pwa.board.newTask").foregroundStyle(PWA.muted))
                .font(PWA.font(15)).focused($focus).submitLabel(.done)
                .accessibilityLabel(Text("quickAdd.title"))
                .accessibilityIdentifier("board.addTask")
                .onSubmit {
                    let title = draft
                    draft = ""
                    if title.trimmingCharacters(in: .whitespaces).isEmpty { adding = false; return }
                    focus = true
                    Task { await board.addTask(title: title, in: column, model) }
                }
                .onChange(of: focus) { _, focused in if !focused && draft.isEmpty { adding = false } }
        }
        .padding(.horizontal, 10).frame(minHeight: 44)
        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: AddLineBottomKey.self, value: focus ? proxy.frame(in: .named(AddLineBottomKey.space)).maxY : nil)
            }
        }
    }
}

/// Where the focused add line ends, measured in the board page's content.
private struct AddLineBottomKey: PreferenceKey {
    static let space = "phoneBoardPage"
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// Keeps the focused add line above the keyboard. The line sits in a column inside the sideways scroll view, so the system
/// only looks at that one and leaves the page where it is. A marker at the line's height, outside of it, is scrolled to instead.
private struct PhoneBoardKeyboardScroll: ViewModifier {
    private static let marker = "addLineMarker"
    @State private var lineBottom: CGFloat?

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
                    .overlay(alignment: .top) {
                        if let lineBottom {
                            VStack(spacing: 0) {
                                Color.clear.frame(height: lineBottom)
                                Color.clear.frame(height: 12).id(Self.marker)
                            }
                            .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .coordinateSpace(name: AddLineBottomKey.space)
            }
            .onPreferenceChange(AddLineBottomKey.self) { lineBottom = $0 }
            // The first time the keyboard is not there yet when the line gets the focus; later the line moves under it.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in reveal(proxy) }
            .onChange(of: lineBottom) { _, _ in reveal(proxy) }
        }
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        guard lineBottom != nil else { return }
        // One turn later the marker is laid out at its new height.
        Task { @MainActor in withAnimation { proxy.scrollTo(Self.marker, anchor: .bottom) } }
    }
}

extension View {
    /// The vertical scroll view of the board page.
    func phoneBoardScroll() -> some View { modifier(PhoneBoardKeyboardScroll()) }
}

/// `count-screen.svelte` on the phone: a small dark screen set into a rim, with name, count and the count as dots.
private struct PhoneScreen: View {
    static var ink: Color { PWA.color(0xf3f3f1, 0xf3f3f1) }
    static var ink2: Color { PWA.color(0xa9aaad, 0xa9aaad) }

    let name: String
    let color: Color?
    let count: Int
    let tone: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let color { Circle().fill(color).frame(width: 10, height: 10).accessibilityHidden(true) }
                Text(verbatim: name).font(PWA.mono(12)).foregroundStyle(Self.ink2).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 20)
            HStack(alignment: .bottom) {
                Text(verbatim: "\(count)").font(.custom("TodolinoGeist-ExtraLight", size: 44, relativeTo: .largeTitle)).tracking(-2.2)
                    .monospacedDigit().foregroundStyle(Self.ink).lineLimit(1).fixedSize()
                Spacer(minLength: 8)
                dots
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .background(LinearGradient(colors: [PWA.color(0x17181a, 0x17181a), PWA.color(0x0a0b0c, 0x0a0b0c)], startPoint: .top, endPoint: .center),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .padding(5)
        .pwaWell(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// Six columns of three dots, filled from the bottom left.
    private var dots: some View {
        Canvas { context, _ in
            for x in 0..<6 {
                for y in 0..<3 {
                    let on = x * 3 + y < count
                    let r: CGFloat = on ? 4.3 : 1
                    let center = CGPoint(x: 6 + CGFloat(x) * 11.5, y: 28 - CGFloat(y) * 11)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(on ? tone : PWA.color(0x5d5e63, 0x5d5e63)))
                }
            }
        }
        .frame(width: 70, height: 34)
        .accessibilityHidden(true)
    }
}

private struct PhoneBoardCard: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.undoManager) private var undoManager
    let task: TodoTask
    let board: BoardModel
    let column: BoardColumn
    let visible: [TodoTask]
    @State private var pendingDelete: PendingDelete?

    private var planning: PlanningData? { meta.planning(for: task.id) }
    private var labels: [TaskLabel] { meta.labels(for: task.id) }
    private var agent: TaskAgentState? { meta.agentState(for: task) }
    private var late: Bool { !task.isDone && planning?.dueAt.map { DueFormat.style($0) == .overdue } == true }
    private var percent: Int { task.isDone ? 100 : meta.cardPercent[task.id] ?? 0 }
    private var targets: [BoardColumn] { board.columns.filter { $0.stableID != column.stableID } }

    var body: some View {
        Button { model.path = [task] } label: { face }
            .buttonStyle(.plain)
            .deleteConfirmation($pendingDelete)
            .contextMenu { actions }
            .task(id: task.id) { await model.prefetch(task.id) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: task.title))
            .accessibilityValue(Text(verbatim: spoken))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.path = [task] }
            .accessibilityAction(named: Text(task.isDone ? "task.markOpen" : "task.markDone")) { toggle() }
            .accessibilityActions {
                ForEach(targets, id: \.stableID) { target in
                    Button { move(to: target) } label: { Text("board.moveTo \(Self.name(target))") }
                }
                Button("task.delete") { pendingDelete = .task(task) }
            }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(verbatim: task.title).font(PWA.font(15, .semibold, relativeTo: .subheadline))
                .foregroundStyle(task.isDone ? PWA.text2 : PWA.text)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if planning?.dueAt != nil || percent > 0 || task.assigneeID != nil || planning?.recurrence != nil {
                FlowLayout(spacing: 6) {
                    if let due = planning?.dueAt {
                        PhoneChip(symbol: late ? "exclamationmark.triangle" : nil, text: Self.cardDate(due), tint: late ? PWA.bad : nil, mono: true)
                    }
                    if planning?.recurrence != nil { Image(systemName: "repeat").font(.caption).foregroundStyle(PWA.text2) }
                    if let assignee = task.assigneeID { PhoneAvatar(id: assignee, projectID: task.projectID) }
                    if percent > 0 { PhoneTicks(percent: percent) }
                }
            }
            if !labels.isEmpty {
                FlowLayout(spacing: 6) { ForEach(labels) { PhoneChip(symbol: "tag", text: $0.name) } }
            }
            if agent == .question {
                Label("pwa.board.waitsForYou", systemImage: "questionmark.bubble").font(PWA.font(13, .semibold, relativeTo: .footnote))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .pwaModule(radius: 16, hatched: agent == .review)
        .overlay {
            if agent == .question || late {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(agent == .question ? PWA.signal : PWA.color(0xa30f22, 0xd4213a), lineWidth: 2)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private var actions: some View {
        Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: "checkmark") }
        Button { model.path = [task] } label: { Label("task.open", systemImage: "arrow.up.forward.square") }
        if column.isReal {
            Button { step(-1) } label: { Label("pwa.board.moveUp", systemImage: "arrow.up") }.disabled(visible.first?.id == task.id)
            Button { step(1) } label: { Label("pwa.board.moveDown", systemImage: "arrow.down") }.disabled(visible.last?.id == task.id)
        }
        Menu {
            ForEach(targets, id: \.stableID) { target in
                Button { move(to: target) } label: { Text(verbatim: Self.name(target)) }
            }
        } label: { Label("board.moveToColumn", systemImage: "arrow.left.arrow.right") }
        Button(role: .destructive) { pendingDelete = .task(task) } label: { Label("task.delete", systemImage: "trash") }
    }

    /// `cardDate` in `boardLogic.ts`: "Heute", else day and month, the year only for a far date in another year.
    private static func cardDate(_ date: Date, now: Date = Date()) -> String {
        if Calendar.current.isDateInToday(date) { return String(localized: "due.today") }
        let far = !Calendar.current.isDate(date, equalTo: now, toGranularity: .year) && abs(date.timeIntervalSince(now)) > 183 * 86_400
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return date.formatted(far ? style.year() : style)
    }

    private var spoken: String {
        var parts: [String] = []
        if task.isDone { parts.append(String(localized: "a11y.done")) }
        if let agent { parts.append(LanePresentation.name(agent.rawValue)) }
        if let due = planning?.dueAt { parts.append(String(localized: "a11y.due \(DueFormat.text(due))")) }
        if percent > 0 { parts.append("\(percent) %") }
        if !labels.isEmpty { parts.append(labels.map(\.name).joined(separator: ", ")) }
        return parts.joined(separator: ", ")
    }

    private static func name(_ c: BoardColumn) -> String { BoardModel.isUnassigned(c) ? String(localized: "board.unassigned") : c.name }
    private func toggle() { Haptics.check(); model.setDone(task.id, !task.isDone, undoManager: undoManager) }
    private func move(to target: BoardColumn) { Haptics.select(); Task { await board.move(taskID: task.id, to: target, index: nil, model) } }
    private func step(_ delta: Int) {
        guard let index = column.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        Haptics.select()
        Task { await board.move(taskID: task.id, to: column, index: index + delta, model) }
    }
}

/// A small chip on a card or row (`badge.svelte`, variant `chip`).
struct PhoneChip: View {
    var symbol: String?
    let text: String
    var tint: Color?
    var mono = false

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11)).accessibilityHidden(true) }
            Text(verbatim: text).font(mono ? PWA.mono(12) : PWA.font(12, relativeTo: .caption))
        }
        .foregroundStyle(tint ?? PWA.muted)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(PWA.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The responsible person as initials in a circle (`AssigneeChip.svelte`).
struct PhoneAvatar: View {
    @Environment(AppModel.self) private var app
    let id: UUID
    let projectID: UUID

    var body: some View {
        let name = app.directory.label(id, serverName: nil, projectID: projectID, me: app.user)
        let initials = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
        Text(verbatim: initials).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            .frame(width: 22, height: 22).background(PWA.color(0x37307a, 0x4a4296), in: Circle())
            .accessibilityLabel(Text("assign.for \(name)"))
    }
}

/// `ticks.svelte` with the eight steps a phone card has.
private struct PhoneTicks: View {
    let percent: Int
    var body: some View {
        let filled = Int((Double(percent) / 100 * 8).rounded())
        HStack(spacing: 3) {
            ForEach(0..<8, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(i < filled ? PWA.tickOn : PWA.dotOff).frame(width: 4, height: i < filled ? 18 : 17)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("\(percent) %"))
    }
}
#endif
