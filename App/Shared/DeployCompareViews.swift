import SwiftUI
import TodoCore

/// Deploy targets of one project (created and changed in the web app); choosing one opens the read-only compare.
struct DeployTargetsSheet: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var targets: [DeployTargetInfo]?
    @State private var errorKey: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorKey {
                    Section { DeployErrorRow(key: errorKey) { Task { await load() } } }
                } else if let targets {
                    if targets.isEmpty {
                        Section {
                            Text("deploy.targets.empty")
                        } footer: { DeployFooter("deploy.targets.emptyHint") }
                    } else {
                        Section("deploy.targets") {
                            ForEach(targets) { target in
                                NavigationLink { DeployCompareView(target: target) } label: { DeployTargetRow(target: target) }
                                    .accessibilityIdentifier("deploy.target")
                            }
                        }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("deploy.title")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("deploy.close") { dismiss() } } }
            .task { await load() }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
        #endif
    }

    private func load() async {
        guard let client = model.client else { return }
        errorKey = nil
        do { targets = try await client.deployTargets(projectID: project.id) }
        catch is CancellationError {}
        catch { errorKey = DeployProblem.textKey(error) }
    }
}

/// Explanation below a section. A `List` on the Mac would cut it off after one line.
private struct DeployFooter: View {
    let key: LocalizedStringKey
    init(_ key: LocalizedStringKey) { self.key = key }

    var body: some View {
        Text(key).foregroundStyle(Color.textSecondary).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
    }
}

private struct DeployTargetRow: View {
    let target: DeployTargetInfo

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            AdaptiveStack(spacing: Space.s) {
                Text(verbatim: target.name).font(.rowTitle.weight(.semibold))
                Text(LocalizedStringKey(target.stage == "prod" ? "deploy.stage.prod" : "deploy.stage.test"))
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                Text(verbatim: target.protocolLabel).font(.rowMeta).foregroundStyle(Color.textSecondary)
            }
            Text(verbatim: target.endpoint).font(.caption.monospaced()).foregroundStyle(Color.textSecondary)
        }
    }
}

private struct DeployErrorRow: View {
    let key: String
    var retry: (() -> Void)?

    var body: some View {
        Label {
            Text(LocalizedStringKey(key)).fixedSize(horizontal: false, vertical: true)
        } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.dueOverdue) }
        .accessibilityIdentifier("deploy.error")
        if let retry {
            Button("deploy.retry", action: retry).accessibilityIdentifier("deploy.retry")
        }
    }
}

/// Read-only compare of one target with a branch or commit on GitHub: the server reads GitHub, nothing leaves this device.
struct DeployCompareView: View {
    let target: DeployTargetInfo
    @Environment(AppModel.self) private var model
    @State private var info: DeployGitHubInfo?
    @State private var repository = ""
    @State private var branch = ""
    @State private var typed = ""
    @State private var loading = true
    @State private var comparing = false
    @State private var errorKey: String?
    @State private var result: DeployCompareResult?
    @State private var onlyDifferences = false
    /// Only the answer to the latest question for branches counts (the repository may be switched meanwhile).
    @State private var asked = 0
    /// The target after its excludes were saved here.
    @State private var edited: DeployTargetInfo?
    /// What happens to each file (card EABB035C); files without an entry keep their default.
    @State private var chosen: [String: DeployFileAction] = [:]
    @State private var planning = false
    @State private var plan: DeployPlan?
    @State private var showPlan = false
    @State private var diffFile: DiffTarget?
    private var shown: DeployTargetInfo { edited ?? target }

    private var ready: Bool { info?.ok == true && info?.repository == repository }

    var body: some View {
        List {
            Section {
                Label {
                    Text("deploy.readonly").fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "eye").foregroundStyle(Color.textSecondary) }
            } footer: { DeployFooter("deploy.hint") }
            Section {
                NavigationLink { DeployExcludesView(target: shown) { edited = $0 } } label: {
                    LabeledContent("deploy.excludes.title") { Text(verbatim: "\(shown.rules?.excludes.count ?? 0)") }
                }
                .accessibilityIdentifier("deploy.excludes")
            }
            if let repositories = info?.repositories, !repositories.isEmpty { choice(repositories) }
            actions
            if let result, result.ok { results(result) }
        }
        .navigationTitle(Text(verbatim: target.name))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        #endif
        .navigationDestination(isPresented: $showPlan) {
            if let plan { DeployPlanView(plan: plan, canManage: canManage) }
        }
        .navigationDestination(item: $diffFile) { file in
            DeployDiffView(targetID: target.id, serverPath: file.path, repository: result?.source?.repository, ref: result?.source?.ref)
        }
        .task { await model.directory.load(target.projectID, model) }
        .task { if info == nil { await load(nil) } }
    }

    private struct DiffTarget: Hashable { let path: String }

    /// The server uploads to test targets only so far (deploy_stage_not_supported).
    private var uploadable: Bool { target.stage == "test" }

    /// Approving needs manage; the server decides in the end.
    private var canManage: Bool { model.directory.role(target.projectID) == .manage }

    private func choice(_ repositories: [String]) -> some View {
        Section {
            Picker("deploy.repository", selection: Binding(get: { repository }, set: { name in
                guard name != repository else { return }
                repository = name
                Task { await load(name) }
            })) {
                ForEach(repositories, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .disabled(comparing || repositories.count < 2)
            .accessibilityIdentifier("deploy.repository")
            Picker("deploy.branch", selection: $branch) {
                ForEach(info?.branches ?? [], id: \.self) { name in
                    if name == info?.defaultBranch { Text("deploy.defaultBranch \(name)").tag(name) } else { Text(verbatim: name).tag(name) }
                }
            }
            .disabled(comparing || !ready || !typed.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("deploy.branch")
            TextField(accessible: "deploy.ref", text: $typed)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.go)
                #endif
                .onSubmit { Task { await compare() } }
                .disabled(comparing)
                .accessibilityIdentifier("deploy.ref")
        } footer: { DeployFooter("deploy.refHint") }
    }

    @ViewBuilder private var actions: some View {
        Section {
            if loading || comparing {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text(comparing ? "deploy.comparing" : "deploy.loading").foregroundStyle(Color.textSecondary)
                }
            }
            if let errorKey { DeployErrorRow(key: errorKey, retry: ready || loading ? nil : { Task { await load(repository.isEmpty ? nil : repository) } }) }
            if ready {
                Button { Task { await compare() } } label: {
                    Text(result == nil ? "deploy.start" : "deploy.again").frame(maxWidth: .infinity)
                }
                .disabled(comparing || loading)
                .accessibilityIdentifier("deploy.start")
                Button { Task { await planUpload(selection: nil) } } label: {
                    Text(LocalizedStringKey(target.stage == "prod" ? "deploy.uploadAll.prod" : "deploy.uploadAll.test")).frame(maxWidth: .infinity)
                }
                .disabled(comparing || loading || planning || !uploadable)
                .accessibilityIdentifier("deploy.uploadAll")
            }
            if planning {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text("deploy.planning").foregroundStyle(Color.textSecondary)
                }
            }
        } footer: { if ready { DeployFooter(uploadable ? "deploy.uploadAll.hint" : "deploy.error.deploy_stage_not_supported") } }
    }

    @ViewBuilder private func results(_ result: DeployCompareResult) -> some View {
        Section("deploy.result") {
            if let source = result.source {
                Group {
                    if source.isCommitChoice { Text("deploy.source.commit \(source.repository) \(source.shortCommit)") }
                    else { Text("deploy.source.branch \(source.repository) \(source.ref) \(source.shortCommit)") }
                }
                .textSelection(.enabled)
                .accessibilityIdentifier("deploy.source")
            }
            Toggle("deploy.onlyDiff", isOn: $onlyDifferences).accessibilityIdentifier("deploy.onlyDiff")
            if result.groups(onlyDifferences: onlyDifferences).isEmpty { Text("deploy.noDiff").foregroundStyle(Color.textSecondary) }
        }
        let selection = DeploySelection(files: result.files ?? [], chosen: chosen)
        Section {
            Button { Task { await planUpload(selection: selection) } } label: { Text("deploy.sync").frame(maxWidth: .infinity) }
                .disabled(selection.isEmpty || planning || comparing || !uploadable)
                .accessibilityIdentifier("deploy.sync")
        } footer: { DeployFooter("deploy.sync.hint") }
        ForEach(result.groups(onlyDifferences: onlyDifferences), id: \.status) { group in
            Section {
                ForEach(group.files, id: \.serverPath) { file in
                    DeploySyncFileRow(
                        file: file,
                        action: Binding(get: { chosen[file.serverPath] ?? file.defaultAction }, set: { chosen[file.serverPath] = $0 }),
                        open: { diffFile = DiffTarget(path: file.serverPath) })
                }
            } header: { Text(Self.countKey(group.status, group.files.count)).accessibilityIdentifier("deploy.group.\(group.status.rawValue)") }
        }
    }

    private static func countKey(_ status: DeployFileStatus, _ n: Int) -> LocalizedStringKey {
        switch status {
        case .changed: "deploy.count.changed \(n)"
        case .new: "deploy.count.new \(n)"
        case .serverOnly: "deploy.count.serverOnly \(n)"
        case .unverified: "deploy.count.unverified \(n)"
        case .same: "deploy.count.same \(n)"
        }
    }

    private func load(_ wanted: String?) async {
        guard let client = model.client else { return }
        asked += 1
        let mine = asked
        loading = true; errorKey = nil; result = nil
        do {
            let answer = try await client.deployGitHub(targetID: target.id, repository: wanted)
            guard mine == asked else { return }
            // A refused repository keeps the list, so another one can be chosen.
            let repositories = answer.repositories.isEmpty ? info?.repositories ?? [] : answer.repositories
            info = DeployGitHubInfo(ok: answer.ok, code: answer.code, repositories: repositories, repository: answer.repository,
                                    defaultBranch: answer.defaultBranch, branches: answer.branches, more: answer.more)
            repository = answer.repository ?? wanted ?? repositories.first ?? ""
            branch = answer.defaultBranch ?? ""
            if !answer.ok { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch is CancellationError {
            return
        } catch {
            guard mine == asked else { return }
            info = nil
            errorKey = DeployProblem.textKey(error)
        }
        loading = false
    }

    /// Plans the upload (nothing is written); without a selection the default branch and everything that differs.
    private func planUpload(selection: DeploySelection?) async {
        guard let client = model.client, !planning, !comparing else { return }
        planning = true; errorKey = nil
        defer { planning = false }
        do {
            let answer = try await client.planDeploy(targetID: target.id, repository: selection == nil ? repository : result?.source?.repository ?? repository,
                                                     ref: selection == nil ? nil : result?.source?.ref, selection: selection)
            if answer.ok, let made = answer.plan { plan = made; showPlan = true }
            else { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch is CancellationError {
        } catch { errorKey = DeployProblem.textKey(error) }
    }

    private func compare() async {
        guard let client = model.client, ready, !comparing, !loading else { return }
        comparing = true; errorKey = nil; result = nil; chosen = [:]
        defer { comparing = false }
        do {
            let answer = try await client.compareDeployTarget(id: target.id, repository: repository,
                                                              ref: DeployCompareChoice.ref(branch: branch, typed: typed))
            if answer.ok { result = answer } else { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch is CancellationError {
        } catch {
            errorKey = DeployProblem.textKey(error)
        }
    }
}

/// The target's own excludes, one pattern per line (card 2A06456E). Saving needs manage at the project; the server checks it.
struct DeployExcludesView: View {
    let onSaved: (DeployTargetInfo) -> Void
    @Environment(AppModel.self) private var model
    @State private var target: DeployTargetInfo
    @State private var text: String
    @State private var saving = false
    @State private var errorKey: String?
    @State private var saved = false

    init(target: DeployTargetInfo, onSaved: @escaping (DeployTargetInfo) -> Void) {
        self.onSaved = onSaved
        _target = State(initialValue: target)
        _text = State(initialValue: (target.rules?.excludes ?? []).joined(separator: "\n"))
    }

    private var changed: Bool { target.rules != nil && DeployRulesInfo.lines(text) != (target.rules?.excludes ?? []) }

    var body: some View {
        List {
            if target.rules == nil {
                Section { Text("deploy.excludes.unavailable").fixedSize(horizontal: false, vertical: true) }
            } else {
                Section {
                    TextEditor(text: $text)
                        .font(.body.monospaced())
                        .frame(minHeight: 160)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityLabel(Text("deploy.excludes.own"))
                        .accessibilityIdentifier("deploy.excludes.editor")
                        .onChange(of: text) { saved = false }
                } header: { Text("deploy.excludes.own") } footer: { DeployFooter("deploy.excludes.hint") }
                if !target.defaultExcludes.isEmpty {
                    Section {
                        Text(verbatim: target.defaultExcludes.joined(separator: "   "))
                            .font(.caption.monospaced()).foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("deploy.excludes.defaults")
                    } header: { Text("deploy.excludes.defaults") } footer: { DeployFooter("deploy.excludes.defaultsHint") }
                }
            }
            if let errorKey { Section { DeployErrorRow(key: errorKey) } }
            if saved {
                Section {
                    Label("deploy.excludes.saved", systemImage: "checkmark.circle.fill").accessibilityIdentifier("deploy.excludes.saved")
                }
            }
        }
        .navigationTitle("deploy.excludes.title")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("deploy.excludes.save") { Task { await save() } }
                    .disabled(!changed || saving)
                    .accessibilityIdentifier("deploy.excludes.save")
            }
        }
    }

    private func save() async {
        guard let client = model.client, changed, !saving else { return }
        saving = true
        errorKey = nil
        defer { saving = false }
        do {
            let next = try await client.saveDeployExcludes(target, excludes: DeployRulesInfo.lines(text))
            target = next
            text = (next.rules?.excludes ?? []).joined(separator: "\n")
            saved = true
            onSaved(next)
        } catch APIError.forbidden {
            errorKey = "deploy.excludes.forbidden"
        } catch is CancellationError {
        } catch { errorKey = DeployProblem.textKey(error) }
    }
}

#Preview("Abgleich, Light") {
    NavigationStack { DeployTargetsPreview() }
}

#Preview("Abgleich, Dark") {
    NavigationStack { DeployTargetsPreview() }.preferredColorScheme(.dark)
}

#Preview("Abgleich, accessibility5") {
    NavigationStack { DeployTargetsPreview() }.dynamicTypeSize(.accessibility5)
}

private struct DeployTargetsPreview: View {
    var body: some View {
        List {
            Section("deploy.targets") {
                if let target = try? JSONDecoder().decode(DeployTargetInfo.self, from: Data(#"{"id":"11111111-2222-3333-4444-555555555555","name":"Webseite Test","stage":"test","protocol":"sftp","host":"203.0.113.10","port":22,"basePath":"site","username":"deploy"}"#.utf8)) {
                    DeployTargetRow(target: target)
                }
            }
            Section { DeployErrorRow(key: "deploy.error.deploy_github_branch_missing") }
        }
    }
}
