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

/// The phone view of `DeployComparison.svelte`: connection, compare, what differs and the one action, then the files.
/// The state and the steps are those of `DeployCompareView`; only the look differs.
extension DeployCompareView {
    var phonePage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                phoneHead
                if loading || comparing { phoneProgress }
                if cancelled { note(Text("pwa.deploy.cancelled")) }
                if let errorKey { phoneError(errorKey) }
                if let result, result.ok { phoneResults(result) }
                if let repositories = info?.repositories, !repositories.isEmpty { phoneSource(repositories) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .foregroundStyle(PWA.text)
        .background(PWA.ground)
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16).pwaModule()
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
                    Text("pwa.deploy.connected \(shown.endpoint)").font(PWA.font(14, .semibold, relativeTo: .subheadline))
                        .accessibilityIdentifier("deploy.server")
                } icon: { Image(systemName: "circle.fill").font(.system(size: 8)).foregroundStyle(.green).accessibilityHidden(true) }
                if let source = result.source {
                    Text("pwa.deploy.source \(source.repository) \(source.isCommitChoice ? source.shortCommit : source.ref)")
                        .font(PWA.font(13, relativeTo: .footnote)).accessibilityIdentifier("deploy.source")
                    if let date = source.committedAt {
                        Text("deploy.head.date \(date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year()))")
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).accessibilityIdentifier("deploy.source.date")
                    }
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
                HStack(spacing: 8) { headKeys }
                VStack(spacing: 8) { headKeys }
            }
        }
    }

    @ViewBuilder private var headKeys: some View {
        Button { startCompare() } label: { Label("pwa.deploy.refresh", systemImage: "arrow.clockwise") }
            .buttonStyle(PhoneDeployKey())
            .disabled(!ready || comparing || loading || syncing)
            .accessibilityIdentifier("deploy.start")
        NavigationLink { DeployExcludesView(target: shown) { edited = $0 } } label: {
            Label("pwa.deploy.targetShort", systemImage: "gearshape")
        }
        .accessibilityLabel(Text("pwa.deploy.target \(shown.rules?.excludes.count ?? 0)"))
        .buttonStyle(PhoneDeployKey())
        .accessibilityIdentifier("deploy.excludes")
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
            Button("deploy.retry") {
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
        card {
            DeploySyncBar(
                selection: selection, busy: syncing,
                disabled: selection.isEmpty || syncing || planning || comparing || (selection.changesServer && !uploadable),
                pullRequest: pullRequest, errorKey: syncErrorKey,
                openPlan: waitingPlan ? { showPlan = true } : nil,
                run: { Task { await sync(result, files) } })
                .buttonStyle(PhoneDeployKey())
            Button { Task { await planUpload() } } label: {
                Text(LocalizedStringKey(target.stage == "prod" ? "deploy.uploadAll.prod" : "deploy.uploadAll.test"))
            }
            .buttonStyle(PhoneDeployKey())
            .disabled(comparing || loading || planning || syncing || !uploadable)
            .accessibilityIdentifier("deploy.uploadAll")
            if planning { ProgressView("deploy.planning") }
        }
        if !uploadable { note(Text("deploy.prod.plain")) }
        card {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: different.formatted()).font(DisplayFont.font(size: 40, relativeTo: .largeTitle))
                Text(different == 1 ? "pwa.deploy.differsOne" : "pwa.deploy.differsMany").font(PWA.font(13, relativeTo: .footnote))
                    .foregroundStyle(PWA.muted)
            }
            .accessibilityElement(children: .combine)
        }
        card { DeploySyncFilterRows(mode: $mode, filter: $filter) }
        card {
            if rows.isEmpty {
                Text(files.allSatisfy { $0.kind == .same } ? "deploy.noDiff" : "deploy.noMatch").foregroundStyle(PWA.muted)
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
                        wide: false, depth: depth,
                        open: { diffFile = DiffTarget(path: file.serverPath) })
                }
                if row.id != rows.last?.id { PWA.line.frame(height: 1) }
            }
        }
    }

    /// "Stand ändern" of the web app: repository, branch or commit, folded away until wanted.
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
                }
            }
        }
    }
}

/// A key of the web app: raised, full width of its place, at least 44 points high.
struct PhoneDeployKey: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .font(PWA.font(14, .semibold, relativeTo: .subheadline))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44)
            .background {
                shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                    .background(PWA.keyRim, in: shape.offset(y: 3))
            }
            .contentShape(shape)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
    }
}

/// A project without a target: the card of `DeployTab.svelte` with the next step. Targets are set up in the web app.
struct PhoneDeployStart: View {
    let project: Project
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    var body: some View {
        let manages = app.directory.role(project.id).map { $0 >= .manage } ?? false
        ScrollView {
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
