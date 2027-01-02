#if os(iOS)
import SwiftUI
import TodoCore

/// Board and list of a project on the iPhone, laid out like the phone view of the web app (card 648EAA28):
/// `ProjectPage.svelte`, `ProjectBoard.svelte`, `TaskPanel.svelte` and `TaskLine.svelte`. iPad and Mac keep their own views.
struct PhoneProjectPage: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.projectActions) private var actions
    let project: Project
    let board: BoardModel
    @Binding var tab: ProjectTab
    @Binding var chatFull: Bool
    @Binding var showDeploy: Bool
    @Binding var showGroups: Bool
    @Binding var pendingDelete: PendingDelete?

    @State private var showDisplay = false
    @State private var showDescription = false
    @State private var renaming = false
    @State private var nameDraft = ""
    @State private var addingColumn = false
    @State private var columnDraft = ""

    private var prefs: ProjectDisplayPrefs { model.prefs(for: project.id) }
    private var isBoard: Bool { prefs.viewMode == .board }
    private var parent: Project? { model.projects.first { $0.id == project.parentID } }
    private var children: [Project] { model.projects.filter { $0.parentID == project.id } }

    var body: some View {
        Group {
            if tab == .chat {
                VStack(alignment: .leading, spacing: 0) {
                    if !chatFull { head.padding(.horizontal, 14) }
                    ProjectChatView(projectID: project.id, fullScreen: $chatFull)
                }
            } else if isBoard {
                VStack(alignment: .leading, spacing: 0) {
                    head.padding(.horizontal, 14)
                    PhoneBoard(board: board, showCompleted: prefs.showCompleted)
                }
                .padding(.bottom, 24)
                .phoneBoardScroll()
                .scrollDismissesKeyboard(.interactively)
            } else {
                // A real list, so the app's swipe actions (done, schedule, delete) stay.
                PhoneList(projectID: project.id, board: board, prefs: prefs) { head.padding(.horizontal, 14) }
            }
        }
        .foregroundStyle(PWA.text)
        .background(LinearGradient(colors: [PWA.deviceTop, PWA.deviceBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        // The head scrolls away while typing; without a filled bar its title shows between and behind the bar's buttons.
        .toolbarBackground(PWA.deviceTop, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $showDisplay) { displaySheet }
        .sheet(isPresented: $showDescription) { PhoneDescriptionSheet(project: project).environment(model) }
        .alert("pwa.project.rename", isPresented: $renaming) {
            TextField(accessible: "project.name", text: $nameDraft)
            Button("save") {
                let name = nameDraft.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty, name != project.name { Task { await model.renameProject(project, to: name) } }
            }
            Button("cancel", role: .cancel) {}
        }
        .alert("board.column.add", isPresented: $addingColumn) {
            TextField(accessible: "board.column.name", text: $columnDraft)
            Button("board.column.add") { let name = columnDraft; Task { await board.addColumn(name: name, model) } }
            Button("cancel", role: .cancel) {}
        }
    }

    // MARK: Head

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let parent {
                Button { model.selectedProjectID = parent.id } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                        Text(verbatim: parent.name).lineLimit(1)
                    }
                    .font(PWA.font(13, .medium, relativeTo: .footnote)).foregroundStyle(PWA.text2)
                    .tapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("pwa.project.toParent \(parent.name)"))
                .padding(.vertical, -8)
            }
            HStack(alignment: .center, spacing: 6) {
                Text(verbatim: project.name)
                    .font(.custom("TodolinoGeist-Light", size: 40, relativeTo: .largeTitle)).tracking(-1.4)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .onTapGesture { startRename() }
                    .accessibilityIdentifier("project.title")
                menu
            }
            .padding(.vertical, 3)
            PhoneSwitch(chosen: tab == .chat ? "chat" : prefs.viewMode.rawValue, unread: model.chatUnread?.unread(forProject: project.id) ?? 0) { picked in
                if picked == "chat" { tab = .chat; return }
                tab = .tasks
                model.setPrefs(ProjectPrefsPatch(view: picked), for: project.id)
            }
            .padding(.top, 8).padding(.bottom, 12)
        }
        .padding(.top, 4)
    }

    private func startRename() { nameDraft = project.name; renaming = true }

    /// The line the web app puts on top of this menu on the phone: how far the project is and what waits for the person.
    private var summary: String {
        let tasks = model.tasks.filter { $0.projectID == project.id }
        var parts: [String] = []
        if !tasks.isEmpty { parts.append(String(localized: "pwa.project.done \(tasks.filter(\.isDone).count) \(tasks.count)")) }
        if let mark = model.commandSummary?.attentionByProject[project.id], mark.count > 0 {
            let questions = mark.count - mark.reviews - mark.deploys
            if questions == mark.count { parts.append(String(localized: "pwa.project.questions \(mark.count)")) }
            else if mark.reviews == mark.count { parts.append(String(localized: "pwa.project.reviews \(mark.count)")) }
            else { parts.append(String(localized: "pwa.project.things \(mark.count)")) }
        }
        return parts.joined(separator: " · ")
    }

    private var menu: some View {
        Menu {
            Section(summary) {
                if model.mode(for: project.id) == .management {
                    Button { model.selection = .projectCommandCenter(project.id) } label: { Label("project.tab.overview", systemImage: "gauge.with.dots.needle.50percent") }
                        .accessibilityIdentifier("project.agents")
                }
                Button { showDeploy = true } label: { Label("project.tab.deploy", systemImage: "paperplane") }
                    .accessibilityIdentifier("project.tab.deploy")
            }
            Section {
                Button { showDisplay = true } label: { Label("pwa.project.display", systemImage: "slider.horizontal.3") }
                if isBoard && !board.unsupported {
                    Button { columnDraft = ""; addingColumn = true } label: { Label("board.column.add", systemImage: "rectangle.split.3x1") }
                }
            }
            Section {
                Button { actions.share(project) } label: { Label("project.share", systemImage: "person.badge.plus") }
                Button { showDescription = true } label: { Label("pwa.project.description", systemImage: "text.alignleft") }
            }
            Section {
                Button { Task { await model.toggleFavorite(project) } } label: {
                    Label(project.isFavorite ? "project.unfavorite" : "project.favorite", systemImage: project.isFavorite ? "star.slash" : "star")
                }
                Button { startRename() } label: { Label("pwa.project.rename", systemImage: "pencil") }
                Menu {
                    ForEach(Color.columnPalette, id: \.hex) { entry in
                        Button { Task { await model.setProjectColor(project, hex: entry.hex) } } label: { Label(LocalizedStringKey("color." + entry.name), systemImage: "circle.fill") }
                    }
                    Button { Task { await model.setProjectColor(project, hex: "") } } label: { Label("color.none", systemImage: "circle.slash") }
                } label: { Label("project.color", systemImage: "paintpalette") }
                Button { showGroups = true } label: { Label("project.groups", systemImage: "folder") }
            }
            Section {
                if !children.isEmpty {
                    Menu {
                        ForEach(children) { child in Button { model.selectedProjectID = child.id } label: { Text(verbatim: child.name) } }
                    } label: { Label("pwa.project.subprojects", systemImage: "folder.fill") }
                }
                Button { actions.addProject(project.id) } label: { Label("project.addSub", systemImage: "plus") }
                Button(role: .destructive) { pendingDelete = .project(project) } label: { Label("project.delete", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).foregroundStyle(PWA.text2)
                .frame(width: 32, height: 32).contentShape(Rectangle().inset(by: -6))
        }
        .menuStyle(.button).buttonStyle(.plain)
        .accessibilityLabel(Text("project.more"))
        .accessibilityIdentifier("project.more")
    }

    private var displaySheet: some View {
        NavigationStack {
            ScrollView { DisplayOptions(projectID: project.id, hasColumns: board.hasOwnColumns || isBoard) }
                .navigationTitle(Text("pwa.project.display"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { showDisplay = false } } }
        }
        .presentationDetents([.medium, .large])
        .environment(model).environment(meta).tint(.brandText)
    }
}

private struct PhoneDescriptionSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var text = ""

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(12)
                .accessibilityLabel(Text("project.descriptionPlaceholder"))
                .navigationTitle(Text("pwa.project.description"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("save") {
                            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            if value != (project.description ?? "") { Task { await model.updateProject(project, ProjectUpdate(description: value)) } }
                            dismiss()
                        }
                    }
                }
        }
        .tint(.brandText)
        .onAppear { text = project.description ?? "" }
    }
}

/// Board | Liste | Chat across the full width, the chosen one a raised key (`segmented.svelte`).
private struct PhoneSwitch: View {
    let chosen: String
    let unread: Int
    let pick: (String) -> Void
    private let options: [(id: String, title: LocalizedStringKey)] = [("board", "display.board"), ("list", "display.list"), ("chat", "chat.tab")]

    var body: some View {
        // Side by side like the web app as long as the three words fit, stacked only when they do not.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { keys }
            VStack(spacing: 0) { keys }
        }
        .padding(5)
        .pwaWell(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private var keys: some View {
        ForEach(options, id: \.id) { option in
            let on = option.id == chosen
            Button { pick(option.id) } label: {
                HStack(spacing: 4) {
                    Text(option.title).font(PWA.font(13.5, on ? .semibold : .medium, relativeTo: .footnote)).foregroundStyle(on ? PWA.text : PWA.text2)
                    if option.id == "chat", let n = ChatWording.newLabel(unread) { NewPill(text: n) }
                }
                .padding(.bottom, on ? 3 : 0)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                        shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                            .background(PWA.keyRim, in: shape.offset(y: 3))
                            .shadow(color: .black.opacity(0.2), radius: 4, y: 5)
                            .padding(.bottom, 3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityValue(Text(verbatim: option.id == "chat" ? ChatWording.newLabel(unread) ?? "" : ""))
            .accessibilityIdentifier(option.id == "chat" ? "project.tab.chat" : "project.view.\(option.id)")
        }
    }
}
#endif
