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

    private var ready: Bool { info?.ok == true && info?.repository == repository }

    var body: some View {
        List {
            Section {
                Label {
                    Text("deploy.readonly").fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "eye").foregroundStyle(Color.textSecondary) }
            } footer: { DeployFooter("deploy.hint") }
            if let repositories = info?.repositories, !repositories.isEmpty { choice(repositories) }
            actions
            if let result, result.ok { results(result) }
        }
        .navigationTitle(Text(verbatim: target.name))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        #endif
        .task { if info == nil { await load(nil) } }
    }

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
            }
        }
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
        ForEach(result.groups(onlyDifferences: onlyDifferences), id: \.status) { group in
            Section {
                ForEach(group.files, id: \.serverPath) { DeployFileRow(file: $0) }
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

    private func compare() async {
        guard let client = model.client, ready, !comparing, !loading else { return }
        comparing = true; errorKey = nil; result = nil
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

private struct DeployFileRow: View {
    let file: DeployCompareFile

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
        Label {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: file.serverPath).font(.callout.monospaced())
                    .foregroundStyle(file.kind == .same ? Color.textSecondary : Color.primary)
                if file.kind != .same, file.repoSize != nil || file.serverSize != nil {
                    AdaptiveStack(spacing: Space.s) {
                        if let size = file.repoSize { Text("deploy.size.repo \(size)") }
                        if let size = file.serverSize { Text("deploy.size.server \(size)") }
                    }
                    .font(.rowMeta).foregroundStyle(Color.textSecondary)
                }
            }
        } icon: { Image(systemName: symbol.name).foregroundStyle(symbol.tint) }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(status))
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
