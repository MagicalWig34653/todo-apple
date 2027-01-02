import SwiftUI
import TodoCore

// Upload and sync view of a deploy target (card EABB035C): a choice per file, the preview of a plan with its blocks, the run and
// the diff of one file. The server checks every right and every block; this only shows and offers what will work.

private func actionTitle(_ action: DeployFileAction) -> LocalizedStringKey {
    switch action {
    case .upload: "deploy.action.upload"
    case .fetch: "deploy.action.fetch"
    case .delete: "deploy.action.delete"
    case .skip: "deploy.action.skip"
    }
}

private func actionSymbol(_ action: DeployFileAction) -> String {
    switch action {
    case .upload: "arrow.up.circle"
    case .fetch: "arrow.down.circle"
    case .delete: "trash"
    case .skip: "minus.circle"
    }
}

/// Every action has its own color; the symbol and the words say the same, so color is never the only sign.
private func actionTint(_ action: DeployFileAction) -> Color {
    switch action {
    case .upload: .tileGreen
    case .fetch: .tileBlue
    case .delete: .dueOverdue
    case .skip: .tileGray
    }
}

/// One file of the compare: repository, action, server. Beside each other on a wide screen, else below each other. Tapping a
/// side opens the diff, the menu chooses what happens to the file.
struct DeploySyncFileRow: View {
    let file: DeployCompareFile
    @Binding var action: DeployFileAction
    let wide: Bool
    var depth = 0
    let open: () -> Void
    @ScaledMetric(relativeTo: .caption) private var actionWidth: CGFloat = 210

    private var symbol: (name: String, tint: Color) {
        switch file.kind {
        case .changed: ("pencil.circle.fill", Color.priority(2))
        case .new: ("plus.circle.fill", Color.tileGreen)
        case .serverOnly: ("externaldrive.fill", Color.priority(1))
        case .unverified: ("questionmark.circle", Color.textSecondary)
        case .same: ("checkmark.circle", Color.textSecondary)
        }
    }

    private var status: LocalizedStringKey {
        switch file.kind {
        case .changed: "deploy.status.changed"
        case .new: "deploy.status.new"
        case .serverOnly: "deploy.status.serverOnly"
        case .unverified: "deploy.status.unverified"
        case .same: "deploy.status.same"
        }
    }

    private var repoName: String { file.path.split(separator: "/").last.map(String.init) ?? file.name }

    private var repoText: String {
        guard file.kind != .serverOnly else { return String(localized: "deploy.side.repo.missing") }
        return [repoName, file.repoSize.map(Self.bytes)].compactMap { $0 }.joined(separator: ", ")
    }

    private var serverText: String {
        guard file.kind != .new else { return String(localized: "deploy.side.server.missing") }
        let date = file.serverModified?.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().hour().minute())
        let text = [date, file.serverSize.map(Self.bytes)].compactMap { $0 }.joined(separator: ", ")
        return text.isEmpty ? file.name : text
    }

    private static func bytes(_ n: Int) -> String { String(localized: "deploy.bytes \(String(n))") }

    /// The whole row in one sentence, the path first (the name alone does not say which file of which folder).
    private var spoken: String {
        // A side without the file already names itself ("nicht auf dem Server"), so it gets no "Repo" or "Server" in front.
        var parts = [file.serverPath, file.kind == .serverOnly ? repoText : String(localized: "deploy.side.repo \(repoText)"),
                     file.kind == .new ? serverText : String(localized: "deploy.side.server \(serverText)")]
        if file.held != nil { parts.append(String(localized: "deploy.held")) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        #if os(iOS)
        if PhoneLook.on { phoneBody } else { regularBody }
        #else
        regularBody
        #endif
    }

    #if os(iOS)
    /// `DeployComparison.svelte` on a phone: the status word, the underlined name, the size; the slider at the right.
    private var phoneBody: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.held != nil ? "pwa.deploy.status.held" : webStatus).font(PWA.font(12, .semibold, relativeTo: .caption))
                        .foregroundStyle(file.isConflict ? Color.orange : PWA.text2)
                    Text(verbatim: file.name).font(PWA.font(14, .medium, relativeTo: .subheadline)).underline(file.held == nil)
                    if file.kind == .serverOnly { phoneMeta(Text("pwa.deploy.absentLocally")) }
                    if !file.path.isEmpty, file.path != file.serverPath { phoneMeta(Text("pwa.deploy.repoPath \(file.path)")) }
                    if file.held != nil { phoneMeta(Text("deploy.held")) }
                    if file.isConflict { phoneMeta(Text("pwa.deploy.conflictHint")) }
                    if let size = file.repoSize ?? file.serverSize { phoneMeta(Text(verbatim: Self.bytes(size))) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(RowSpeech(label: spoken, status: status))
            if file.actions.isEmpty {
                Text(verbatim: "—").foregroundStyle(PWA.muted).accessibilityHidden(true)
            } else {
                PhoneDeploySlider(actions: file.actions, chosen: action, label: String(localized: "deploy.action \(file.serverPath)"),
                                  identifier: "deploy.action.\(file.serverPath)", conflict: file.isConflict) { action = $0 }
            }
        }
        .padding(.leading, CGFloat(depth) * 12)
    }

    private var webStatus: LocalizedStringKey {
        if file.isConflict { return "pwa.deploy.status.conflict" }
        return switch file.kind {
        case .changed: "pwa.deploy.filter.changed"
        case .new: "pwa.deploy.filter.new"
        case .serverOnly: "pwa.deploy.filter.serverOnly"
        case .unverified: "pwa.deploy.status.unverified"
        case .same: "pwa.deploy.filter.same"
        }
    }

    private func phoneMeta(_ text: Text) -> some View {
        text.font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).monospacedDigit()
    }
    #endif

    private var regularBody: some View {
        Group {
            if wide {
                HStack(spacing: Space.m) {
                    diffButton { repoSide(caption: false) }.modifier(RowSpeech(label: spoken, status: status))
                    choice.frame(width: actionWidth)
                    // The same file again: VoiceOver has it all on the left.
                    diffButton { serverSide(caption: false) }.accessibilityHidden(true)
                }
            } else {
                // Below each other: long paths and "Auf dem Server löschen" do not fit beside each other on an iPhone.
                VStack(alignment: .leading, spacing: Space.xs) {
                    diffButton {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            repoSide(caption: true)
                            serverSide(caption: true)
                        }
                    }
                    .modifier(RowSpeech(label: spoken, status: status))
                    choice.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .padding(.leading, CGFloat(depth) * Space.l)
    }

    private func diffButton(@ViewBuilder content: () -> some View) -> some View {
        Button(action: open) {
            content().multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .tapTarget()
    }

    private func repoSide(caption: Bool) -> some View {
        Label {
            VStack(alignment: .leading, spacing: Space.xxs) {
                if file.kind == .serverOnly {
                    Text(verbatim: file.name).font(.callout.monospaced()).foregroundStyle(Color.primary)
                    Text("deploy.side.repo.missing").font(.rowMeta).foregroundStyle(Color.textSecondary)
                } else {
                    Text(verbatim: repoName).font(.callout.monospaced())
                        .foregroundStyle(file.kind == .same ? Color.textSecondary : Color.primary)
                    if let size = file.repoSize {
                        meta(caption ? "deploy.side.repo \(Self.bytes(size))" : "\(Self.bytes(size))")
                    }
                }
                if file.held != nil { Text("deploy.held").font(.rowMeta).foregroundStyle(Color.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: symbol.name).foregroundStyle(symbol.tint) }
    }

    @ViewBuilder private func serverSide(caption: Bool) -> some View {
        let line = meta(caption && file.kind != .new ? "deploy.side.server \(serverText)" : "\(serverText)")
        // Below the repository side the text lines up with the file name.
        if caption { Label { line } icon: { Image(systemName: symbol.name).hidden() } }
        else { line.multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing) }
    }

    private func meta(_ key: LocalizedStringKey) -> some View {
        Text(key).font(.rowMeta).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var choice: some View {
        if file.actions.isEmpty {
            Text(status).font(.rowMeta).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
        } else {
            Menu {
                Picker(selection: $action) {
                    ForEach(file.actions, id: \.self) { Label(actionTitle($0), systemImage: actionSymbol($0)).tag($0) }
                } label: { Text("deploy.action \(file.serverPath)") }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: { DeployActionBadge(action: action) }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .tapTarget()
            .accessibilityLabel(Text("deploy.action \(file.serverPath)"))
            .accessibilityValue(Text(actionTitle(action)))
            .accessibilityIdentifier("deploy.action.\(file.serverPath)")
        }
    }
}

private struct RowSpeech: ViewModifier {
    let label: String
    let status: LocalizedStringKey

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(status))
            .accessibilityHint(Text("deploy.file.openHint"))
            .accessibilityIdentifier("deploy.file")
    }
}

private struct DeployActionBadge: View {
    let action: DeployFileAction

    var body: some View {
        Label {
            // Delete reads red; the other words stay in the text color (green and blue are too light for small text).
            Text(actionTitle(action))
                .foregroundStyle(action == .delete ? Color.dueOverdue : action == .skip ? Color.textSecondary : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: actionSymbol(action)).foregroundStyle(action == .skip ? Color.textSecondary : actionTint(action)) }
        .font(.rowMeta.weight(.semibold))
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .background(actionTint(action).opacity(action == .skip ? 0.12 : 0.18), in: Capsule())
        .contentShape(Capsule())
    }
}

/// A folder of the compare: tapping it opens or closes it, the menu sets one action for every file below that offers it.
struct DeploySyncFolderRow: View {
    let folder: DeployFolder
    let depth: Int
    let toggle: () -> Void
    let choose: ([String: DeployFileAction]) -> Void
    /// iPhone: what is chosen, so the slider of the folder can show it.
    var chosen: [String: DeployFileAction] = [:]

    var body: some View {
        #if os(iOS)
        if PhoneLook.on { phoneBody } else { regularBody }
        #else
        regularBody
        #endif
    }

    #if os(iOS)
    private var common: DeployFileAction? {
        let all = Set(folder.files.filter { !$0.actions.isEmpty }.map { $0.action(in: chosen) })
        return all.count == 1 ? all.first : nil
    }

    private var phoneBody: some View {
        HStack(spacing: 8) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    Image(systemName: folder.isOpen ? "chevron.down" : "chevron.right").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PWA.muted).frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(folder.name)/").font(PWA.font(14, .semibold, relativeTo: .subheadline))
                        Text(folder.files.count == 1 ? "pwa.deploy.filesOne" : "pwa.deploy.filesMany \(folder.files.count)")
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("deploy.folder \(folder.path) \(folder.files.count)"))
            .accessibilityValue(Text(folder.isOpen ? "deploy.folder.open" : "deploy.folder.closed"))
            .accessibilityIdentifier("deploy.folder.\(folder.path)")
            if !folder.actions.isEmpty {
                PhoneDeploySlider(actions: folder.actions, chosen: common, label: String(localized: "deploy.folder.actions \(folder.path)"),
                                  identifier: "deploy.folderMenu.\(folder.path)") { choose(folder.choice($0)) }
            }
        }
        .padding(.leading, CGFloat(depth) * 12)
    }
    #endif

    private var regularBody: some View {
        HStack(spacing: Space.s) {
            Button(action: toggle) {
                HStack(spacing: Space.s) {
                    Image(systemName: folder.isOpen ? "chevron.down" : "chevron.right").font(.rowMeta).foregroundStyle(Color.textSecondary)
                        .scaledSquare(Space.m, relativeTo: .caption)
                    Image(systemName: "folder").foregroundStyle(Color.textSecondary)
                    Text(verbatim: folder.name).font(.callout.monospaced().weight(.semibold)).foregroundStyle(Color.primary)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: "\(folder.files.count)").font(.rowMeta).foregroundStyle(Color.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .tapTarget()
            .accessibilityLabel(Text("deploy.folder \(folder.path) \(folder.files.count)"))
            .accessibilityValue(Text(folder.isOpen ? "deploy.folder.open" : "deploy.folder.closed"))
            .accessibilityIdentifier("deploy.folder.\(folder.path)")
            if !folder.actions.isEmpty {
                Menu {
                    ForEach(folder.actions, id: \.self) { action in
                        Button(role: action == .delete ? .destructive : nil) { choose(folder.choice(action)) } label: {
                            Label(actionTitle(action), systemImage: actionSymbol(action))
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(Color.textSecondary).tapTarget().contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel(Text("deploy.folder.actions \(folder.path)"))
                .accessibilityIdentifier("deploy.folderMenu.\(folder.path)")
            }
        }
        .padding(.leading, CGFloat(depth) * Space.l)
    }
}

/// What is compared: the repository state on the left, the server on the right.
struct DeploySyncHead: View {
    let source: DeploySource?
    let endpoint: String
    let wide: Bool

    var body: some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: Space.l)) : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
        layout {
            if let source {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("deploy.head.repo").font(.rowMeta.weight(.semibold))
                    Group {
                        if source.isCommitChoice { Text("deploy.source.commit \(source.repository) \(source.shortCommit)") }
                        else { Text("deploy.source.branch \(source.repository) \(source.ref) \(source.shortCommit)") }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("deploy.source")
                    if let date = source.committedAt {
                        Text("deploy.head.date \(date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year()))")
                            .font(.rowMeta).foregroundStyle(Color.textSecondary)
                            .accessibilityIdentifier("deploy.source.date")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: wide ? .trailing : .leading, spacing: Space.xxs) {
                Text("deploy.head.server").font(.rowMeta.weight(.semibold))
                Text(verbatim: endpoint).font(.caption.monospaced()).foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(wide ? .trailing : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("deploy.server")
            }
            .frame(maxWidth: .infinity, alignment: wide ? .trailing : .leading)
        }
    }
}

/// How the compare is shown: compare by content or size, which kinds, and a part of the path.
struct DeploySyncFilterRows: View {
    @Binding var mode: DeployCompareMode
    @Binding var filter: DeployFilter

    var body: some View {
        AdaptiveStack(spacing: Space.s) {
            Text("deploy.compareBy").accessibilityHidden(true)
            Picker("deploy.compareBy", selection: $mode) {
                Text("deploy.compareBy.content").tag(DeployCompareMode.content)
                Text("deploy.compareBy.size").tag(DeployCompareMode.size)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("deploy.compareBy")
        }
        FlowLayout(spacing: Space.s) {
            ForEach(DeployShownKind.allCases, id: \.self) { kind in
                Toggle(isOn: Binding(get: { filter.kinds.contains(kind) }, set: { on in
                    if on { filter.kinds.insert(kind) } else { filter.kinds.remove(kind) }
                })) {
                    Label(Self.title(kind), systemImage: filter.kinds.contains(kind) ? "checkmark.circle.fill" : "circle")
                        .font(.rowMeta.weight(.semibold))
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .tint(Color.tileGray)
                .foregroundStyle(filter.kinds.contains(kind) ? Color.primary : Color.textSecondary)
                .tapTarget()
                // A button-style toggle does not report the trait by itself.
                .accessibilityAddTraits(filter.kinds.contains(kind) ? .isSelected : [])
                .accessibilityIdentifier("deploy.kind.\(kind.rawValue)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("deploy.kinds"))
        TextField(accessible: "deploy.filter", text: $filter.text)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            .submitLabel(.done)
            #endif
            .accessibilityIdentifier("deploy.filter")
    }

    private static func title(_ kind: DeployShownKind) -> LocalizedStringKey {
        switch kind {
        case .new: "deploy.kind.new"
        case .changed: "deploy.kind.changed"
        case .same: "deploy.kind.same"
        case .serverOnly: "deploy.kind.serverOnly"
        }
    }
}

/// What "Ausgewählte synchronisieren" will do, the button, and what came out of it.
struct DeploySyncBar: View {
    let selection: DeploySelection
    let busy: Bool
    let disabled: Bool
    let pullRequest: DeployPullRequestResult?
    let errorKey: String?
    /// The plan made beside a pull request: the person stays and opens it from here.
    let openPlan: (() -> Void)?
    /// iPhone: the line and the button as the web app words them.
    var phone: Phone?
    let run: () -> Void

    struct Phone {
        let summary: String
        let title: String
        let production: Bool
    }

    var body: some View {
        if let phone {
            if !phone.summary.isEmpty {
                Text(verbatim: phone.summary)
#if os(iOS) // the web app's look exists on the iPhone only
                    .font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
#endif
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("deploy.selection")
            }
        } else {
            Text("deploy.selection \(selection.only.count) \(selection.deletes.count) \(selection.fetch.count)")
                .accessibilityIdentifier("deploy.selection")
        }
        if !selection.deletes.isEmpty {
            Text("deploy.deleteWarn \(selection.deletes.prefix(5).joined(separator: ", ") + (selection.deletes.count > 5 ? " …" : ""))")
                .font(.rowMeta).foregroundStyle(Color.dueOverdue).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deploy.deleteWarn")
        }
        syncButton
            .disabled(disabled)
            .accessibilityIdentifier("deploy.sync")
        if busy {
            HStack(spacing: Space.s) {
                ProgressView()
                Text("deploy.syncing").foregroundStyle(Color.textSecondary)
            }
        }
        if let made = pullRequest, let link = made.pullRequest {
            Label {
                Text("deploy.pr \(String(link.number))").fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("deploy.pr")
            } icon: { Image(systemName: "arrow.triangle.pull").foregroundStyle(Color.tileBlue) }
            Link(destination: link.url) { Label("deploy.pr.link", systemImage: "arrow.up.right.square") }
                .accessibilityIdentifier("deploy.pr.link")
            if let rest = made.remainingTotal, rest > 0 { note("deploy.pr.rest \(rest)") }
            if let held = made.findingsTotal, held > 0 { note("deploy.pr.held \(held)") }
        }
        if let openPlan {
            Button(action: openPlan) { Label("deploy.plan.open", systemImage: "list.bullet.rectangle") }
                .accessibilityIdentifier("deploy.plan.open")
        }
        if let errorKey { DeployPlanError(key: errorKey) }
    }

    @ViewBuilder private var syncButton: some View {
        #if os(iOS)
        if let phone {
            Button(action: run) {
                Label(phone.title, systemImage: selection.changesServer || selection.fetch.isEmpty ? "arrow.right" : "arrow.left")
            }
            .buttonStyle(PhoneDeployKey(danger: phone.production))
        } else {
            Button(action: run) { Text("deploy.sync").frame(maxWidth: .infinity) }
        }
        #else
        Button(action: run) { Text("deploy.sync").frame(maxWidth: .infinity) }
        #endif
    }

    private func note(_ key: LocalizedStringKey) -> some View {
        Text(key).font(.rowMeta).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Preview of a plan: counts, files with the reason, blocks, and the way to run it (manage) or to ask for approval (edit).
struct DeployPlanView: View {
    /// The deploy right (edit).
    let canDecide: Bool
    /// `user@host:port/path` of the target, named in the confirmation for production.
    let endpoint: String
    /// Project of the target, named above the plan.
    let projectName: String
    @Environment(AppModel.self) private var model
    @State private var plan: DeployPlan
    @State private var override = false
    @State private var running = false
    @State private var errorKey: String?
    /// Production: the person confirms every run (ADR 0045).
    @State private var confirming = false
    @State private var rejecting = false
    @State private var reason = ""

    @FocusState private var reasonFocused: Bool

    init(plan: DeployPlan, canDecide: Bool, endpoint: String = "", projectName: String = "") {
        _plan = State(initialValue: plan)
        self.canDecide = canDecide
        self.endpoint = endpoint
        self.projectName = projectName
    }

    /// Cards of the plan as far as this device knows them.
    private var cardTitles: [String] {
        (plan.taskIDs ?? []).compactMap { id in model.tasks.first { $0.id == id }?.title }
    }

    private var nothing: Bool { plan.files.isEmpty && plan.blockers.isEmpty }
    /// The plan may run: not blocked, or every block can be overridden and the person said so.
    private var runnable: Bool {
        !nothing && (!plan.blocked || (plan.overridable && override))
    }

    /// The button names what it does.
    private var runTitle: LocalizedStringKey {
        if plan.summary.delete == 0 { return "deploy.plan.run" }
        return plan.summary.upload == 0 ? "deploy.plan.run.delete" : "deploy.plan.run.both"
    }

    var body: some View {
        ScrollViewReader { proxy in
            planList
                // The keyboard of the reason field must not hide the two buttons below it.
                .onChange(of: reasonFocused) { _, focused in
                    guard focused else { return }
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        withAnimation { proxy.scrollTo("deploy.plan.reject.cancel", anchor: .bottom) }
                    }
                }
        }
        // Still writing on the server (the answer got lost, or someone else started it): ask until the run is over.
        .task(id: plan.state) {
            guard plan.state == "running", let client = model.client else { return }
            guard let over = try? await client.finishedDeployPlan(id: plan.id) else { return }
            plan = over; errorKey = nil
            await model.refreshCommandSummary()
        }
    }

    private var planList: some View {
        List {
            // What is being decided: target, test or production, project and cards.
            Section {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    AdaptiveStack(spacing: Space.s) {
                        DeployStageBadge(isProd: plan.isProd)
                        Text(verbatim: plan.targetName).font(.rowTitle.weight(.semibold))
                    }
                    if !projectName.isEmpty { Text(verbatim: projectName).font(.rowMeta).foregroundStyle(Color.textSecondary) }
                    if !cardTitles.isEmpty {
                        Text("deploy.waiting.card \(cardTitles.map { "„\($0)“" }.joined(separator: ", "))").font(.subheadline)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("deploy.plan.target")
            }
            Section {
                Text("deploy.plan.counts \(plan.summary.upload) \(plan.summary.delete) \(plan.summary.unchanged)")
                    .accessibilityIdentifier("deploy.plan.summary")
                if let source = plan.source {
                    Group {
                        if source.isCommitChoice { Text("deploy.plan.source.commit \(source.repository) \(source.shortCommit)") }
                        else { Text("deploy.plan.source.branch \(source.repository) \(source.ref) \(source.shortCommit)") }
                    }
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                    .textSelection(.enabled)
                }
                if plan.summary.serverOnly > 0 {
                    Text("deploy.plan.serverOnly \(plan.summary.serverOnly)").font(.rowMeta).foregroundStyle(Color.textSecondary)
                }
            }
            if !plan.blockers.isEmpty, plan.state != "succeeded" { blocks }
            if nothing {
                Section { Text("deploy.plan.nothing").accessibilityIdentifier("deploy.plan.nothing") }
            } else if !plan.files.isEmpty {
                Section {
                    ForEach(plan.files, id: \.serverPath) { PlanFileRow(file: $0) }
                } header: { Text("deploy.plan.files \(plan.files.count)") }
            }
            actions
        }
        // The app tint is the brand red: without a neutral tint "Abbrechen" would look as dangerous as the confirm button.
        .background {
            Color.clear
                .alert("deploy.plan.confirmTitle", isPresented: $confirming) {
                    Button(LocalizedStringKey(plan.prodConfirmKey), role: .destructive) { Task { await run(confirmed: true) } }
                        .accessibilityIdentifier("deploy.plan.confirm.yes")
                    Button("deploy.plan.confirmNo", role: .cancel) {}
                        .accessibilityIdentifier("deploy.plan.confirm.no")
                } message: {
                    Text("deploy.plan.confirmText \(plan.targetName) \(endpoint)")
                }
                .tint(Color.primary)
        }
        .navigationTitle("deploy.plan.title")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder private var blocks: some View {
        Section {
            ForEach(plan.blockers, id: \.serverPath) { blocker in
                Label {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: blocker.serverPath).font(.callout.monospaced()).fixedSize(horizontal: false, vertical: true)
                        Text(Self.blockText(blocker)).font(.rowMeta).foregroundStyle(Color.textSecondary)
                    }
                } icon: { Image(systemName: "lock.fill").foregroundStyle(Color.dueOverdue) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("deploy.plan.blocker")
            }
            if !plan.isFinished {
                switch plan.override {
                case .ownOldState:
                    Toggle("deploy.plan.overrideFirst", isOn: $override).accessibilityIdentifier("deploy.plan.override")
                case .serverChanges:
                    Toggle("deploy.plan.override", isOn: $override).accessibilityIdentifier("deploy.plan.override")
                case .impossible, .none:
                    Text("deploy.plan.hardLocked").foregroundStyle(Color.dueOverdue).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("deploy.plan.hardLocked")
                }
            }
        } header: { Text("deploy.plan.locked") } footer: {
            if !plan.isFinished, plan.override == .ownOldState || plan.override == .serverChanges {
                DeployFooterText(key: plan.override == .ownOldState ? "deploy.plan.lockedFirst" : "deploy.plan.lockedText")
            }
        }
    }

    @ViewBuilder private var actions: some View {
        Section {
            if running || plan.state == "running" {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text(rejecting ? "deploy.plan.rejecting" : "deploy.plan.running").foregroundStyle(Color.textSecondary)
                }
            } else if plan.state == "succeeded" {
                Label {
                    Text("deploy.plan.done \(plan.written.count)")
                } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.tileGreen) }
                .accessibilityIdentifier("deploy.plan.result")
            } else if plan.state == "failed" {
                Label {
                    Text(LocalizedStringKey(DeployProblem.textKey(code: plan.code))).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.dueOverdue) }
                .accessibilityIdentifier("deploy.plan.result")
                if !plan.written.isEmpty { Text("deploy.plan.failedWritten \(plan.written.count)").foregroundStyle(Color.textSecondary) }
            } else if plan.state == "rejected" {
                Text("deploy.plan.rejected").accessibilityIdentifier("deploy.plan.result")
            } else if plan.state == "expired" {
                Text("deploy.plan.expired").accessibilityIdentifier("deploy.plan.result")
            } else if plan.state == "superseded" {
                Text("deploy.plan.superseded").fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("deploy.plan.result")
            } else if canDecide, rejecting {
                rejectForm
            } else if canDecide {
                Button {
                    if plan.isProd { confirming = true } else { Task { await run(confirmed: false) } }
                } label: { Text(runTitle).frame(maxWidth: .infinity) }
                    .disabled(!runnable)
                    .accessibilityIdentifier("deploy.plan.run")
                if plan.state == "requested" {
                    // Neutral, so it does not look like the run button above (the app tint is the brand red).
                    Button { rejecting = true; errorKey = nil } label: { Text("deploy.plan.reject").frame(maxWidth: .infinity) }
                        .tint(Color.primary)
                        .accessibilityIdentifier("deploy.plan.reject")
                }
            } else if plan.state == "requested" {
                Label("deploy.plan.requested", systemImage: "hourglass").fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("deploy.plan.requested")
            }
            if let errorKey { DeployPlanError(key: errorKey) }
        } footer: {
            if !canDecide, !plan.isFinished { DeployFooterText(key: "deploy.plan.needsEdit") }
        }
    }

    /// Declining, with the reason for the plan's cards (without a card there is nowhere to keep one).
    @ViewBuilder private var rejectForm: some View {
        if plan.taskIDs?.isEmpty == false {
            TextField(accessible: "deploy.plan.reject.reason", text: $reason, axis: .vertical)
                .lineLimit(2...6)
                .focused($reasonFocused)
                .accessibilityIdentifier("deploy.plan.reject.reason")
            Text("deploy.plan.reject.reasonGoes").font(.rowMeta).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
        } else {
            Text("deploy.plan.reject.noCard").foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        Button(role: .destructive) { Task { await reject() } } label: { Text("deploy.plan.reject.go").frame(maxWidth: .infinity) }
            .accessibilityIdentifier("deploy.plan.reject.go")
        Button { rejecting = false } label: { Text("deploy.plan.confirmNo").frame(maxWidth: .infinity) }
            .tint(Color.primary)
            .accessibilityIdentifier("deploy.plan.reject.cancel")
            .id("deploy.plan.reject.cancel")
    }

    /// Request, then approve with the person's choice about the blocks; the answer comes after the run.
    private func run(confirmed: Bool) async {
        guard runnable, !plan.isProd || confirmed else { return }
        await decide { client in
            if plan.state == "planned" { plan = try await client.requestDeployPlan(id: plan.id) }
            plan = try await client.approveDeployPlan(id: plan.id, overrideDrift: plan.overridable && override, confirmProd: plan.isProd && confirmed)
        }
    }

    private func reject() async {
        await decide { client in
            plan = try await client.rejectDeployPlan(id: plan.id, reason: plan.taskIDs?.isEmpty == false ? reason : "")
        }
        if plan.state == "rejected" { rejecting = false }
    }

    /// One decision at a time. After a refusal or a lost answer the plan is read again, so the view shows what really
    /// happened; the waiting list and its count follow either way.
    private func decide(_ action: (APIClient) async throws -> Void) async {
        guard let client = model.client, !running else { return }
        running = true; errorKey = nil
        defer { running = false }
        do { try await action(client) }
        catch is CancellationError {}
        catch {
            errorKey = DeployProblem.textKey(error)
            if let now = try? await client.deployPlan(id: plan.id) { plan = now }
        }
        await model.refreshCommandSummary()
    }

    private static func blockText(_ blocker: DeployPlanBlocker) -> LocalizedStringKey {
        switch blocker.kind {
        case .serverNewer:
            if let date = blocker.serverModified { return "deploy.plan.block.server_newerAt \(date.formatted(date: .numeric, time: .shortened))" }
            return "deploy.plan.block.server_newer"
        case .unknownServerState: return "deploy.plan.block.unknown_server_state"
        case .serverChanged: return "deploy.plan.block.server_changed"
        case .serverDeleted: return "deploy.plan.block.server_deleted"
        case .symlink: return "deploy.plan.block.symlink"
        case .unverified: return "deploy.plan.block.unverified"
        }
    }
}

private struct PlanFileRow: View {
    let file: DeployPlanFile

    private var reason: LocalizedStringKey {
        switch file.reason {
        case .new: "deploy.plan.reason.new"
        case .changed: "deploy.plan.reason.changed"
        case .older: "deploy.plan.reason.older"
        case .drift: "deploy.plan.reason.drift"
        case .restore: "deploy.plan.reason.restore"
        case .remove: "deploy.plan.reason.remove"
        }
    }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: file.serverPath).font(.callout.monospaced()).fixedSize(horizontal: false, vertical: true)
                Text(reason).font(.rowMeta).foregroundStyle(file.reason == .drift ? Color.dueOverdue : Color.textSecondary)
            }
        } icon: {
            Image(systemName: file.isDelete ? "trash" : "arrow.up.circle")
                .foregroundStyle(file.isDelete ? Color.dueOverdue : Color.tileGreen)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("deploy.plan.file")
    }
}

private struct DeployFooterText: View {
    let key: LocalizedStringKey
    var body: some View {
        Text(key).foregroundStyle(Color.textSecondary).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
    }
}

private struct DeployPlanError: View {
    let key: String
    var body: some View {
        Label {
            Text(LocalizedStringKey(key)).fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.dueOverdue) }
        .accessibilityIdentifier("deploy.error")
    }
}

/// One file from the repository against the server: side by side, on a narrow screen one above the other.
struct DeployDiffView: View {
    let targetID: UUID
    let serverPath: String
    let repository: String?
    let ref: String?
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var diff: DeployDiff?
    @State private var lines: DeployLineDiff?
    @State private var errorKey: String?
    @State private var current: Int?

    private var stacked: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    if let lines, notice == nil {
                        ForEach(lines.rows) { DiffRow(row: $0, stacked: stacked).id($0.id) }
                    }
                }
                .padding(.vertical, Space.s)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        guard let row = lines?.next(after: current) else { return }
                        current = row
                        withAnimation { proxy.scrollTo(row, anchor: .top) }
                    } label: { Label("deploy.diff.next", systemImage: "arrow.down.to.line") }
                    .disabled(lines?.differences.isEmpty ?? true)
                    .accessibilityIdentifier("deploy.diff.next")
                }
            }
        }
        .navigationTitle(Text(verbatim: serverPath.split(separator: "/").last.map(String.init) ?? serverPath))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await load() }
    }

    /// Why nothing is shown, as a text key.
    private var notice: LocalizedStringKey? {
        if let errorKey { return LocalizedStringKey(errorKey) }
        if diff?.binary == true { return "deploy.diff.binary" }
        return nil
    }

    @ViewBuilder private var header: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(verbatim: serverPath).font(.callout.monospaced()).textSelection(.enabled)
            if let notice {
                Label {
                    Text(notice).fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "info.circle").foregroundStyle(Color.textSecondary) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("deploy.diff.notice")
            } else if let diff, let lines {
                Text("deploy.diff.eol \(Self.name(diff.repoEol)) \(Self.name(diff.serverEol))")
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("deploy.diff.eol")
                Group {
                    if !lines.differences.isEmpty { Text("deploy.diff.count \(lines.differences.count)") }
                    else if diff.repoEol != diff.serverEol, diff.repoText != nil, diff.serverText != nil { Text("deploy.diff.eolOnly") }
                    else { Text("deploy.noDiff") }
                }
                .font(.rowMeta).foregroundStyle(Color.textSecondary)
                .accessibilityIdentifier("deploy.diff.count")
                if diff.repoText == nil { Text("deploy.diff.missingRepo").font(.rowMeta).foregroundStyle(Color.textSecondary) }
                if diff.serverText == nil { Text("deploy.diff.missingServer").font(.rowMeta).foregroundStyle(Color.textSecondary) }
                if !stacked {
                    HStack(spacing: Space.s) {
                        Text("deploy.diff.side.repo").frame(maxWidth: .infinity, alignment: .leading)
                        Text("deploy.diff.side.server").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.rowMeta.weight(.semibold))
                    .accessibilityHidden(true)
                }
            } else {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text("deploy.diff.loading").foregroundStyle(Color.textSecondary)
                }
            }
        }
        .pageMargins()
        .padding(.bottom, Space.s)
    }

    private static func name(_ ending: DeployLineEnding?) -> String {
        switch ending {
        case .lf: "LF"
        case .crlf: "CRLF"
        case .mixed: String(localized: "deploy.diff.eol.mixed")
        case .none?: String(localized: "deploy.diff.eol.none")
        case nil: "–"
        }
    }

    private func load() async {
        guard diff == nil, let client = model.client else { return }
        do {
            let answer = try await client.deployDiff(targetID: targetID, serverPath: serverPath, repository: repository, ref: ref)
            if answer.ok {
                diff = answer
                lines = DeployLineDiff(repo: answer.repoText, server: answer.serverText)
            } else { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch is CancellationError {
        } catch { errorKey = DeployProblem.textKey(error) }
    }
}

private struct DiffRow: View {
    let row: DeployLineDiff.Row
    let stacked: Bool

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: 0) {
                if row.changed {
                    // Color alone does not say which side a line is from.
                    if let repo = row.repo { tagged(repo, side: "deploy.diff.side.repo", tint: Color.tileGreen) }
                    if let server = row.server { tagged(server, side: "deploy.diff.side.server", tint: Color.dueOverdue) }
                } else if let repo = row.repo {
                    line(repo, side: nil, tint: nil)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 0) {
                cell(row.repo, side: "deploy.diff.side.repo", tint: Color.tileGreen)
                cell(row.server, side: "deploy.diff.side.server", tint: Color.dueOverdue)
            }
        }
    }

    private func tagged(_ text: String, side: LocalizedStringKey, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(side).font(.caption2.weight(.semibold)).foregroundStyle(Color.textSecondary)
                .padding(.horizontal, Space.page).padding(.top, Space.xxs)
                .accessibilityHidden(true)
            line(text, side: side, tint: nil)
        }
        .background(tint.opacity(0.18))
    }

    private func cell(_ text: String?, side: LocalizedStringKey, tint: Color) -> some View {
        Group {
            if let text { line(text, side: row.changed ? side : nil, tint: row.changed ? tint : nil) }
            else { Color.hairline.opacity(0.3).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ text: String, side: LocalizedStringKey?, tint: Color?) -> some View {
        Text(verbatim: text.isEmpty ? " " : text)
            .font(.footnote.monospaced())
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.page)
            .padding(.vertical, Space.xxs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.map { $0.opacity(0.18) } ?? Color.clear)
            .accessibilityValue(side.map { Text($0) } ?? Text(verbatim: ""))
    }
}

#Preview("Sync, Light") {
    NavigationStack { DeploySyncPreview() }.environment(AppModel())
}

#Preview("Sync, Dark") {
    NavigationStack { DeploySyncPreview() }.environment(AppModel()).preferredColorScheme(.dark)
}

#Preview("Sync, breit", traits: .fixedLayout(width: 900, height: 500)) {
    NavigationStack { DeploySyncPreview(wide: true) }.environment(AppModel())
}

#Preview("Sync, accessibility5") {
    NavigationStack { DeploySyncPreview() }.environment(AppModel()).dynamicTypeSize(.accessibility5)
}

private struct DeploySyncPreview: View {
    var wide = false
    private let files = (try? JSONDecoder().decode([DeployCompareFile].self, from: Data(#"[{"path":"about.php","serverPath":"about.php","status":"changed","repoSize":4,"serverSize":4},{"path":"","serverPath":"assets/entwuerfe/startseite-alt.html","status":"serverOnly","serverSize":2048}]"#.utf8))) ?? []

    var body: some View {
        List {
            DeploySyncFilterRows(mode: .constant(.content), filter: .constant(DeployFilter()))
            ForEach(DeployTree.rows(files, toggled: [])) { row in
                switch row {
                case .folder(let folder, let depth): DeploySyncFolderRow(folder: folder, depth: depth, toggle: {}, choose: { _ in })
                case .file(let file, let depth):
                    DeploySyncFileRow(file: file, action: .constant(file.kind == .serverOnly ? .delete : .upload), wide: wide, depth: depth, open: {})
                }
            }
        }
    }
}
