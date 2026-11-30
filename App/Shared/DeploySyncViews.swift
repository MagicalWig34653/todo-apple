import SwiftUI
import TodoCore

// Upload and sync view of a deploy target (card EABB035C): a choice per file, the preview of a plan with its blocks, the run and
// the diff of one file. The server checks every right and every block; this only shows and offers what will work.

private func actionTitle(_ action: DeployFileAction) -> LocalizedStringKey {
    switch action {
    case .upload: "deploy.action.upload"
    case .delete: "deploy.action.delete"
    case .skip: "deploy.action.skip"
    }
}

private func actionSymbol(_ action: DeployFileAction) -> String {
    switch action {
    case .upload: "arrow.up.circle"
    case .delete: "trash"
    case .skip: "minus.circle"
    }
}

/// One file of the compare: tapping the name opens the diff, the menu chooses what happens to it.
struct DeploySyncFileRow: View {
    let file: DeployCompareFile
    @Binding var action: DeployFileAction
    let open: () -> Void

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

    var body: some View {
        // The choice sits below the file: beside it, long paths and "Auf dem Server löschen" do not fit an iPhone.
        VStack(alignment: .leading, spacing: Space.xs) {
            Button(action: open) {
                Label {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: file.serverPath).font(.callout.monospaced())
                            .foregroundStyle(file.kind == .same ? Color.textSecondary : Color.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if file.held != nil {
                            Text("deploy.held").font(.rowMeta).foregroundStyle(Color.textSecondary)
                        }
                        if file.kind != .same, file.repoSize != nil || file.serverSize != nil || file.serverModified != nil {
                            VStack(alignment: .leading, spacing: 0) {
                                if let size = file.repoSize { Text("deploy.size.repo \(size)") }
                                if let size = file.serverSize { Text("deploy.size.server \(size)") }
                                if let date = file.serverModified { Text("deploy.serverDate \(date.formatted(date: .numeric, time: .shortened))") }
                            }
                            .font(.rowMeta).foregroundStyle(Color.textSecondary)
                        }
                    }
                } icon: { Image(systemName: symbol.name).foregroundStyle(symbol.tint) }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .tapTarget()
            .accessibilityValue(Text(status))
            .accessibilityHint(Text("deploy.file.openHint"))
            .accessibilityIdentifier("deploy.file")
            if !file.actions.isEmpty {
                Picker(selection: $action) {
                    ForEach(file.actions, id: \.self) { Label(actionTitle($0), systemImage: actionSymbol($0)).tag($0) }
                } label: { Text("deploy.action \(file.serverPath)") }
                .pickerStyle(.menu)
                .labelsHidden()
                .tapTarget()
                .frame(maxWidth: .infinity, alignment: .trailing)
                // A menu picker names neither itself nor its choice to VoiceOver once its label is hidden.
                .accessibilityLabel(Text("deploy.action \(file.serverPath)"))
                .accessibilityValue(Text(actionTitle(action)))
                .accessibilityIdentifier("deploy.action.\(file.serverPath)")
            }
        }
    }
}

/// Preview of a plan: counts, files with the reason, blocks, and the way to run it (manage) or to ask for approval (edit).
struct DeployPlanView: View {
    let canManage: Bool
    @Environment(AppModel.self) private var model
    @State private var plan: DeployPlan
    @State private var override = false
    @State private var running = false
    @State private var errorKey: String?

    init(plan: DeployPlan, canManage: Bool) {
        _plan = State(initialValue: plan)
        self.canManage = canManage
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
        List {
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
            if running {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text("deploy.plan.running").foregroundStyle(Color.textSecondary)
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
            } else if plan.state == "requested", !canManage {
                Label("deploy.plan.requested", systemImage: "hourglass").fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("deploy.plan.requested")
            } else if canManage {
                Button { Task { await run() } } label: { Text(runTitle).frame(maxWidth: .infinity) }
                    .disabled(!runnable)
                    .accessibilityIdentifier("deploy.plan.run")
            } else {
                Button { Task { await ask() } } label: { Text("deploy.plan.request").frame(maxWidth: .infinity) }
                    .disabled(nothing)
                    .accessibilityIdentifier("deploy.plan.request")
            }
            if let errorKey { DeployPlanError(key: errorKey) }
        } footer: {
            if !canManage, !plan.isFinished { DeployFooterText(key: "deploy.plan.needsManage") }
        }
    }

    /// Request, then approve with the person's choice about the blocks; the answer comes after the run.
    private func run() async {
        guard let client = model.client, runnable, !running else { return }
        running = true; errorKey = nil
        defer { running = false }
        do {
            if plan.state == "planned" { plan = try await client.requestDeployPlan(id: plan.id) }
            plan = try await client.approveDeployPlan(id: plan.id, overrideDrift: plan.overridable && override)
        } catch is CancellationError {
        } catch { errorKey = DeployProblem.textKey(error) }
    }

    private func ask() async {
        guard let client = model.client, !nothing, !running else { return }
        running = true; errorKey = nil
        defer { running = false }
        do { plan = try await client.requestDeployPlan(id: plan.id) }
        catch is CancellationError {}
        catch { errorKey = DeployProblem.textKey(error) }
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

#Preview("Sync, accessibility5") {
    NavigationStack { DeploySyncPreview() }.environment(AppModel()).dynamicTypeSize(.accessibility5)
}

private struct DeploySyncPreview: View {
    private let files = (try? JSONDecoder().decode([DeployCompareFile].self, from: Data(#"[{"path":"about.php","serverPath":"about.php","status":"changed","repoSize":4,"serverSize":4},{"path":"","serverPath":"assets/entwuerfe/startseite-alt.html","status":"serverOnly","serverSize":2048}]"#.utf8))) ?? []

    var body: some View {
        List(files, id: \.serverPath) { file in
            DeploySyncFileRow(file: file, action: .constant(file.kind == .serverOnly ? .delete : .upload), open: {})
        }
    }
}
