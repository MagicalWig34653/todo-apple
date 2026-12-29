#if os(macOS)
import AppKit
import SwiftUI
import TodoCore

enum ThisMacTab: String, CaseIterable {
    case jobs, folders, history, settings
    var title: LocalizedStringKey {
        switch self {
        case .jobs: "thismac.tab.jobs"
        case .folders: "thismac.tab.folders"
        case .history: "thismac.tab.history"
        case .settings: "thismac.tab.settings"
        }
    }
}

/// „Dieser Mac“ (design/waechter/konzept.md): one header, at most one banner, three values, four tabs.
struct ThisMacView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @State private var model: ThisMacModel
    @State private var tab: ThisMacTab
    @State private var selected: UUID?
    @State private var confirming: ThisMacBoard.Row?
    @State private var allHistory = false
    @State private var confirmUnpair = false
    @State private var confirmPlanned = false
    @State private var adding: FolderDraft?
    @State private var changing: ThisMacSnapshot.Folder?
    @State private var removing: ThisMacSnapshot.Folder?
    /// System folder dialog; tests choose the folder without it.
    private let chooseDirectory: @MainActor () -> String?

    private struct FolderDraft: Identifiable { let path: String; var id: String { path } }
    /// Rendered states (tests, previews) show exactly what the model already holds.
    private let live: Bool

    init(model: ThisMacModel? = nil, tab: ThisMacTab = .jobs, selected: UUID? = nil, live: Bool = true,
         chooseDirectory: @escaping @MainActor () -> String? = { ThisMacPath.choose() }) {
        self.chooseDirectory = chooseDirectory
        _model = State(initialValue: model ?? ThisMacModel())
        _tab = State(initialValue: tab)
        _selected = State(initialValue: selected)
        self.live = live
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                if let selected, let row = model.board.row(selected) {
                    detail(row)
                } else {
                    header
                    banner
                    if model.showsSetup {
                        setup
                    } else if !needsRunner {
                        chips
                        Picker("thismac.title", selection: $tab) {
                            ForEach(ThisMacTab.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                        .accessibilityIdentifier("thismac.tabs")
                        switch tab {
                        case .jobs: jobs
                        case .folders: folders
                        case .history: history
                        case .settings: settings
                        }
                    }
                }
            }
            .frame(maxWidth: Space.readableMax, alignment: .leading)
            .padding(Space.pageRegular)
            .frame(maxWidth: .infinity)
        }
        .background(scheme == .dark ? Color.canvas : Color.canvasRaised)
        .navigationTitle("thismac.title")
        .task {
            guard live else { return }
            while !Task.isCancelled {
                await model.load(app)
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .sheet(item: $confirming) { row in
            ThisMacCancelConfirm(back: { confirming = nil }) {
                confirming = nil
                Task {
                    let client = app.client
                    await model.cancel(row) { try await client?.stopAgentJob($0) }
                    await model.load(app)
                }
            }
        }
        .sheet(item: $adding) { draft in
            ThisMacFolderSheet(mode: .approve(projects: app.projects.map { ThisMacProjectChoice(id: $0.id, name: $0.name) }),
                               path: draft.path, cancel: { adding = nil }) { project, command in
                adding = nil
                if let project { addFolder(draft.path, project: project, command: command) }
            }
        }
        .sheet(item: $changing) { folder in
            ThisMacFolderSheet(mode: .change(project: projectName(folder)), path: folder.folder ?? folder.label,
                               command: folder.validation ?? "", cancel: { changing = nil },
                               remove: { changing = nil; removing = folder }) { _, command in
                changing = nil
                Task { await model.setCommand(folder, command) }
            }
        }
        .sheet(item: $removing) { folder in
            ThisMacRemoveConfirm(folder: folder.label, project: projectName(folder), back: { removing = nil }) {
                removing = nil
                removeFolder(folder)
            }
        }
        .alert("thismac.unpair.title", isPresented: $confirmUnpair) {
            Button("thismac.back", role: .cancel) {}
            Button("thismac.unpair.confirm", role: .destructive) { unpair() }
        } message: { Text("thismac.unpair.text") }
        .alert("thismac.planned.title", isPresented: $confirmPlanned) {
            Button("thismac.back", role: .cancel) {}
            Button("thismac.planned.confirm") { act(.plannedStarts(true)) }
        } message: { Text("thismac.planned.text") }
        .alert(LocalizedStringKey(model.errorKey ?? ""),
               isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil; model.errorDetail = nil } })) {
        } message: {
            if let detail = model.errorDetail { Text(verbatim: detail) }
        }
    }

    private var cardFill: Color { scheme == .dark ? .canvasRaised : .canvas }
    /// Without the right to start agents nothing on this page changes anything.
    private var readOnly: Bool { model.agents.forbidden }

    private func act(_ action: ThisMacAction) { Task { await model.perform(action) } }

    private func unpair() {
        guard let client = app.client else { return }
        Task {
            await model.unpair { try await client.revokeAgentDevice($0) }
            await model.load(app)
        }
    }

    private func pairThisMac() {
        guard let client = app.client else { return }
        Task {
            await model.pair(server: app.serverURL, name: Host.current().localizedName ?? "Mac",
                             issue: { try await client.pairRunner(label: $0) },
                             discard: { try await client.revokeAgentDevice($0) })
            await model.load(app)
        }
    }

    private func chooseFolder() {
        if let path = chooseDirectory() { adding = FolderDraft(path: path) }
    }

    private func addFolder(_ path: String, project: UUID, command: [String]) {
        guard let client = app.client else { return }
        Task {
            if await model.addFolder(path, projectID: project, command: command, bind: {
                _ = try await client.bindRunner(projectID: $0, deviceID: $1, repositoryKey: $2, label: $3)
            }) { tab = .folders }
            await model.load(app)
        }
    }

    private func removeFolder(_ folder: ThisMacSnapshot.Folder) {
        guard let client = app.client else { return }
        Task {
            await model.removeFolder(folder) { try await client.revokeRunnerBinding($0) }
            await model.load(app)
        }
    }

    private func projectName(_ folder: ThisMacSnapshot.Folder) -> String { projectName(folder.projectID) ?? folder.label }
    private func projectName(_ id: UUID) -> String? { app.projects.first { $0.id == id }?.name }

    /// Changes need the menu bar, the server and the right to start agents.
    private var canSetUp: Bool { model.menu == .ready && !model.busy && !model.offline && !readOnly }

    // MARK: Header, banner, values

    private var header: some View {
        AdaptiveStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("thismac.title").screenTitleStyle().accessibilityAddTraits(.isHeader)
                Text(verbatim: subtitle).font(.subheadline).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("thismac.subtitle")
            }
            Spacer(minLength: Space.s)
            Button("thismac.office") { openWindow(id: OfficeWindow.id) }
                .accessibilityIdentifier("thismac.office")
            if model.menu == .ready, !model.showsSetup, !needsRunner {
                if model.offline {
                    Button("thismac.connect") { Task { await model.load(app) } }
                } else if model.snapshot?.pausedSince != nil {
                    Button("thismac.resume") { act(.resume) }.buttonStyle(ThisMacFilledButton.primary).disabled(model.busy || readOnly)
                } else {
                    Button { act(.pause) } label: { Label("thismac.pause", systemImage: "pause.fill") }
                        .disabled(model.busy || readOnly)
                        .accessibilityIdentifier("thismac.pause")
                }
            }
        }
    }

    /// Without a runner nothing on this Mac can run: the banner's one click is all the page offers.
    /// Not when that banner is not shown (no menu bar answering, view only): the page then stays.
    private var needsRunner: Bool { model.menu == .ready && !readOnly && model.status.banner == .installRunner }

    private var subtitle: String {
        // The banner below names the menu bar's state; the header must not name another one.
        if case .unavailable = model.menu { return String(localized: "thismac.head.needsYou") }
        if model.snapshot == nil { return String(localized: "thismac.head.checking") }
        let checked = model.snapshot?.checkedAt.map(Self.time)
        switch model.status.headline {
        case .notSetUp: return String(localized: "thismac.head.notSetUp")
        case .paused(let since): return String(localized: "thismac.head.paused \(Self.time(since))")
        case .offline: return checked.map { String(localized: "thismac.head.offlineAt \($0)") } ?? String(localized: "thismac.head.offline")
        case .allRunning: return joined("thismac.head.ok", checked)
        case .attention: return joined("thismac.head.attention", checked)
        case .needsYou: return joined("thismac.head.needsYou", checked)
        case .stale: return joined("thismac.head.stale", checked)
        }
    }

    private func joined(_ key: String.LocalizationValue, _ checked: String?) -> String {
        [String(localized: key), checked.map { String(localized: "thismac.checkedAt \($0)") }].compactMap { $0 }.joined(separator: " · ")
    }

    /// Something is missing on this Mac: the one button leads to the instructions.
    private func guideBanner(title: LocalizedStringKey, text: LocalizedStringKey, guide: URL) -> ThisMacBanner {
        ThisMacBanner(tint: .dueOverdue, title: title, text: text, action: "thismac.guide") { openURL(guide) }
    }

    @ViewBuilder private var banner: some View {
        if case .unavailable(let state) = model.menu {
            switch state {
            case .missing: guideBanner(title: "thismac.menu.missing", text: "thismac.menu.missingText", guide: ThisMacGuide.menuBar)
            case .outdated: guideBanner(title: "thismac.menu.outdated", text: "thismac.menu.outdatedText", guide: ThisMacGuide.menuBar)
            case .stopped(let url):
                ThisMacBanner(tint: .dueOverdue, title: "thismac.menu.stopped", text: "thismac.menu.stoppedText",
                              action: "thismac.menu.open") { Task { await model.openMenuBar(url) } }
            case .running:
                ThisMacBanner(tint: .dueOverdue, title: "thismac.menu.silent", text: "thismac.menu.silentText",
                              action: "thismac.menu.retry") { Task { await model.loadMac() } }
            }
        } else if model.agents.forbidden {
            ThisMacBanner(tint: .textSecondary, symbol: "key", title: "thismac.readOnly", text: "thismac.readOnlyText")
        } else if let banner = model.status.banner {
            switch banner {
            case .offline:
                ThisMacBanner(tint: .dueTomorrow, symbol: "wifi.slash", title: "thismac.offline", text: offlineText)
            case .paused:
                ThisMacBanner(tint: .textSecondary, symbol: "pause.fill", title: "thismac.paused", text: "thismac.pausedText")
            case .diskFull(let free):
                ThisMacBanner(tint: .dueOverdue, title: "thismac.diskFull \(free)", text: "thismac.diskFullText",
                              action: "thismac.diskOpen", perform: openStorage)
            case .diskLow(let free):
                ThisMacBanner(tint: .dueTomorrow, title: "thismac.diskLow \(free)", text: "thismac.diskLowText",
                              action: "thismac.diskOpen", perform: openStorage)
            case .stale:
                ThisMacBanner(tint: .textSecondary, symbol: "questionmark.square.fill", title: "thismac.stale",
                              text: "thismac.staleText \(model.snapshot?.checkedAt.map(Self.time) ?? "–")",
                              action: readOnly ? nil : "thismac.check.now") { act(.check) }
            case .accounts: ThisMacBanner(tint: .dueOverdue, title: "thismac.accounts", text: "thismac.accountsText")
            case .check(let detail): ThisMacBanner(tint: .dueOverdue, title: "thismac.check", text: LocalizedStringKey(detail))
            case .installRunner:
                ThisMacBanner(tint: .dueOverdue, title: "thismac.runner.missing", text: "thismac.runner.missingText",
                              action: model.busy ? "thismac.runner.installing" : "thismac.runner.install") { act(.installRunner) }
                    .disabled(model.busy || readOnly)
            case .runner(let detail):
                guideBanner(title: "thismac.runnerProblem",
                            text: "thismac.runnerProblemText \(detail.trimmingCharacters(in: CharacterSet(charactersIn: ".")))",
                            guide: ThisMacGuide.runner)
            }
        }
    }

    private func openStorage() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") { NSWorkspace.shared.open(url) }
    }

    private var offlineText: LocalizedStringKey {
        if let until = model.board.running.compactMap({ if case .worksUntil(let d) = $0.line { d } else { nil } }).max() {
            return "thismac.offline.running \(Self.time(until))"
        }
        return "thismac.offline.idle"
    }

    /// Three tiles across the page, as in the concept.
    @ViewBuilder private var chips: some View {
        if let s = model.snapshot, model.menu == .ready {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { chipList(s) }
                VStack(alignment: .leading, spacing: Space.xs) { chipList(s) }
            }
        }
    }

    @ViewBuilder private func chipList(_ s: ThisMacSnapshot) -> some View {
        if let n = s.accounts { chip(s.accountsLevel, n == 1 ? "thismac.chip.account" : "thismac.chip.accounts \(n)") }
        if let free = s.diskFreeGB { chip(s.diskLevel, "thismac.chip.disk \(free)") }
        if let load = s.loadPct { chip(s.loadLevel, "thismac.chip.load \(load)") }
    }

    private func chip(_ level: String, _ text: LocalizedStringKey) -> some View {
        // Old values must not look healthy.
        let stale = model.snapshot?.statusProblem != nil
        return HStack(spacing: Space.s) {
            if stale {
                Image(systemName: "questionmark.square.fill").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            } else {
                Circle().fill(Self.color(level).asDot).frame(width: Space.s, height: Space.s).accessibilityHidden(true)
            }
            Text(text).font(.subheadline).foregroundStyle(stale ? Color.textSecondary : Color.primary).fixedSize()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .frame(maxWidth: .infinity)
        .background(cardFill, in: RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).stroke(Color.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(stale ? "thismac.stale" : level == "rot" ? "thismac.level.bad" : level == "gelb" ? "thismac.level.warn" : "thismac.level.ok"))
    }

    // MARK: Jobs

    @ViewBuilder private var jobs: some View {
        let board = model.board
        if !model.agents.loaded {
            SkeletonRows(count: 3)
                .background(cardFill, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Color.hairline))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("thismac.loading"))
        } else if board.isEmpty {
            empty("thismac.jobs.empty", model.offline ? "thismac.offline.idle" : "thismac.jobs.emptyText")
        } else {
            let lowDisk = ["gelb", "rot"].contains(model.snapshot?.diskLevel ?? "")
            section("thismac.section.running", board.running)
            section("thismac.section.waiting", board.waiting, button: "thismac.answer", disabled: model.offline) { open($0) }
            section(lowDisk ? "thismac.section.waitingDisk" : "thismac.section.queued", board.queued)
            section("thismac.section.done", board.finished)
            section("thismac.section.stopped", board.stopped)
        }
    }

    /// The dot belongs to the row: it says what happened to this job.
    private static func dot(_ row: ThisMacBoard.Row) -> Color {
        switch row.line {
        case .running, .worksUntil: .blue
        case .unclear, .failed: .dueOverdue
        case .waitingForAnswer: .dueTomorrow
        case .finished: .statusDone
        case .queued, .planned, .cancelled: .textSecondary
        }
    }

    /// `action` nil: „Ansehen“ always shows the job with its steps.
    @ViewBuilder private func section(_ title: LocalizedStringKey, _ rows: [ThisMacBoard.Row],
                                      button: LocalizedStringKey = "thismac.show", disabled: Bool = false,
                                      action: ((ThisMacBoard.Row) -> Void)? = nil) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(title).font(.sectionTitle).foregroundStyle(Color.textSecondary).accessibilityAddTraits(.isHeader)
                card(rows) { row in
                    HStack(spacing: Space.m) {
                        Circle().fill(Self.dot(row).asDot).frame(width: Space.s, height: Space.s).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(verbatim: row.title).font(.body.weight(.semibold)).lineLimit(2)
                            Text(verbatim: line(row)).font(.subheadline).foregroundStyle(Color.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: Space.s)
                        Button(button) { if let action { action(row) } else { selected = row.id } }
                            .disabled(disabled)
                            .accessibilityLabel(Text(button) + Text(verbatim: ": " + row.title))
                            .accessibilityIdentifier("thismac.row.\(row.id.uuidString)")
                    }
                }
            }
        }
    }

    private func line(_ row: ThisMacBoard.Row) -> String {
        var parts = [row.project]
        if row.cancel == .cancelling { parts.append(String(localized: "thismac.line.cancelling")) }
        else {
            switch row.line {
            case .running(let since, let step):
                if let since { parts.append(Self.since(since)) }
                if let step, !step.isEmpty { parts.append("„\(Self.short(step))“") }
            case .worksUntil(let until): parts.append(String(localized: "thismac.line.until \(Self.time(until))"))
            case .unclear(let last):
                parts.append(last.map { String(localized: "thismac.line.lastSeen \(Self.time($0))") } ?? String(localized: "thismac.line.unclear"))
            case .waitingForAnswer:
                parts.append(String(localized: model.offline ? "thismac.line.answerOffline" : "thismac.line.answer"))
            case .queued: parts.append(String(localized: "thismac.line.queued"))
            case .planned(let at):
                let time = Calendar.current.isDateInToday(at) ? Self.time(at) : at.formatted(date: .abbreviated, time: .shortened)
                parts.append(String(localized: "thismac.line.planned \(time)"))
            case .finished(let at, let minutes, let review):
                parts.append(at.map { String(localized: "thismac.line.doneAt \(Self.time($0))") } ?? String(localized: "thismac.line.done"))
                if let minutes { parts.append(minutes == 1 ? String(localized: "thismac.minute") : String(localized: "thismac.minutes \(minutes)")) }
                if review { parts.append(String(localized: "thismac.line.review")) }
            case .failed(let at):
                parts.append(at.map { String(localized: "thismac.line.failedAt \(Self.time($0))") } ?? String(localized: "thismac.line.failed"))
            case .cancelled(let at):
                parts.append(at.map { String(localized: "thismac.line.cancelledAt \(Self.time($0))") } ?? String(localized: "thismac.line.cancelled"))
            }
        }
        return parts.joined(separator: " · ")
    }

    /// Always leads somewhere: a card that is not loaded yet is opened by its id and loads there.
    private func open(_ row: ThisMacBoard.Row) {
        let known = app.tasks.first { $0.id == row.taskID }
        app.path = [known ?? TodoTask(id: row.taskID, projectID: row.projectID, title: row.title)]
    }

    // MARK: Detail

    @ViewBuilder private func detail(_ row: ThisMacBoard.Row) -> some View {
        Button { selected = nil } label: { Label("thismac.tab.jobs", systemImage: "chevron.left") }
            .buttonStyle(.plain).foregroundStyle(Color.textSecondary)
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(verbatim: row.title).font(.detailTitle).accessibilityAddTraits(.isHeader)
            Text(verbatim: line(row)).font(.subheadline).foregroundStyle(Color.textSecondary)
        }
        if case .unclear(let last) = row.line {
            ThisMacBanner(tint: .dueOverdue, title: "thismac.silentSince \(last.map(Self.time) ?? "–")", text: "thismac.silentText")
        }
        if !row.steps.isEmpty {
            card(Array(row.steps.enumerated().map { StepLine(id: $0.offset, step: $0.element) })) { item in
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    Text(verbatim: Self.time(item.step.at)).font(.subheadline.monospacedDigit()).foregroundStyle(Color.textSecondary)
                    Text(verbatim: Self.short(item.step.text)).textSelection(.enabled)
                    Spacer(minLength: 0)
                }
            }
        } else if row.cancel == .none, case .finished = row.line {
            Text("thismac.steps.none").font(.subheadline).foregroundStyle(Color.textSecondary)
        }
        if model.cancelUnreached.contains(row.id) {
            ThisMacBanner(tint: .dueOverdue, title: "thismac.cancelUnreached", text: "thismac.cancelUnreachedText")
        }
        switch row.cancel {
        case .cancelling:
            HStack(spacing: Space.s) {
                ProgressView().controlSize(.small)
                Text("thismac.cancelling").foregroundStyle(Color.textSecondary)
            }
        case .confirmed:
            ThisMacBanner(tint: .statusDone, symbol: "checkmark", title: "thismac.cancelled", text: "thismac.cancelledText")
        case .none:
            if row.canCancel {
                Button("thismac.cancel") { confirming = row }
                    .buttonStyle(ThisMacFilledButton(fill: cardFill, text: .dueOverdue, border: .hairline))
                    .disabled(readOnly || (model.offline && row.runID == nil))
                    .accessibilityIdentifier("thismac.cancel")
                if readOnly { Text("thismac.cancelReadOnly").font(.footnote).foregroundStyle(Color.textSecondary) }
            }
        }
    }

    private struct StepLine: Identifiable { let id: Int; let step: ThisMacSnapshot.Step }

    // MARK: Folders, history, settings

    @ViewBuilder private var folders: some View {
        let list = model.snapshot?.bindings ?? []
        AdaptiveStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("thismac.tab.folders").font(.sectionTitle).accessibilityAddTraits(.isHeader)
                Text("thismac.folders.hint").font(.subheadline).foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: Space.s)
            if !list.isEmpty {
                Button(action: chooseFolder) { Label("thismac.folder.add", systemImage: "plus") }
                    .disabled(!canSetUp)
                    .accessibilityIdentifier("thismac.folder.add")
            }
        }
        if let added = model.added {
            ThisMacBanner(tint: .statusDone, symbol: "checkmark.circle.fill", title: "thismac.folder.added \(added.folder)",
                          text: "thismac.folder.addedText \(projectName(added.projectID) ?? added.folder)")
        }
        if list.isEmpty {
            VStack(spacing: Space.m) {
                Image(systemName: "folder").font(.largeTitle).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                empty("thismac.folders.empty", "thismac.folders.emptyText", padding: 0)
                Button("thismac.folder.add", action: chooseFolder).buttonStyle(ThisMacFilledButton.primary)
                    .disabled(!canSetUp)
                    .accessibilityIdentifier("thismac.folder.add")
            }
            .frame(maxWidth: .infinity).padding(.vertical, Space.xxl)
        } else {
            card(list) { folder in
                HStack(spacing: Space.m) {
                    Circle().fill(folder.folder == nil ? Color.textSecondary : Color.statusDone)
                        .frame(width: Space.s, height: Space.s).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: projectName(folder)).font(.body.weight(.semibold))
                        Text(verbatim: [folder.folder.map { ThisMacPath.short($0) } ?? String(localized: "thismac.folders.unknown"),
                                        String(localized: folder.validation?.isEmpty == false ? "thismac.folders.checked" : "thismac.folders.unchecked")]
                            .joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(Color.textSecondary).lineLimit(2).textSelection(.enabled)
                    }
                    Spacer(minLength: Space.s)
                    Button("thismac.folder.change") { changing = folder }
                        .disabled(!canSetUp)
                        .accessibilityLabel(Text("thismac.folder.change") + Text(verbatim: ": " + projectName(folder)))
                        .accessibilityIdentifier("thismac.folder.change.\(folder.id.uuidString)")
                }
            }
        }
    }

    private struct Entry: Identifiable {
        let id: Int
        let at: Date
        let tint: Color
        let title: String
        let detail: String?
    }

    private var entries: [Entry] {
        var all: [(Date, Color, String, String?)] = (model.board.finished + model.board.stopped).compactMap { row in
            switch row.line {
            case .finished(let at?, _, _): (at, .statusDone, row.title, line(row))
            case .failed(let at?): (at, .dueOverdue, row.title, line(row))
            case .cancelled(let at?): (at, .textSecondary, row.title, line(row))
            default: nil
            }
        }
        all += (model.snapshot?.events ?? []).map { ($0.at, .textSecondary, $0.text, nil) }
        return all.sorted { $0.0 > $1.0 }.enumerated().map { Entry(id: $0.offset, at: $0.element.0, tint: $0.element.1, title: $0.element.2, detail: $0.element.3) }
    }

    @ViewBuilder private var history: some View {
        let all = entries
        let calendar = Calendar.current
        let days = Dictionary(grouping: all) { calendar.startOfDay(for: $0.at) }.keys.sorted(by: >)
        if all.isEmpty {
            empty("thismac.history.empty", "thismac.history.emptyText")
        } else {
            ForEach(allHistory ? days : Array(days.prefix(2)), id: \.self) { day in
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(verbatim: calendar.isDateInToday(day) ? String(localized: "thismac.today")
                         : calendar.isDateInYesterday(day) ? String(localized: "thismac.yesterday")
                         : day.formatted(date: .abbreviated, time: .omitted))
                        .font(.sectionTitle).accessibilityAddTraits(.isHeader)
                    card(all.filter { calendar.isDate($0.at, inSameDayAs: day) }) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                            Text(verbatim: Self.time(entry.at)).font(.subheadline.monospacedDigit()).foregroundStyle(Color.textSecondary)
                            Circle().fill(entry.tint.asDot).frame(width: Space.s, height: Space.s).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(verbatim: entry.title).lineLimit(2)
                                if let detail = entry.detail { Text(verbatim: detail).font(.subheadline).foregroundStyle(Color.textSecondary) }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            if days.count > 2 && !allHistory {
                Button("thismac.history.more") { allHistory = true }
            }
        }
    }

    @ViewBuilder private var settings: some View {
        if let s = model.snapshot, model.menu == .ready {
            card(Setting.allCases) { setting in
                HStack(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(title(setting, s)).font(.body.weight(.semibold))
                        Text(hint(setting, s)).font(.subheadline).foregroundStyle(Color.textSecondary)
                    }
                    Spacer(minLength: Space.s)
                    control(setting, s)
                }
            }
            .disabled(model.busy || readOnly)
        } else {
            empty("thismac.settings.empty", "thismac.settings.emptyText")
        }
    }

    private enum Setting: Int, CaseIterable, Identifiable {
        case pairing, planned, disk, cores, power, login, account
        var id: Int { rawValue }
    }

    private func title(_ setting: Setting, _ s: ThisMacSnapshot) -> LocalizedStringKey {
        switch setting {
        case .pairing: model.device.map { "thismac.pairedAs \($0.label)" } ?? "thismac.paired"
        case .planned: "thismac.planned"
        case .disk: "thismac.disk"
        case .cores: "thismac.cores"
        case .power: "thismac.power"
        case .login: "thismac.login"
        case .account: s.signedIn ? "thismac.menuSignedIn" : "thismac.menuSignedOut"
        }
    }

    private func hint(_ setting: Setting, _ s: ThisMacSnapshot) -> LocalizedStringKey {
        switch setting {
        case .pairing: "thismac.pairedText"
        case .planned: s.plannedStartsNote.map { LocalizedStringKey($0) } ?? "thismac.plannedText"
        case .disk: "thismac.diskText"
        case .cores: "thismac.coresText"
        case .power: "thismac.powerText"
        case .login: "thismac.loginText"
        case .account: "thismac.menuSignInText"
        }
    }

    @ViewBuilder private func control(_ setting: Setting, _ s: ThisMacSnapshot) -> some View {
        switch setting {
        case .pairing:
            Button("thismac.unpair") { confirmUnpair = true }
                .foregroundStyle(Color.dueOverdue).disabled(s.runner?.deviceID == nil || model.offline)
                .accessibilityIdentifier("thismac.unpair")
        case .planned:
            toggle("thismac.planned", s.plannedStarts) { $0 ? (confirmPlanned = true) : act(.plannedStarts(false)) }
        case .disk:
            Text(verbatim: s.diskFreeGB.map { String(localized: "thismac.disk.value \($0)") } ?? "–").foregroundStyle(Color.textSecondary)
        case .cores:
            Picker("thismac.cores", selection: Binding(get: { s.pCores }, set: { act(.pCores($0)) })) {
                ForEach([0, 2, 4, 6], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            .labelsHidden().fixedSize()
        case .power: toggle("thismac.power", s.powerLimit) { act(.powerLimit($0)) }
        case .login: toggle("thismac.login", s.autostart) { act(.autostart($0)) }
        case .account:
            if s.signedIn { Button("thismac.signOut") { act(.signOut) } }
            else { Button("thismac.signIn") { act(.signIn(app.serverURL)) } }
        }
    }

    private func toggle(_ label: LocalizedStringKey, _ on: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { on }, set: set)).toggleStyle(.switch).labelsHidden()
    }

    // MARK: First start

    /// Two clicks instead of two Terminal commands (konzept.md, Seiten 7 und 10).
    @ViewBuilder private var setup: some View {
        let paired = model.snapshot?.runner?.paired == true
        Text("thismac.setup.intro").foregroundStyle(Color.textSecondary)
        card([1, 2].map(SetupStep.init)) { step in
            HStack(spacing: Space.m) {
                Group {
                    if step.id == 1 && paired {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(Color.statusDone)
                    } else {
                        Text(verbatim: "\(step.id)").font(.body.weight(.semibold))
                            .frame(width: Space.xl, height: Space.xl).overlay(Circle().stroke(Color.hairline))
                    }
                }
                .frame(width: Space.xl).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    if step.id == 1 && paired {
                        Text(model.device.map { "thismac.pairedAs \($0.label)" } ?? "thismac.paired").font(.body.weight(.semibold))
                        Text("thismac.pairedText").font(.subheadline).foregroundStyle(Color.textSecondary)
                    } else {
                        Text(step.id == 1 ? "thismac.setup.pair" : "thismac.setup.folder").font(.body.weight(.semibold))
                        Text(step.id == 1 ? "thismac.setup.pairText" : "thismac.setup.folderText")
                            .font(.subheadline).foregroundStyle(Color.textSecondary)
                    }
                }
                Spacer(minLength: Space.s)
                if step.id == 1 && !paired {
                    if model.busy { ProgressView().controlSize(.small) }
                    Button("thismac.setup.pairButton", action: pairThisMac).buttonStyle(ThisMacFilledButton.primary)
                        .disabled(!canSetUp).accessibilityIdentifier("thismac.setup.pair")
                } else if step.id == 2 {
                    Button("thismac.setup.chooseFolder", action: chooseFolder)
                        .buttonStyle(paired ? ThisMacFilledButton.primary : ThisMacFilledButton(fill: cardFill, text: .primary, border: .hairline))
                        .disabled(!paired || !canSetUp).accessibilityIdentifier("thismac.setup.folder")
                }
            }
        }
        if !paired { Text("thismac.setup.later").font(.footnote).foregroundStyle(Color.textSecondary) }
    }

    private struct SetupStep: Identifiable { let id: Int }

    // MARK: Parts

    private func card<Item: Identifiable>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> some View) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id { Divider() }
                row(item).padding(Space.m).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(cardFill, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).stroke(Color.hairline))
    }

    private func empty(_ title: LocalizedStringKey, _ text: LocalizedStringKey, padding: CGFloat = Space.xxl) -> some View {
        VStack(spacing: Space.xs) {
            Text(title).font(.body.weight(.semibold))
            Text(text).font(.subheadline).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, padding)
    }

    // MARK: Formats

    static func color(_ level: String) -> Color {
        switch level {
        case "gruen": .statusDone
        case "gelb": .dueTomorrow
        case "rot": .dueOverdue
        default: .textSecondary
        }
    }

    /// The runner prefixes its progress for the board; here the job is already named.
    static func short(_ step: String) -> String { step.replacingOccurrences(of: "Agent arbeitet: ", with: "") }

    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    static func since(_ date: Date, now: Date = Date()) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes >= 120 { return String(localized: "thismac.sinceHours \(minutes / 60)") }
        if minutes == 0 { return String(localized: "thismac.justStarted") }
        if minutes == 1 { return String(localized: "thismac.sinceMinute") }
        return String(localized: "thismac.sinceMinutes \(minutes)")
    }
}

/// Where the instructions live until the app brings runner and menu bar itself (card „Mac-App Paket 5“).
/// The page has to stay readable without a GitHub login: docs/DIESER-MAC-EINRICHTEN.md in this public repository.
enum ThisMacGuide {
    private static let page = "https://github.com/MagicalWig34653/todo-apple/blob/main/docs/DIESER-MAC-EINRICHTEN.md"
    static let menuBar = URL(string: page + "#todolino-w%C3%A4chter-installieren")!
    static let runner = URL(string: page + "#runner-installieren")!
}

struct ThisMacBanner: View {
    let tint: Color
    var symbol = "exclamationmark.triangle"
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    var action: LocalizedStringKey?
    var perform: () -> Void = {}

    /// Grey states stay neutral; problems speak in their colour, warnings on yellow.
    private var neutral: Bool { tint == .textSecondary }

    var body: some View {
        AdaptiveStack(spacing: Space.m) {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(neutral ? Color.primary : tint.asText)
                Text(text).font(.subheadline).foregroundStyle(neutral ? Color.textSecondary : tint.asText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.s)
            if let action {
                Button(action, action: perform).buttonStyle(ThisMacFilledButton.primary)
                    .accessibilityIdentifier("thismac.banner.action")
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint == .dueTomorrow ? Color.yellow.opacity(0.18) : tint.opacity(0.11),
                    in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("thismac.banner")
    }
}

/// Fixed fills, so the contrast does not depend on the system accent: white on both stays above 4.5:1 in light and dark.
struct ThisMacFilledButton: ButtonStyle {
    var fill: Color
    var text: Color = .white
    var border: Color = .clear

    static let primary = ThisMacFilledButton(fill: Color(red: 0.04, green: 0.38, blue: 0.82))
    static let destructive = ThisMacFilledButton(fill: Color(red: 0.78, green: 0.14, blue: 0.11))

    func makeBody(configuration: Configuration) -> some View { Label(style: self, configuration: configuration) }

    private struct Label: View {
        @Environment(\.isEnabled) private var enabled
        let style: ThisMacFilledButton
        let configuration: Configuration

        var body: some View {
            configuration.label
                .padding(.horizontal, Space.m).padding(.vertical, Space.xs)
                .foregroundStyle(style.text)
                .background(style.fill, in: RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).stroke(style.border))
                .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.8 : 1)
        }
    }
}

struct ThisMacCancelConfirm: View {
    let back: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("thismac.confirm.title").font(.sectionTitle).accessibilityAddTraits(.isHeader)
            Text("thismac.confirm.text").foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("thismac.back", action: back).keyboardShortcut(.cancelAction)
                Button("thismac.cancelNow", action: confirm)
                    .buttonStyle(ThisMacFilledButton.destructive)
                    .accessibilityIdentifier("thismac.confirm")
            }
        }
        .padding(Space.xl)
        .frame(width: 360)
        .background(Color.canvasRaised)
    }
}

#if DEBUG
/// Sample state for previews and the rendered states of the tests.
@MainActor
enum ThisMacPreviewData {
    static let device = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    static let binding = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
    static let running = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
    static let run = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
    static let finished = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
    static let project = UUID(uuidString: ServerPreviewData.project)!
    static let tasks = (0..<4).map { UUID(uuidString: "7777777\($0)-7777-7777-7777-777777777777")! }

    static func snapshot(now: Date = Date(), runs: Bool = true, _ change: (inout [String: Any]) -> Void = { _ in }) -> ThisMacSnapshot {
        let iso = ISO8601DateFormatter()
        func at(_ minutesAgo: Double) -> String { iso.string(from: now.addingTimeInterval(-minutesAgo * 60)) }
        let step = { (minutes: Double, text: String) in ["at": at(minutes), "text": text] }
        let open: [String: Any] = ["runID": run.uuidString, "jobID": running.uuidString, "taskID": tasks[0].uuidString,
                                   "phase": "running", "folder": NSHomeDirectory() + "/Projekte/todolino",
                                   "leaseUntil": at(-11), "steps": [step(12, "Gestartet"), step(9, "Dateien geändert"), step(2, "Tests laufen")]]
        let closed: [String: Any] = ["runID": UUID().uuidString, "jobID": finished.uuidString, "taskID": tasks[2].uuidString,
                                     "phase": "closed", "folder": NSHomeDirectory() + "/Projekte/todolino",
                                     "leaseUntil": at(40), "steps": [step(58, "Gestartet"), step(44, "Tests laufen")]]
        var value: [String: Any] = [
            "checkedAt": at(1), "accounts": 3, "accountsLevel": "gruen", "diskFreeGB": 86, "diskLevel": "gruen",
            "loadPct": 36, "watts": 24, "loadLevel": "gruen", "plannedStarts": false, "pCores": 2, "powerLimit": true,
            "autostart": true, "signedIn": true, "signInState": "angemeldet",
            "events": [["at": at(95), "kind": "kontowechsel", "text": "Claude-Konto gewechselt: Konto 2 → 3"]],
            "runner": ["paired": true, "deviceID": device.uuidString, "runs": runs ? [open, closed] : []],
            "bindings": [["id": binding.uuidString, "projectID": project.uuidString, "label": "Todolino",
                          "folder": NSHomeDirectory() + "/Projekte/todolino", "validation": "swift test"]],
        ]
        change(&value)
        // swiftlint:disable:next force_try
        return try! ThisMacSnapshot.decode(JSONSerialization.data(withJSONObject: value))
    }

    static func job(_ id: UUID, _ task: Int, _ state: String, _ title: String, project name: String = "Todolino", minutesAgo: Double = 12) -> AgentJobListItem {
        AgentJobListItem(job: AgentJob(id: id, taskID: tasks[task], projectID: project, bindingID: binding, mode: "implement",
                                       state: state, progress: nil, result: nil),
                         taskTitle: title, projectName: name, createdAt: Date().addingTimeInterval(-minutesAgo * 60))
    }

    static func agents(_ jobs: [AgentJobListItem]? = nil) -> AgentsModel {
        let model = AgentsModel()
        model.devices = ServerPreviewData.decode("""
        [{"id":"\(device)","label":"MacBook Pro","paired":true,"revokedAt":null,"activeRunCount":1,
          "bindings":[{"id":"\(binding)","projectID":"\(project)","deviceID":"\(device)","repositoryKey":"todo/apple","label":"Todolino"}]}]
        """)
        model.jobs = jobs ?? [
            job(running, 0, "running", "Anmeldung: Lesebreite für Formulare"),
            job(UUID(), 1, "waiting_for_answer", "Rückfrage zur Passkey-Wiederherstellung"),
            job(finished, 2, "awaiting_review", "Kalender: Woche beginnt am Montag"),
        ]
        model.loaded = true
        return model
    }

    static func model(_ snapshot: ThisMacSnapshot? = nil, agents: AgentsModel? = nil) -> ThisMacModel {
        let value = snapshot ?? self.snapshot()
        return ThisMacModel(agents: agents ?? self.agents(), installation: { .running }, exchange: { _ in value }, snapshot: value)
    }
}

private struct ThisMacPreview: View {
    var body: some View {
        NavigationStack { ThisMacView(model: ThisMacPreviewData.model(), live: false) }.environment(AppModel())
    }
}

#Preview("Dieser Mac light") { ThisMacPreview().preferredColorScheme(.light) }
#Preview("Dieser Mac dark") { ThisMacPreview().preferredColorScheme(.dark) }
#Preview("Dieser Mac accessibility5") { ThisMacPreview().dynamicTypeSize(.accessibility5) }
#endif
#endif
