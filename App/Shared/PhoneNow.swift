#if os(iOS)
import SwiftUI
import TodoCore

/// "Jetzt" of the web app's phone view (`NowView.svelte`, card 0D43EA32): seats first, then the four numbers, what runs,
/// waits and finished, and the projects folded away. Data and actions are those of `OverviewNowView`; only the iPhone
/// draws it this way.
struct PhoneNowPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: OverviewNowModel
    @State private var seats = PhoneSeatsModel()
    @State private var openedDeploy: WaitingDeploy?
    @State private var allWaiting = false

    /// Rows of "Wartet auf dich" before "Alle anzeigen".
    private static let waitingShown = 5

    init() {
        let model: OverviewNowModel
        #if DEBUG
        model = OverviewNowModel.debugStub() ?? OverviewNowModel()
        #else
        model = OverviewNowModel()
        #endif
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heading
                    PhoneSeats(model: seats, open: openCard)
                    Rectangle().fill(PWA.line).frame(height: 1).accessibilityHidden(true)
                    WaitingDeploysSection(items: app.waitingDeploys(), opened: $openedDeploy)
                    content { id in withAnimation { scroll.scrollTo(id, anchor: .top) } }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(PWA.text)
                .font(PWA.font(15))
                .environment(\.pwaLook, true)
            }
        }
        .background(Color.canvas)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await refresh() }
        .task { await refresh() }
        .task { await app.refreshCommandSummary() }
        .onAppear { model.foldedByDefault = true }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
        .waitingDeploySheet($openedDeploy)
        .accessibilityIdentifier("now.screen")
    }

    private func refresh() async {
        model.foldedByDefault = true
        LiveHub.shared.subscribe(seats) { [weak seats, weak app] in
            guard let seats, let app else { return }
            await seats.load(app)
        }
        async let overview: Void = model.refresh(app)
        async let report: Void = seats.load(app)
        _ = await (overview, report)
    }

    // MARK: Heading

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) { title; Spacer(minLength: 0); live }
            VStack(alignment: .leading, spacing: 8) { title; live }
        }
    }

    private var title: some View {
        Text("now.title")
            .font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var live: some View {
        if let at = model.fetchedAt, model.data != nil {
            VStack(alignment: .trailing, spacing: 4) {
                Label("now.live", systemImage: "dot.radiowaves.left.and.right")
                    .font(PWA.mono(12)).foregroundStyle(PWA.color(0x0c5c30, 0x33b06c))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(PWA.color(0x17834a, 0x33b06c).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("now.asOf \(at.formatted(date: .numeric, time: .shortened))")
                    .font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted).monospacedDigit()
            }
        }
    }

    // MARK: Content

    @ViewBuilder private func content(jump: @escaping (String) -> Void) -> some View {
        if model.unsupported {
            EmptyState(symbol: "exclamationmark.triangle", title: "now.unsupported", message: "now.unsupportedHint")
                .accessibilityIdentifier("now.unsupported")
        } else if model.data == nil {
            if model.loadFailed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("now.error").font(PWA.font(14, relativeTo: .subheadline))
                    Button("now.retry") { Task { await refresh() } }.buttonStyle(PWAKey(fill: false))
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
            } else {
                ProgressView("now.loading").frame(maxWidth: .infinity).padding(.top, 24)
            }
        } else if model.isEmpty {
            EmptyState(symbol: "moon.zzz", title: "now.empty", message: "now.emptyHint", tint: .tileBlue)
                .accessibilityIdentifier("now.empty")
        } else {
            if model.loadFailed {
                Text("now.errorStale").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.bad)
            }
            if let block = model.data?.now {
                blockViews(block, jump: jump)
            }
            projects(model.groups, hasBlock: model.data?.now != nil)
        }
    }

    // MARK: Block

    private var now: Date { model.now }

    @ViewBuilder private func blockViews(_ block: NowBlock, jump: @escaping (String) -> Void) -> some View {
        let waiting = block.waiting.filter { !app.isSettled($0.id) }
        let waitingCount = block.counts.waiting - (block.waiting.count - waiting.count)
        // Like the web app: the newest five, the tile counts all of the window.
        let done = Array(block.recentlyDone.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }.prefix(5))
        PhoneNowTiles(tiles: [
            .init(id: "waiting", count: waitingCount, label: "now.block.waiting", symbol: "hourglass"),
            .init(id: "running", count: block.counts.running, label: "now.block.running", symbol: "waveform.path.ecg"),
            .init(id: "done", count: block.counts.recentlyDone, label: "now.block.done", symbol: "checkmark.circle"),
            .init(id: "silent", count: block.counts.silent, label: "now.tile.silent", symbol: "moon"),
        ], pick: { id in
            if id == "silent" { model.silentExpanded = true }
            jump(id)
        })

        VStack(alignment: .leading, spacing: 8) {
            label("now.block.running", count: block.counts.running)
            if block.running.isEmpty {
                Text("now.block.runningEmpty").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                    .accessibilityIdentifier("now.block.running.empty")
            }
            ForEach(block.running) { PhoneNowActive(item: $0, now: now, muted: false, identifier: "now.block.running.item", open: openTask) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("now.block.running")
        .id("running")

        if !waiting.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                label("now.block.waiting", count: waitingCount)
                let shown = allWaiting ? waiting : Array(waiting.prefix(Self.waitingShown))
                VStack(spacing: 0) {
                    ForEach(shown) { item in
                        PhoneNowWaiting(item: item, now: now, open: openTask)
                        if item.id != shown.last?.id { Rectangle().fill(PWA.line).frame(height: 1) }
                    }
                }
                .pwaModule()
                if waiting.count > Self.waitingShown {
                    Button(allWaiting ? "now.waiting.less" : "now.waiting.all \(waiting.count)") { allWaiting.toggle() }
                        .buttonStyle(PhoneLinkStyle()).frame(maxWidth: .infinity)
                        .accessibilityIdentifier("now.waiting.all")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("now.block.waiting")
            .id("waiting")
        }

        if !block.recentlyDone.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                PWAFlow(spacing: 6) {
                    label("now.block.done", count: nil)
                    (block.counts.recentlyDone > done.count
                        ? Text("now.block.doneHint") + Text(verbatim: " · ") + Text("now.block.doneShown \(done.count) \(block.counts.recentlyDone)")
                        : Text("now.block.doneHint"))
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                VStack(spacing: 0) {
                    ForEach(done) { item in
                        PhoneNowDone(item: item, now: now, open: openTask)
                        if item.id != done.last?.id { Rectangle().fill(PWA.line).frame(height: 1) }
                    }
                }
                .padding(.horizontal, 14).pwaModule()
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("now.block.done")
            .id("done")
        }

        if block.counts.silent > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.snappy) { model.silentExpanded.toggle() } } label: {
                    HStack(spacing: 8) {
                        label("now.block.silent \(block.counts.silent)", count: nil)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(PWA.muted)
                            .rotationEffect(.degrees(model.silentExpanded ? 90 : 0)).accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(Text(model.silentExpanded ? "now.block.expanded" : "now.block.collapsed"))
                .accessibilityIdentifier("now.block.silent")
                if model.silentExpanded {
                    Text("now.block.silentHint").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                    ForEach(block.silent) { PhoneNowActive(item: $0, now: now, muted: true, identifier: "now.block.silent.item", open: openTask) }
                }
            }
            .id("silent")
        }
    }

    private func label(_ title: LocalizedStringKey, count: Int?) -> some View {
        HStack(spacing: 4) {
            PWALabel(text: Text(title))
            if let count, count > 0 { PWALabel(text: Text(verbatim: "(\(count))")) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Projects

    @ViewBuilder private func projects(_ groups: OverviewGroups, hasBlock: Bool) -> some View {
        let active = groups.waiting + groups.active
        if !active.isEmpty || !groups.quiet.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if hasBlock { label("now.block.projects", count: nil) }
                ForEach(active) { card($0, groups.waiting.contains($0) ? .waiting : .active) }
                if !groups.quiet.isEmpty {
                    label("now.quiet \(groups.quiet.count)", count: nil).padding(.top, 12)
                    ForEach(groups.quiet) { card($0, .quiet) }
                }
            }
        }
    }

    private func card(_ project: OverviewProject, _ category: OverviewNowModel.Category) -> some View {
        PhoneNowProject(project: project, now: now, color: app.projectColor(project.projectID),
                        isExpanded: Binding(get: { model.isExpanded(project.projectID, category) },
                                            set: { model.setExpanded($0, project.projectID, category) }),
                        open: { openTask($0, project.projectID, project.title(of: $0) ?? "") })
    }

    // MARK: Opening

    /// Antworten / Ansehen: the existing task detail.
    private func openTask(_ taskID: UUID, _ projectID: UUID, _ title: String) {
        let known = app.tasks.first { $0.id == taskID }
        app.path = [known ?? TodoTask(id: taskID, projectID: projectID, title: title)]
    }

    private func openCard(_ taskID: UUID, _ projectID: UUID, _ title: String) { openTask(taskID, projectID, title) }
}

// MARK: Tiles

private struct PhoneNowTiles: View {
    struct Tile: Identifiable { let id: String; let count: Int; let label: LocalizedStringKey; let symbol: String }
    let tiles: [Tile]
    let pick: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(tiles) { tile in
                if tile.count > 0 {
                    Button { pick(tile.id) } label: { face(tile).pwaModule() }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("now.tile.\(tile.id)")
                } else {
                    face(tile).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityIdentifier("now.tile.\(tile.id)")
                }
            }
        }
    }

    private func face(_ tile: Tile) -> some View {
        let calm = tile.count == 0
        let signal = tile.id == "waiting" && !calm
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: String(tile.count))
                    .font(PWA.font(36, relativeTo: .largeTitle).weight(.ultraLight)).monospacedDigit()
                    .foregroundStyle(calm ? PWA.muted : signal ? PWA.signalInk : tile.id == "done" ? PWA.color(0x0c5c30, 0x33b06c) : PWA.text)
                    .padding(.horizontal, signal ? 6 : 0)
                    .background(signal ? PWA.signal : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Spacer(minLength: 4)
                Image(systemName: tile.symbol).font(.system(size: 15)).foregroundStyle(PWA.muted).accessibilityHidden(true)
            }
            PWALabel(text: Text(tile.label))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: Rows

/// `ProjectMark`: the hash in the project's colour.
struct PhoneProjectMark: View {
    let color: Color
    var body: some View { Text(verbatim: "#").font(PWA.font(13, .bold, relativeTo: .caption)).foregroundStyle(color).accessibilityHidden(true) }
}

private struct PhoneNowActive: View {
    @Environment(AppModel.self) private var app
    let item: NowActive
    let now: Date
    let muted: Bool
    let identifier: String
    let open: (UUID, UUID, String) -> Void

    var body: some View {
        if let taskID = item.taskID, item.kind == .task {
            Button { open(taskID, item.projectID, item.title) } label: { content }
                .buttonStyle(.plain)
                .accessibilityIdentifier(identifier)
        } else {
            content.accessibilityIdentifier(identifier)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PhoneProjectMark(color: app.projectColor(item.projectID))
                Text(verbatim: item.projectName).lineLimit(1)
                if item.kind == .session {
                    Spacer(minLength: 4)
                    Label("now.block.session", systemImage: "terminal")
                }
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            Text(verbatim: item.title).font(PWA.font(16, .semibold)).lineLimit(3).multilineTextAlignment(.leading)
            if !item.text.isEmpty {
                Text(verbatim: String(MarkdownFormat.attributed(item.text).characters))
                    .font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(muted ? PWA.muted : PWA.text)
                    .lineLimit(3).multilineTextAlignment(.leading)
            }
            if let percent = item.percent {
                HStack(spacing: 8) {
                    PWATicks(percent: percent)
                    Text(verbatim: "\(percent) %").font(PWA.font(12, .semibold, relativeTo: .caption)).monospacedDigit()
                }
            }
            PWAFlow(spacing: 10) {
                if let worker = item.worker, !worker.isEmpty { Label { Text(verbatim: worker) } icon: { Image(systemName: "person") } }
                if let since = item.since, let d = NowDuration.text(now.timeIntervalSince(since)) { Text("now.block.since \(d)") }
                Text(lifeSign)
                if let due = item.dueAt { dueText(due) }
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var lifeSign: LocalizedStringKey {
        let age = item.lastSignAt.map { now.timeIntervalSince($0) } ?? item.ageSeconds.map(TimeInterval.init) ?? 0
        if let d = NowDuration.text(age) { return "now.block.lifeSign \(d)" }
        return "now.block.lifeSignNow"
    }

    @ViewBuilder private func dueText(_ due: Date) -> some View {
        if item.isOverdue(at: now), let d = NowDuration.text(now.timeIntervalSince(due)) {
            Label("now.block.overdue \(d)", systemImage: "exclamationmark.triangle").foregroundStyle(PWA.bad).fontWeight(.semibold)
        } else {
            Label("now.block.due \(due.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
        }
    }
}

private struct PhoneNowWaiting: View {
    @Environment(AppModel.self) private var app
    let item: NowWaiting
    let now: Date
    let open: (UUID, UUID, String) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.isQuestion ? "questionmark.bubble" : "checklist")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(PWA.signalInk)
                .frame(width: 30, height: 30).background(PWA.signal, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.isQuestion ? "now.question" : "now.review")
                    .font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.color(0x6e4400, 0xffc81f))
                Text(verbatim: String(MarkdownFormat.attributed(item.text).characters))
                    .font(PWA.font(14, relativeTo: .subheadline)).lineLimit(4)
                PWAFlow(spacing: 8) {
                    HStack(spacing: 4) {
                        PhoneProjectMark(color: app.projectColor(item.projectID))
                        Text(verbatim: item.projectName)
                    }
                    if !item.taskTitle.isEmpty { Text(verbatim: item.taskTitle).lineLimit(2) }
                    if let at = item.createdAt { Text(verbatim: CommandFormat.relative(at, now: now)) }
                }
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                // Both open the task detail: it holds the answer field and the review decision.
                Button(item.isQuestion ? "now.answer" : "now.look") { open(item.taskID, item.projectID, item.taskTitle) }
                    .buttonStyle(PWAKey(primary: item.isQuestion, height: 38, radius: 12, fontSize: 13, fill: false))
                    .padding(.top, 6)
                    .accessibilityIdentifier(item.isQuestion ? "now.block.answer" : "now.block.look")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("now.block.waiting.item")
    }
}

private struct PhoneNowDone: View {
    @Environment(AppModel.self) private var app
    let item: NowDone
    let now: Date
    let open: (UUID, UUID, String) -> Void

    var body: some View {
        Button { open(item.taskID, item.projectID, item.title) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "checkmark.circle").foregroundStyle(PWA.color(0x17834a, 0x33b06c)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: item.title).font(PWA.font(14, relativeTo: .subheadline)).lineLimit(3).multilineTextAlignment(.leading)
                    PWAFlow(spacing: 4) {
                        PhoneProjectMark(color: app.projectColor(item.projectID))
                        Text(verbatim: item.projectName + " ·")
                        if let at = item.doneAt { Text("now.block.doneAgo \(CommandFormat.relative(at, now: now))") }
                    }
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("now.block.done.item")
    }
}

// MARK: Project

private struct PhoneNowProject: View {
    let project: OverviewProject
    let now: Date
    let color: Color
    @Binding var isExpanded: Bool
    let open: (UUID) -> Void

    private var waiting: Int { project.openItemCount }
    private var nothingOpen: Bool { project.runningTasks.isEmpty && project.sessions.isEmpty && waiting == 0 && project.builds.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { isExpanded.toggle() } } label: { header }
                .buttonStyle(.plain)
                .accessibilityValue(Text(isExpanded ? "now.block.expanded" : "now.block.collapsed"))
            if isExpanded { OverviewProjectDetails(project: project, now: now, open: open) }
        }
        .padding(12)
        .pwaModule()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("now.project")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            PWAFlow(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(PWA.muted)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0)).accessibilityHidden(true)
                    PhoneProjectMark(color: color)
                    Text(verbatim: project.projectName).font(PWA.font(15, .semibold)).lineLimit(3).multilineTextAlignment(.leading)
                }
                if waiting > 0 {
                    Text("now.stat.waiting \(waiting)").font(PWA.mono(12)).foregroundStyle(PWA.signalInk)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(PWA.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                if !project.runningTasks.isEmpty { PhoneWarnBadge(Text("now.stat.running \(project.runningTasks.count)")) }
                if nothingOpen { Text("now.nothingOpen").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            }
            PWAFlow(spacing: 8) {
                if !project.sessions.isEmpty { chip(Text("now.stat.sessions \(project.sessions.count)")) }
                if !project.builds.isEmpty { chip(Text("now.stat.builds \(project.builds.count)")) }
                if let last = project.lastActivityAt {
                    Text("now.lastActivity \(CommandFormat.relative(last, now: now))").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func chip(_ text: Text) -> some View {
        text.font(PWA.mono(12)).padding(.horizontal, 8).padding(.vertical, 2)
            .pwaWell(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
#endif
