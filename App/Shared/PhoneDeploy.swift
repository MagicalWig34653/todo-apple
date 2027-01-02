import SwiftUI
import TodoCore

#if os(iOS)
/// The target picker of `DeployTab.svelte`: keys in a well, or just the name when there is one target.
struct PhoneDeployPicker: View {
    let targets: [DeployTargetInfo]
    let chosen: UUID
    let choose: (UUID) -> Void

    private func label(_ target: DeployTargetInfo) -> String {
        let stage = String(localized: target.stage == "prod" ? "deploy.stage.prod" : "deploy.stage.test")
        return target.name == stage ? target.name : "\(target.name) · \(stage)"
    }

    private var keys: some View {
        ForEach(targets) { target in
            Button { choose(target.id) } label: {
                Text(verbatim: label(target)).font(PWA.font(13, .semibold, relativeTo: .footnote))
            }
            .buttonStyle(Choice(on: target.id == chosen))
            .accessibilityAddTraits(target.id == chosen ? .isSelected : [])
            .accessibilityIdentifier("deploy.target")
        }
    }

    var body: some View {
        Group {
            if targets.count > 1 {
                // Side by side as in the web app; large text or long names stack them.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) { keys }.fixedSize(horizontal: true, vertical: false).padding(6).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityElement(children: .contain)
                    VStack(spacing: 2) { keys }.padding(6).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityElement(children: .contain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let target = targets.first {
                Text(verbatim: label(target)).font(PWA.font(14, .semibold, relativeTo: .subheadline)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(PWA.text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The chosen target stands as a raised key, the others are flat (`secondary` and `ghost` of the web app).
    private struct Choice: ButtonStyle {
        let on: Bool
        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            configuration.label
                .padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                            .background(PWA.keyRim, in: shape.offset(y: 3))
                    }
                }
                .contentShape(shape)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}

/// The phone view of `DeployComparison.svelte`: connection, waiting approvals, the one action, what differs, then the files.
/// The state and the steps are those of `DeployCompareView`; only the look differs.
extension DeployCompareView {
    var phonePage: some View {
        ScrollView {
            head
            LazyVStack(alignment: .leading, spacing: 12) {
                phoneHead
                phonePending
                if locked {
                    phoneLocked
                } else {
                    if loading || comparing { phoneProgress }
                    if cancelled { note(Text("pwa.deploy.cancelled")) }
                    if let errorKey { phoneError(errorKey) }
                    if let result, result.ok { phoneResults(result) }
                    if let repositories = info?.repositories, !repositories.isEmpty { phoneSource(repositories) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .foregroundStyle(PWA.text)
        .background(PWA.ground)
        .task { await loadPlans() }
        .onChange(of: showPlan) { _, open in if !open { Task { await loadPlans() } } }
    }

    /// Deploying needs "Bearbeiten", as in the web app.
    var locked: Bool { model.directory.role(target.projectID).map { $0 < .edit } ?? false }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14).pwaModule()
    }

    private func note(_ text: Text) -> some View {
        text.font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
    }

    private var phoneHead: some View {
        card {
            picker
            if let result, result.ok {
                Label {
                    Text("pwa.deploy.connected \(shown.webAddress)").font(PWA.font(14, .semibold, relativeTo: .subheadline))
                        .accessibilityIdentifier("deploy.server")
                } icon: { Image(systemName: "circle.fill").font(.system(size: 8)).foregroundStyle(.green).accessibilityHidden(true) }
                if let source = result.source {
                    Text("pwa.deploy.source \(source.repository) \(source.isCommitChoice ? source.shortCommit : source.ref)")
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                        .accessibilityIdentifier("deploy.source")
                }
                if let comparedAt {
                    TimelineView(.periodic(from: comparedAt, by: 60)) { context in
                        let minutes = Int(context.date.timeIntervalSince(comparedAt) / 60)
                        Text(minutes < 1 ? "pwa.deploy.checkedNow" : "pwa.deploy.checkedAgo \(minutes)")
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { headKeys.fixedSize(horizontal: true, vertical: false) }
                VStack(spacing: 8) { headKeys }
            }
        }
    }

    @ViewBuilder private var headKeys: some View {
        if !locked {
            NavigationLink { PhoneDeployHistory(target: shown, projectName: projectName, canDecide: canDecide) } label: {
                Text("pwa.deploy.history")
            }
            .buttonStyle(PhoneDeployKey(flat: true))
            .accessibilityIdentifier("deploy.history")
            Button { startCompare() } label: { Label("pwa.deploy.refresh", systemImage: "arrow.clockwise") }
                .buttonStyle(PhoneDeployKey(flat: true))
                .disabled(!ready || comparing || loading || syncing)
                .accessibilityIdentifier("deploy.start")
        }
        NavigationLink { DeployExcludesView(target: shown) { edited = $0 } } label: {
            Label("pwa.deploy.targetShort", systemImage: "gearshape")
        }
        .accessibilityLabel(Text("pwa.deploy.target \(shown.rules?.excludes.count ?? 0)"))
        .buttonStyle(PhoneDeployKey())
        .accessibilityIdentifier("deploy.excludes")
    }

    /// "1 Vorschlag wartet auf Freigabe" with the way to check it.
    @ViewBuilder private var phonePending: some View {
        let waiting = (plans ?? []).filter { $0.state == "requested" }
        if plansFailed {
            card {
                Text("pwa.deploy.history.failed").font(PWA.font(14, relativeTo: .subheadline))
                Button("deploy.retry") { Task { await loadPlans() } }.buttonStyle(PhoneDeployKey())
            }
        } else if !waiting.isEmpty {
            card {
                Text(waiting.count == 1 ? "pwa.deploy.pendingOne" : "pwa.deploy.pendingMany \(waiting.count)")
                    .font(PWA.font(14, .semibold, relativeTo: .subheadline)).accessibilityAddTraits(.isHeader)
                ForEach(waiting) { made in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: "\(made.requestedBy ?? made.createdBy ?? String(localized: "pwa.deploy.proposal")) · \(PhoneDeployWords.changes(made.files.count))")
                            .font(PWA.font(13, relativeTo: .footnote)).fixedSize(horizontal: false, vertical: true)
                        if canDecide {
                            Button("pwa.deploy.review") { plan = made; showPlan = true }.buttonStyle(PhoneDeployKey())
                                .accessibilityIdentifier("deploy.pending.review")
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("deploy.pending")
        }
    }

    private var phoneLocked: some View {
        card {
            Button("pwa.deploy.locked.button") {}.buttonStyle(PhoneDeployKey()).disabled(true)
            Text("pwa.deploy.locked.reason").font(PWA.font(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("deploy.locked")
    }

    private var phoneProgress: some View {
        card {
            Text(comparing ? "pwa.deploy.step.server" : "pwa.deploy.step.source").font(PWA.font(14, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: comparing ? 1 : 0, total: 2).tint(PWA.text)
            if comparing {
                Button("pwa.deploy.cancel") { compareTask?.cancel() }.buttonStyle(PhoneDeployKey())
                    .accessibilityIdentifier("deploy.cancel")
            }
        }
    }

    private func phoneError(_ key: String) -> some View {
        card {
            DeployErrorRow(key: key).font(PWA.font(14, relativeTo: .subheadline))
            Button("pwa.deploy.retryCompare") {
                if ready { startCompare() } else { Task { await load(repository.isEmpty ? nil : repository) } }
            }
            .buttonStyle(PhoneDeployKey())
            .accessibilityIdentifier("deploy.retry")
        }
    }

    @ViewBuilder private func phoneResults(_ result: DeployCompareResult) -> some View {
        let files = (result.files ?? []).compared(by: mode)
        let selection = DeploySelection(files: files, chosen: chosen)
        let rows = DeployTree.rows(files.filter(filter.shows), toggled: toggled)
        let different = files.filter { $0.kind != .same }.count
        let production = target.stage == "prod" && selection.changesServer
        card {
            DeploySyncBar(
                selection: selection, busy: syncing,
                disabled: selection.isEmpty || syncing || planning || comparing || (selection.changesServer && !uploadable),
                pullRequest: pullRequest, errorKey: syncErrorKey,
                openPlan: waitingPlan ? { showPlan = true } : nil,
                phone: .init(summary: PhoneDeployWords.counts(selection, of: files, chosen: chosen),
                             title: PhoneDeployWords.transfer(selection, target: target.name, production: production),
                             production: production),
                run: { Task { await sync(result, files) } })
            if planning { ProgressView("deploy.planning") }
        }
        if !uploadable { note(Text("deploy.prod.plain")) }
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: different.formatted()).font(DisplayFont.font(size: 48, relativeTo: .largeTitle))
            Text(different == 0 ? "pwa.deploy.none" : different == 1 ? "pwa.deploy.differsOne" : "pwa.deploy.differsMany")
                .font(PWA.font(13, relativeTo: .footnote)).opacity(0.75)
            FlowLayout(spacing: 16) {
                ForEach(PhoneDeployWords.bars(files), id: \.self) { bar in
                    Text(verbatim: bar).font(PWA.mono(12, relativeTo: .caption)).opacity(0.75)
                }
            }
        }
        // The dark screen of the web app, in every appearance.
        .foregroundStyle(Color.white)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.sRGB, white: 0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("deploy.differs")
        PhoneDeployFilters(files: files, filter: $filter)
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text(files.allSatisfy { $0.kind == .same } ? "deploy.noDiff" : "deploy.noMatch")
                    .font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).padding(14)
            }
            ForEach(rows) { row in
                Group {
                    switch row {
                    case .folder(let folder, let depth):
                        DeploySyncFolderRow(folder: folder, depth: depth, toggle: { toggled.formSymmetricDifference([folder.path]) },
                                            choose: { chosen.merge($0) { _, new in new } }, chosen: chosen)
                    case .file(let file, let depth):
                        DeploySyncFileRow(
                            file: file,
                            action: Binding(get: { file.action(in: chosen) }, set: { chosen[file.serverPath] = $0 }),
                            wide: false, depth: depth,
                            open: { diffFile = DiffTarget(path: file.serverPath) })
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .disabled(syncing)
                if row.id != rows.last?.id { PWA.line.frame(height: 1) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
    }

    /// "Stand ändern" of the web app: repository, branch or commit, folded away until wanted. What only the app has
    /// (compare by size, upload of the whole repository) sits here too.
    private func phoneSource(_ repositories: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { showSourceSettings.toggle() } label: {
                Label("pwa.deploy.sourceSettings", systemImage: showSourceSettings ? "chevron.down" : "chevron.right")
                    .font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("deploy.sourceSettings")
            if showSourceSettings {
                card {
                    LabeledContent("deploy.repository") {
                        Picker("deploy.repository", selection: Binding(get: { repository }, set: { name in
                            guard name != repository else { return }
                            repository = name
                            Task { await load(name) }
                        })) { ForEach(repositories, id: \.self) { Text(verbatim: $0).tag($0) } }
                        .labelsHidden().disabled(comparing || syncing || repositories.count < 2)
                        .accessibilityIdentifier("deploy.repository")
                    }
                    LabeledContent("deploy.branch") {
                        Picker("deploy.branch", selection: $branch) {
                            ForEach(info?.branches ?? [], id: \.self) { name in
                                if name == info?.defaultBranch { Text("deploy.defaultBranch \(name)").tag(name) } else { Text(verbatim: name).tag(name) }
                            }
                        }
                        .labelsHidden().disabled(comparing || !ready || !typed.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("deploy.branch")
                    }
                    TextField(accessible: "deploy.ref", text: $typed)
                        .font(PWA.font(16)).padding(.horizontal, 12).frame(minHeight: 44)
                        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.go)
                        .onSubmit { startCompare() }
                        .disabled(comparing)
                        .accessibilityIdentifier("deploy.ref")
                    note(Text("deploy.refHint"))
                    if let date = result?.source?.committedAt {
                        Text("deploy.head.date \(date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year()))")
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).accessibilityIdentifier("deploy.source.date")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("deploy.compareBy").accessibilityHidden(true)
                        Picker("deploy.compareBy", selection: $mode) {
                            Text("deploy.compareBy.content").tag(DeployCompareMode.content)
                            Text("deploy.compareBy.size").tag(DeployCompareMode.size)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("deploy.compareBy")
                    }
                    Button { Task { await planUpload() } } label: {
                        Text(LocalizedStringKey(target.stage == "prod" ? "deploy.uploadAll.prod" : "deploy.uploadAll.test"))
                    }
                    .buttonStyle(PhoneDeployKey())
                    .disabled(comparing || loading || planning || syncing || !uploadable || !ready)
                    .accessibilityIdentifier("deploy.uploadAll")
                }
            }
        }
    }
}

/// The words of the web app for counts and for the one button.
enum PhoneDeployWords {
    static func changes(_ n: Int) -> String {
        n == 1 ? String(localized: "pwa.deploy.changesOne") : String(localized: "pwa.deploy.changesMany \(n)")
    }

    /// "2 hochladen · 1 auf dem Server löschen · 1 übersprungen"; only what is there.
    static func counts(_ selection: DeploySelection, of files: [DeployCompareFile], chosen: [String: DeployFileAction]) -> String {
        let unresolved = files.count { $0.isConflict && $0.action(in: chosen) == .skip }
        let allSkipped = files.filter { $0.kind != .same && $0.action(in: chosen) == .skip }.count
        let skipped = allSkipped - unresolved
        let parts: [String?] = [
            selection.only.isEmpty ? nil : String(localized: "pwa.deploy.uploadCount \(selection.only.count)"),
            selection.deletes.isEmpty ? nil : String(localized: "pwa.deploy.deleteCount \(selection.deletes.count)"),
            selection.fetch.isEmpty ? nil : String(localized: "pwa.deploy.fetchCount \(selection.fetch.count)"),
            unresolved == 0 ? nil : String(localized: unresolved == 1 ? "pwa.deploy.conflictOne \(unresolved)" : "pwa.deploy.conflictMany \(unresolved)"),
            skipped == 0 ? nil : String(localized: "pwa.deploy.skippedCount \(skipped)"),
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// "Neu 1", "Nur Server 2", "Konflikt 1": the differing files by kind, conflicts last.
    static func bars(_ files: [DeployCompareFile]) -> [String] {
        let differing = files.filter { $0.kind != .same }
        func bar(_ title: String.LocalizationValue, _ count: Int) -> String? { count == 0 ? nil : "\(String(localized: title)) \(count)" }
        return [
            bar("pwa.deploy.filter.new", differing.count { $0.held == nil && !$0.isConflict && $0.kind == .new }),
            bar("pwa.deploy.filter.changed", differing.count { $0.held == nil && !$0.isConflict && ($0.kind == .changed || $0.kind == .unverified) }),
            bar("pwa.deploy.filter.serverOnly", differing.count { $0.held == nil && !$0.isConflict && $0.kind == .serverOnly }),
            bar("pwa.deploy.status.held", differing.count { $0.held != nil }),
            bar("pwa.deploy.status.conflict", differing.count { $0.isConflict }),
        ].compactMap { $0 }
    }

    static func transfer(_ selection: DeploySelection, target: String, production: Bool) -> String {
        let server = selection.only.count + selection.deletes.count
        let total = server + selection.fetch.count
        if total == 0 { return String(localized: "pwa.deploy.noTransfer") }
        if server == 0 { return String(localized: "pwa.deploy.fetchOnly \(changes(total))") }
        if production { return String(localized: "pwa.deploy.release \(changes(total))") }
        if !selection.fetch.isEmpty { return String(localized: "pwa.deploy.transferMixed \(changes(server)) \(target) \(changes(selection.fetch.count))") }
        return String(localized: "pwa.deploy.transfer \(changes(total)) \(target)")
    }
}

/// The filter keys with their counts and the file search of the web app; one filter at a time.
struct PhoneDeployFilters: View {
    let files: [DeployCompareFile]
    @Binding var filter: DeployFilter

    private static let options: [(String, Set<DeployShownKind>, String.LocalizationValue)] = [
        ("different", [.new, .changed, .serverOnly], "pwa.deploy.filter.different"),
        ("new", [.new], "pwa.deploy.filter.new"),
        ("changed", [.changed], "pwa.deploy.filter.changed"),
        ("serverOnly", [.serverOnly], "pwa.deploy.filter.serverOnly"),
        ("same", [.same], "pwa.deploy.filter.same"),
    ]

    private func count(_ kinds: Set<DeployShownKind>) -> Int {
        var only = DeployFilter()
        only.kinds = kinds
        return files.filter(only.shows).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 4) {
                ForEach(Self.options, id: \.0) { key, kinds, title in
                    let on = filter.kinds == kinds
                    Button { filter.kinds = kinds } label: {
                        HStack(spacing: 4) {
                            if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).accessibilityHidden(true) }
                            Text(String(localized: title)).font(PWA.font(12, .semibold, relativeTo: .caption))
                            Text(verbatim: count(kinds).formatted()).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).monospacedDigit()
                        }
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .background {
                            if on {
                                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                                shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                                    .background(PWA.keyRim, in: shape.offset(y: 2))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("deploy.kind.\(key)")
                }
            }
            .padding(6).frame(maxWidth: .infinity, alignment: .leading)
            .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("deploy.kinds"))
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(PWA.muted).accessibilityHidden(true)
                TextField("", text: $filter.text, prompt: Text("pwa.deploy.search").foregroundStyle(PWA.muted))
                    .font(PWA.font(16)).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done)
                    .accessibilityLabel(Text("pwa.deploy.search"))
                    .accessibilityIdentifier("deploy.filter")
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// The slider of the web app: fetch at the left, skip in the middle, upload or delete at the right.
struct PhoneDeploySlider: View {
    /// What this row offers.
    let actions: [DeployFileAction]
    /// The chosen one; nil: the files of a folder differ.
    let chosen: DeployFileAction?
    let label: String
    let identifier: String
    /// Changed on the server after the repository's state: the middle asks for a choice.
    var conflict = false
    let choose: (DeployFileAction) -> Void

    private var slots: [DeployFileAction?] {
        [actions.contains(.fetch) ? .fetch : nil, .skip,
         actions.contains(.upload) ? .upload : actions.contains(.delete) ? .delete : nil]
    }

    static func title(_ action: DeployFileAction) -> String {
        switch action {
        case .upload: String(localized: "deploy.action.upload")
        case .fetch: String(localized: "deploy.action.fetch")
        case .delete: String(localized: "deploy.action.delete")
        case .skip: String(localized: "deploy.action.skip")
        }
    }

    static func symbol(_ action: DeployFileAction) -> String {
        switch action {
        case .upload: "arrow.right"
        case .fetch: "arrow.left"
        case .delete: "trash"
        case .skip: "minus"
        }
    }

    private var caption: String {
        guard let chosen else { return String(localized: "pwa.deploy.mixed") }
        if conflict && chosen == .skip { return String(localized: "pwa.deploy.slot.choose") }
        return switch chosen {
        case .upload: String(localized: "pwa.deploy.slot.upload")
        case .fetch: String(localized: "pwa.deploy.slot.fetch")
        case .delete: String(localized: "pwa.deploy.slot.delete")
        case .skip: String(localized: "pwa.deploy.slot.skip")
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                    if let slot {
                        let on = slot == chosen
                        Button { choose(slot) } label: {
                            Image(systemName: conflict && slot == .skip ? "exclamationmark" : Self.symbol(slot)).font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(conflict && slot == .skip ? Color.orange : on ? (slot == .delete ? PWA.bad : PWA.text) : PWA.muted)
                                .frame(width: 44, height: 44)
                                .background {
                                    if on {
                                        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                                            .background(PWA.keyRim, in: shape.offset(y: 2)).padding(3)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: Self.title(slot)))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("\(identifier).\(slot.rawValue)")
                    } else {
                        Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                    }
                }
            }
            .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: label))
            Text(verbatim: caption).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                .multilineTextAlignment(.center).frame(maxWidth: 140)
                .accessibilityLabel(Text(verbatim: chosen.map(Self.title) ?? caption))
                .accessibilityIdentifier(identifier)
        }
    }
}

/// "Verlauf" of the web app: every synchronisation of this target, newest first.
struct PhoneDeployHistory: View {
    let target: DeployTargetInfo
    let projectName: String
    let canDecide: Bool
    @Environment(AppModel.self) private var model
    @State private var plans: [DeployPlan]?
    @State private var errorKey: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let errorKey {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("pwa.deploy.history.failed")
                        DeployErrorRow(key: errorKey)
                        Button("deploy.retry") { Task { await load() } }.buttonStyle(PhoneDeployKey())
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
                } else if let plans {
                    if plans.isEmpty {
                        Text("pwa.deploy.history.empty").foregroundStyle(PWA.muted).frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center).padding(20)
                            .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityIdentifier("deploy.history.empty")
                    }
                    ForEach(plans) { row($0) }
                } else {
                    ProgressView("pwa.deploy.history.loading").frame(maxWidth: .infinity)
                }
            }
            .font(PWA.font(14, relativeTo: .subheadline))
            .padding(16)
        }
        .foregroundStyle(PWA.text)
        .background(PWA.ground)
        .navigationTitle(Text("pwa.deploy.history.title \(target.name)"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ plan: DeployPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // With large text the state moves under the title instead of breaking the title inside a word.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { title(plan).lineLimit(1); tag(plan) }
                VStack(alignment: .leading, spacing: 6) { title(plan); tag(plan) }
            }
            if let date = plan.createdAt {
                Text(verbatim: date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().hour().minute()))
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            if let by = people(plan) {
                Text(verbatim: by).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            Text("pwa.deploy.history.counts \(plan.summary.upload) \(plan.summary.delete) \(plan.summary.unchanged)")
                .font(PWA.font(13, relativeTo: .footnote))
            NavigationLink {
                DeployPlanView(plan: plan, canDecide: canDecide, endpoint: target.endpoint, projectName: projectName)
            } label: { Text(plan.state == "requested" ? "pwa.deploy.review" : "pwa.deploy.history.open") }
            .buttonStyle(PhoneDeployKey())
            .accessibilityIdentifier("deploy.history.open")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deploy.history.row")
    }

    private func title(_ plan: DeployPlan) -> some View {
        Text(plan.kind == "rollback" ? "pwa.deploy.history.rollback" : "pwa.deploy.history.sync")
            .font(PWA.font(14, .semibold, relativeTo: .subheadline))
    }

    private func tag(_ plan: DeployPlan) -> PWATag {
        PWATag(title: state(plan.state), warning: plan.state == "requested" || plan.state == "failed")
    }

    private func state(_ state: String) -> String {
        let known = ["planned", "requested", "rejected", "expired", "superseded", "running", "succeeded", "failed"]
        // Not String(localized:): an interpolation there makes the key "pwa.deploy.state.%@".
        return known.contains(state) ? Bundle.main.localizedString(forKey: "pwa.deploy.state.\(state)", value: state, table: nil) : state
    }

    private func people(_ plan: DeployPlan) -> String? {
        let asked = plan.requestedBy.map { String(localized: "pwa.deploy.history.requestedBy \($0)") }
            ?? plan.createdBy.map { String(localized: "pwa.deploy.history.createdBy \($0)") }
        let decided = plan.decidedBy.map { String(localized: "pwa.deploy.history.decidedBy \($0)") }
        let line = [asked, decided].compactMap { $0 }.joined(separator: " · ")
        return line.isEmpty ? nil : line
    }

    private func load() async {
        guard let client = model.client else { return }
        errorKey = nil
        do { plans = try await client.deployPlans(targetID: target.id) }
        catch is CancellationError {}
        catch { errorKey = DeployProblem.textKey(error) }
    }
}

/// A key of the web app: raised, full width of its place, at least 44 points high.
struct PhoneDeployKey: ButtonStyle {
    /// `ghost` of the web app: no raised key.
    var flat = false
    /// Writing to production stands out.
    var danger = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .font(PWA.font(14, .semibold, relativeTo: .subheadline))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(danger ? PWA.ground : PWA.text)
            .background {
                if danger {
                    shape.fill(PWA.bad)
                } else if !flat {
                    shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                        .background(PWA.keyRim, in: shape.offset(y: 3))
                }
            }
            .contentShape(shape)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
    }
}

/// A project without a target: the card of `DeployTab.svelte` with the next step. Targets are set up in the web app.
struct PhoneDeployStart: View {
    let project: Project
    var head: AnyView?
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    var body: some View {
        let manages = app.directory.role(project.id).map { $0 >= .manage } ?? false
        ScrollView {
            head
            VStack(alignment: .leading, spacing: 12) {
                Text("pwa.deploy.start \(project.name)").font(PWA.font(20, .semibold, relativeTo: .title3))
                    .fixedSize(horizontal: false, vertical: true)
                Text(manages ? "pwa.deploy.startHelp" : "pwa.deploy.askManager").font(PWA.font(14, relativeTo: .subheadline))
                    .foregroundStyle(PWA.muted).fixedSize(horizontal: false, vertical: true)
                if manages, let url = URL(string: app.serverURL)?.appending(path: "project/\(project.id.uuidString.lowercased())/deploy") {
                    Button("pwa.deploy.addTarget") { openURL(url) }.buttonStyle(PhoneDeployKey())
                        .accessibilityIdentifier("deploy.addTarget")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20).pwaModule()
            .padding(16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("deploy.startCard")
        }
        .foregroundStyle(PWA.text)
        .background(PWA.ground)
        .task { await app.directory.load(project.id, app) }
    }
}
#endif
