import SwiftUI
import TodoCore

/// Deploy targets of one project (created and changed in the web app); choosing one opens the read-only compare.
struct DeployTargetsSheet: View {
    let project: Project
    /// Open this waiting plan right away (tapped notification); "back" leads to the targets.
    var planID: UUID?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var targets: [DeployTargetInfo]?
    @State private var errorKey: String?
    @State private var plan: DeployPlan?
    @State private var showPlan = false
    @State private var planErrorKey: String?

    /// iPhone: shown in place as the Deploy tab of the project, not as a sheet; the project head, which scrolls with the page.
    var head: AnyView?

    /// iPhone (card FC0F92F0): like the deploy tab of the web app, the chosen target is compared right on the page.
    @State private var chosenTarget: UUID?

    private var phoneTarget: DeployTargetInfo? {
        guard PhoneLook.on, planID == nil else { return nil }
        return targets?.first { $0.id == chosenTarget } ?? targets?.first
    }

    var body: some View {
        if head != nil {
            page // the Deploy tab of the project page (iPhone): its navigation stack and title stay
        } else {
            NavigationStack {
                page
                    .navigationTitle("deploy.title")
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("deploy.close") { dismiss() } } }
            }
            #if os(macOS)
            .frame(minWidth: 760, minHeight: 560)
            #endif
            .modifier(DeploySheetSize())
        }
    }

    private var page: some View {
        content
            .navigationDestination(isPresented: $showPlan) {
                if let plan {
                    DeployPlanView(plan: plan, canDecide: model.directory.role(project.id).map { $0 >= .edit } ?? false,
                                   endpoint: targets?.first { $0.id == plan.targetID }?.endpoint ?? "",
                                   projectName: project.name)
                }
            }
            .task { if targets == nil { await load() } }
            .task { if plan == nil { await loadPlan() } }
    }

    @ViewBuilder private var content: some View {
        #if os(iOS)
        if let target = phoneTarget, let targets {
            DeployCompareView(target: target, picker: AnyView(PhoneDeployPicker(targets: targets, chosen: target.id) { chosenTarget = $0 }), head: head)
                .id(target.id)
        } else if PhoneLook.on, planID == nil, targets?.isEmpty == true {
            PhoneDeployStart(project: project, head: head)
        } else {
            VStack(spacing: 0) { head; list }
        }
        #else
        list
        #endif
    }

    private var list: some View {
            List {
                if let planErrorKey {
                    Section { DeployErrorRow(key: planErrorKey) { Task { await loadPlan() } } }
                } else if planID != nil, plan == nil {
                    Section {
                        HStack(spacing: Space.s) {
                            ProgressView()
                            Text("deploy.plan.loading").foregroundStyle(Color.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("deploy.plan.loading")
                    }
                }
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
    }

    private func load() async {
        guard let client = model.client else { return }
        errorKey = nil
        do { targets = try await client.deployTargets(projectID: project.id) }
        catch is CancellationError {}
        catch { errorKey = DeployProblem.textKey(error) }
    }

    /// The plan of the notification, as it is now (decided or replaced meanwhile: the plan view says so).
    private func loadPlan() async {
        guard let planID, let client = model.client else { return }
        planErrorKey = nil
        await model.directory.load(project.id, model)
        // The production confirmation names the target's address.
        if targets == nil { await load() }
        do {
            plan = try await client.deployPlan(id: planID)
            showPlan = true
        } catch is CancellationError {
        // The plan itself is gone or out of reach: the same words as for a project that is.
        } catch APIError.notFound, APIError.forbidden { planErrorKey = "notice.deployPushMissing"
        } catch { planErrorKey = DeployProblem.textKey(error) }
    }
}

/// A large sheet on the iPad, so repository, action and server fit beside each other.
private struct DeploySheetSize: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, macOS 15.0, *) { content.presentationSizing(.page) } else { content }
    }
}

/// Explanation below a section. A `List` on the Mac would cut it off after one line.
struct DeployFooter: View {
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

struct DeployErrorRow: View {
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
    /// iPhone: the target picker of the web app stands in the first card of the page.
    var picker: AnyView?
    /// Shown inside the project page (its head): the page keeps its own title.
    var head: AnyView?
    @State var comparedAt: Date?
    /// iPhone: waiting approvals of this target, as the web app shows them above the comparison.
    @State var plans: [DeployPlan]?
    @State var plansFailed = false
    @State var cancelled = false
    @State var compareTask: Task<Void, Never>?
    @State var showSourceSettings = false
    @Environment(AppModel.self) var model
    @State var info: DeployGitHubInfo?
    @State var repository = ""
    @State var branch = ""
    @State var typed = ""
    @State var loading = true
    @State var comparing = false
    @State var errorKey: String?
    @State var result: DeployCompareResult?
    @State var filter = DeployFilter()
    @State var mode = DeployCompareMode.content
    /// Folders the person opened or closed.
    @State var toggled: Set<String> = []
    @State var syncing = false
    @State var pullRequest: DeployPullRequestResult?
    @State var syncErrorKey: String?
    /// A plan made beside a pull request, opened by the person.
    @State var waitingPlan = false
    @State var width: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Only the answer to the latest question for branches counts (the repository may be switched meanwhile).
    @State var asked = 0
    /// The target after its excludes were saved here.
    @State var edited: DeployTargetInfo?
    /// What happens to each file (card EABB035C); files without an entry keep their default.
    @State var chosen: [String: DeployFileAction] = [:]
    @State var planning = false
    @State var plan: DeployPlan?
    @State var showPlan = false
    @State var diffFile: DiffTarget?
    var shown: DeployTargetInfo { edited ?? target }

    var ready: Bool { info?.ok == true && info?.repository == repository }
    /// Repository, action and server beside each other (iPad in landscape, Mac).
    private var wide: Bool { width >= 620 && !typeSize.isAccessibilitySize }

    var body: some View {
        page
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle(Text(verbatim: head == nil ? target.name : ""))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        #endif
        .navigationDestination(isPresented: $showPlan) {
            if let plan { DeployPlanView(plan: plan, canDecide: canDecide, endpoint: shown.endpoint,
                                           projectName: model.projects.first { $0.id == target.projectID }?.name ?? "") }
        }
        .navigationDestination(item: $diffFile) { file in
            DeployDiffView(targetID: target.id, serverPath: file.path, repository: result?.source?.repository, ref: result?.source?.commit)
        }
        .task { await model.directory.load(target.projectID, model) }
        .task { if info == nil { await load(nil) } }
    }

    @ViewBuilder private var page: some View {
        #if os(iOS)
        if PhoneLook.on { phonePage } else { list }
        #else
        list
        #endif
    }

    private var list: some View {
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
    }

    struct DiffTarget: Hashable { let path: String }

    /// Test targets, and production only encrypted (ADR 0045); the plan view asks for the confirmation.
    var uploadable: Bool { shown.writable }

    /// Approving and declining need edit (deploy.yaml 1.13.0); the server decides in the end.
    var canDecide: Bool { model.directory.role(target.projectID).map { $0 >= .edit } ?? false }

    func choice(_ repositories: [String]) -> some View {
        Section {
            Picker("deploy.repository", selection: Binding(get: { repository }, set: { name in
                guard name != repository else { return }
                repository = name
                Task { await load(name) }
            })) {
                ForEach(repositories, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .disabled(comparing || syncing || repositories.count < 2)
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
                .disabled(comparing || loading || syncing)
                .accessibilityIdentifier("deploy.start")
                Button { Task { await planUpload() } } label: {
                    Text(LocalizedStringKey(target.stage == "prod" ? "deploy.uploadAll.prod" : "deploy.uploadAll.test")).frame(maxWidth: .infinity)
                }
                .disabled(comparing || loading || planning || syncing || !uploadable)
                .accessibilityIdentifier("deploy.uploadAll")
            }
            if planning {
                HStack(spacing: Space.s) {
                    ProgressView()
                    Text("deploy.planning").foregroundStyle(Color.textSecondary)
                }
            }
        } footer: { if ready { DeployFooter(uploadable ? "deploy.uploadAll.hint" : "deploy.prod.plain") } }
    }

    /// Head, switches, the sync bar and the files grouped by folder.
    @ViewBuilder private func results(_ result: DeployCompareResult) -> some View {
        // By content (the server's answer) or by size; the shown and the synchronised files are the same list.
        let files = (result.files ?? []).compared(by: mode)
        let selection = DeploySelection(files: files, chosen: chosen)
        let rows = DeployTree.rows(files.filter(filter.shows), toggled: toggled)
        Section("deploy.result") {
            DeploySyncHead(source: result.source, endpoint: shown.endpoint, wide: wide)
            DeploySyncFilterRows(mode: $mode, filter: $filter)
        }
        Section {
            DeploySyncBar(
                selection: selection, busy: syncing,
                // Fetching works on every target; uploads and deletes need a writable one (no plain FTP on production).
                disabled: selection.isEmpty || syncing || planning || comparing || (selection.changesServer && !uploadable),
                pullRequest: pullRequest, errorKey: syncErrorKey,
                openPlan: waitingPlan ? { showPlan = true } : nil,
                run: { Task { await sync(result, files) } })
        } footer: { DeployFooter("deploy.sync.hint") }
        Section {
            if rows.isEmpty {
                Text(files.allSatisfy { $0.kind == .same } ? "deploy.noDiff" : "deploy.noMatch").foregroundStyle(Color.textSecondary)
            }
            ForEach(rows) { row in
                switch row {
                case .folder(let folder, let depth):
                    DeploySyncFolderRow(folder: folder, depth: depth, toggle: { toggled.formSymmetricDifference([folder.path]) },
                                        choose: { chosen.merge($0) { _, new in new } })
                case .file(let file, let depth):
                    DeploySyncFileRow(
                        file: file,
                        action: Binding(get: { file.action(in: chosen) }, set: { chosen[file.serverPath] = $0 }),
                        wide: wide, depth: depth,
                        open: { diffFile = DiffTarget(path: file.serverPath) })
                }
            }
        }
    }

    /// Fetched files first (a pull request, nothing on the server changes), then one plan for uploads and deletions.
    func sync(_ result: DeployCompareResult, _ files: [DeployCompareFile]) async {
        guard let client = model.client, !syncing, !planning, !comparing else { return }
        syncing = true; syncErrorKey = nil; waitingPlan = false
        defer { syncing = false }
        // The compared commit, so the plan is exactly what the person saw.
        let outcome = await client.syncDeploy(targetID: target.id, repository: result.source?.repository ?? repository,
                                              ref: result.source?.commit, files: files, chosen: chosen)
        for path in outcome.fetched { chosen[path] = .skip }
        if let made = outcome.pullRequest { pullRequest = made }
        syncErrorKey = outcome.errorKey
        guard let made = outcome.plan else { return }
        plan = made
        // With a pull request to show the person stays here.
        if pullRequest == nil { showPlan = true } else { waitingPlan = true }
    }

    func load(_ wanted: String?) async {
        guard let client = model.client else { return }
        asked += 1
        let mine = asked
        loading = true; errorKey = nil; result = nil; pullRequest = nil; syncErrorKey = nil; waitingPlan = false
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
        // The web app compares as soon as the page is open.
        if PhoneLook.on, ready { startCompare() }
    }

    var projectName: String { model.projects.first { $0.id == target.projectID }?.name ?? "" }

    func loadPlans() async {
        guard let client = model.client else { return }
        do { plans = try await client.deployPlans(targetID: target.id); plansFailed = false }
        catch is CancellationError {}
        // A reader may not see the history; the locked card already says why.
        catch APIError.forbidden { plansFailed = false }
        catch { plansFailed = true }
    }

    func startCompare() {
        compareTask?.cancel()
        compareTask = Task { await compare() }
    }

    /// Plans the upload of the default branch with everything that differs (nothing is written).
    func planUpload() async {
        guard let client = model.client, !planning, !comparing, !syncing else { return }
        planning = true; errorKey = nil; waitingPlan = false
        defer { planning = false }
        do {
            let answer = try await client.planDeploy(targetID: target.id, repository: repository, ref: nil, selection: nil)
            if answer.ok, let made = answer.plan { plan = made; showPlan = true }
            else { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch is CancellationError {
        } catch { errorKey = DeployProblem.textKey(error) }
    }

    func compare() async {
        guard let client = model.client, ready, !comparing, !loading else { return }
        comparing = true; cancelled = false; errorKey = nil; result = nil; chosen = [:]; toggled = []
        pullRequest = nil; syncErrorKey = nil; waitingPlan = false
        defer { comparing = false }
        do {
            let answer = try await client.compareDeployTarget(id: target.id, repository: repository,
                                                              ref: DeployCompareChoice.ref(branch: branch, typed: typed))
            if answer.ok { result = answer; comparedAt = Date() } else { errorKey = DeployProblem.textKey(code: answer.code) }
        } catch {
            if Task.isCancelled { cancelled = true } else if !(error is CancellationError) { errorKey = DeployProblem.textKey(error) }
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
