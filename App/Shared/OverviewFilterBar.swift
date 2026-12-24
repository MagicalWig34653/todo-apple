import SwiftUI
import TodoCore

// Filter of the project tab "Überblick" (docs/UEBERBLICK-FILTER.md): narrows the cards that are already loaded.

/// The narrowed overview of one render pass.
struct OverviewHits {
    var lanes: [CommandLaneColumn] = []
    var items: [CommandCard] = []
    var count = 0
}

extension CommandCenterModel {
    /// Applies the project's filter to the loaded cards. Pure: reads only what is in memory, so a filter change loads nothing.
    func hits(_ filter: OverviewFilter, _ app: AppModel, _ meta: TaskMeta) -> OverviewHits {
        let tasks = Dictionary(app.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let inMilestone = Set(milestones?.first { $0.id == filter.milestoneID }?.tasks.map(\.id) ?? [])
        let me = app.user?.id, now = Date()
        func isHit(_ card: CommandCard) -> Bool {
            let task = tasks[card.id]
            return filter.matches(.init(taskID: card.id, assigneeID: task?.assigneeID, agent: card.agent?.claimedLabel,
                                        status: card.task.status,
                                        labelIDs: filter.labelID == nil ? [] : Set(meta.labels(for: card.id).map(\.id)),
                                        due: card.nextDue, text: [card.task.title, task?.description ?? "", card.project.name]),
                                  me: me, milestoneTasks: inMilestone, now: now)
        }
        if mode == .kanban {
            let all = lanes.filtered(isHit).filter { !$0.cards.isEmpty }
            return OverviewHits(lanes: all, count: all.reduce(0) { $0 + $1.count })
        }
        let found = items.filter(isHit)
        return OverviewHits(items: found, count: found.count)
    }

    /// The server hands out at most 200 cards per lane (and per list page); more than that are not searched.
    var incomplete: Bool {
        mode == .kanban ? lanes.contains(where: \.truncated) : (data?.total ?? 0) > items.count
    }
}

/// Search field, one menu per dimension, the saved filters and "Alle zurücksetzen".
struct OverviewFilterBar: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    let cc: CommandCenterModel
    let projectID: UUID
    let count: Int?
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Phone: the menus fold away behind "Filter" so the first screen shows the count and the cards (like the PWA).
    @State private var unfolded = false
    @State private var naming = false
    @State private var name = ""
    @FocusState private var typing: Bool

    private var filter: Binding<OverviewFilter> {
        Binding(get: { app.overviewFilters[projectID] ?? OverviewFilter() }, set: { app.overviewFilters[projectID] = $0 })
    }

    var body: some View {
        let current = filter.wrappedValue
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                HStack(spacing: Space.s) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                    TextField("ofilter.search", text: filter.text)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($typing)
                        .accessibilityIdentifier("ofilter.search")
                }
                .padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).strokeBorder(Color.hairline, lineWidth: 0.5))
                if folds { toggle(current) }
            }

            let menus = Group { who(current); status(current); label(current); milestone(current); due(current) }
            if !folds {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) { menus; saved(current) }
                }
                .accessibilityIdentifier("ofilter.chips")
            } else if unfolded {
                // Wrapped, not scrolled: every set menu is in view, none is cut off at the edge.
                FlowLayout(spacing: Space.s) { menus }
            }

            // Phone: "Gespeichert" stays reachable next to the count while the menus are folded (as in the PWA).
            if folds || current.isActive {
                AdaptiveStack(spacing: Space.m) {
                    if current.isActive {
                        if let count {
                            Text("ofilter.count \(count)").font(.footnote).foregroundStyle(Color.textSecondary)
                                .accessibilityIdentifier("ofilter.count")
                        }
                        Button("ofilter.reset") { app.overviewFilters[projectID] = nil; typing = false }
                            .font(.footnote.weight(.semibold)).buttonStyle(.borderless).tapTarget()
                            .accessibilityIdentifier("ofilter.reset")
                    }
                    if folds { Spacer(minLength: 0); saved(current) }
                }
            }
            if current.isActive, cc.incomplete {
                Text("ofilter.incomplete").font(.caption).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ofilter.incomplete")
            }
            missing(current)
        }
        .alert("ofilter.save.title", isPresented: $naming) {
            TextField("ofilter.save.name", text: $name)
            Button("save") {
                if let criteria = current.savableCriteria(projectID: projectID) {
                    let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !wanted.isEmpty { Task { await cc.saveFilter(name: wanted, criteria: criteria, app) } }
                }
            }
            Button("cancel", role: .cancel) {}
        } message: {
            Text("ofilter.save.message")
        }
    }

    private var folds: Bool { sizeClass == .compact }

    /// "Filter" with the number of set menus; the text has its own field and is not counted.
    private func toggle(_ current: OverviewFilter) -> some View {
        let set = current.menuCount
        return Button { unfolded.toggle() } label: {
            HStack(spacing: Space.xs) {
                Image(systemName: "line.3.horizontal.decrease").accessibilityHidden(true)
                Text("ofilter.toggle")
                if set > 0 {
                    Text(verbatim: "\(set)").font(.caption.weight(.bold)).foregroundStyle(Color.onBrand)
                        .padding(.horizontal, Space.s).background(Color.brand, in: Capsule())
                }
                Image(systemName: unfolded ? "chevron.up" : "chevron.down").font(.caption2).accessibilityHidden(true)
            }
            .font(.subheadline).lineLimit(1)
            .padding(.horizontal, Space.m).padding(.vertical, Space.s)
            .background(set > 0 ? Color.brand.opacity(0.14) : Color.canvasRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(set > 0 ? Color.brand.opacity(0.5) : Color.hairline, lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize()
        .accessibilityIdentifier("ofilter.toggle")
        .accessibilityValue(set > 0 ? Text("ofilter.toggle.set \(set)") : Text("ofilter.toggle.none"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(unfolded ? Text("ofilter.toggle.hint.open") : Text("ofilter.toggle.hint.closed"))
    }

    /// A saved filter can name a label or milestone that was deleted since: say so and offer to drop it (like the PWA).
    @ViewBuilder private func missing(_ current: OverviewFilter) -> some View {
        let labelGone = current.labelID.map { id in !meta.allLabels.isEmpty && !meta.allLabels.contains { $0.id == id } } ?? false
        let milestoneGone = current.milestoneID.map { id in cc.milestones.map { list in !list.contains { $0.id == id } } ?? false } ?? false
        if labelGone || milestoneGone {
            VStack(alignment: .leading, spacing: Space.xs) {
                if labelGone {
                    missingRow("ofilter.missing.label") { app.overviewFilters[projectID]?.labelID = nil }
                }
                if milestoneGone {
                    missingRow("ofilter.missing.milestone") { app.overviewFilters[projectID]?.milestoneID = nil }
                }
            }
            .accessibilityIdentifier("ofilter.missing")
        }
    }

    private func missingRow(_ text: LocalizedStringKey, remove: @escaping () -> Void) -> some View {
        AdaptiveStack(spacing: Space.m) {
            Text(text).font(.footnote).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            Button("ofilter.missing.remove", action: remove).font(.footnote.weight(.semibold)).buttonStyle(.borderless).tapTarget()
        }
    }

    // MARK: Menus

    private func retry(_ load: @escaping @MainActor () async -> Void) -> some View {
        Button { Task { await load() } } label: { Label("forMe.retry", systemImage: "arrow.clockwise") }
    }

    private func chip(_ id: String, _ title: LocalizedStringKey, value: Text?, @ViewBuilder content: () -> some View) -> some View {
        Menu(content: content) {
            HStack(spacing: Space.xs) {
                (value ?? Text(title)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2).accessibilityHidden(true)
            }
            .font(.subheadline.weight(value == nil ? .regular : .semibold))
            .foregroundStyle(value == nil ? Color.primary : Color.brandText)
            .padding(.horizontal, Space.m).padding(.vertical, Space.s)
            .background(value == nil ? Color.canvasRaised : Color.brand.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(value == nil ? Color.hairline : Color.brand.opacity(0.5), lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize()
        .accessibilityIdentifier("ofilter.\(id)")
        .accessibilityLabel(Text(title))
        .accessibilityValue(value ?? Text("ofilter.any"))
    }

    private func who(_ current: OverviewFilter) -> some View {
        // A saved filter can name someone who is on no loaded card: the menu still shows the choice.
        var people = people(), agents = agents()
        if case .person(let id) = current.who, !people.contains(id) { people.append(id) }
        if case .agent(let agent) = current.who, !agents.contains(agent) { agents.append(agent) }
        let value: Text? = switch current.who {
        case .mine: Text("ofilter.who.mine")
        case .nobody: Text("ofilter.who.nobody")
        case .person(let id): Text(verbatim: personName(id))
        case .agent(let agent): Text(verbatim: agent)
        case nil: nil
        }
        return chip("who", "ofilter.who", value: value) {
            Picker("ofilter.who", selection: filter.who) {
                Text("ofilter.any").tag(OverviewFilter.Who?.none)
                Text("ofilter.who.mine").tag(OverviewFilter.Who?.some(.mine))
                Text("ofilter.who.nobody").tag(OverviewFilter.Who?.some(.nobody))
                if !people.isEmpty {
                    Section("ofilter.who.people") {
                        ForEach(people, id: \.self) { Text(verbatim: personName($0)).tag(OverviewFilter.Who?.some(.person($0))) }
                    }
                }
                if !agents.isEmpty {
                    Section("ofilter.who.agents") {
                        ForEach(agents, id: \.self) { Text(verbatim: $0).tag(OverviewFilter.Who?.some(.agent($0))) }
                    }
                }
            }
            .pickerStyle(.inline).labelsHidden()
            switch app.directory.peopleState(projectID) {
            case .loading: Text("ofilter.who.people.loading")
            case .failed:
                Text("ofilter.who.people.failed")
                retry { await app.directory.load(projectID, app, force: true) }
            case .ready: EmptyView()
            }
        }
    }

    private func status(_ current: OverviewFilter) -> some View {
        chip("status", "ofilter.status", value: current.status.map { Text(LocalizedStringKey("status." + $0)) }) {
            Picker("ofilter.status", selection: filter.status) {
                Text("ofilter.any").tag(String?.none)
                ForEach(TaskStatus.allCases, id: \.rawValue) { Text(LocalizedStringKey("status." + $0.rawValue)).tag(String?.some($0.rawValue)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
    }

    private func label(_ current: OverviewFilter) -> some View {
        // Only labels that occur on the loaded cards (labels belong to the account, not to the project).
        var used: [UUID: TaskLabel] = [:]
        for card in cc.allCards { for label in meta.labels(for: card.id) { used[label.id] = label } }
        if let id = current.labelID, used[id] == nil, let known = meta.allLabels.first(where: { $0.id == id }) { used[id] = known }
        let sorted = used.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return chip("label", "ofilter.label", value: current.labelID.map { Text(verbatim: used[$0]?.name ?? "?") }) {
            if sorted.isEmpty { Text("ofilter.label.none") }
            Picker("ofilter.label", selection: filter.labelID) {
                Text("ofilter.any").tag(UUID?.none)
                ForEach(sorted) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
    }

    private func milestone(_ current: OverviewFilter) -> some View {
        let list = cc.milestones ?? []
        let selected = list.first { $0.id == current.milestoneID }
        return chip("milestone", "ofilter.milestone", value: current.milestoneID == nil ? nil : selected.map { Text(verbatim: $0.milestone.title) } ?? Text("ofilter.milestone")) {
            if cc.milestones == nil { Text(cc.milestonesFailed ? "ofilter.milestone.failed" : "ofilter.milestone.loading") }
            else if list.isEmpty { Text("ofilter.milestone.none") }
            Picker("ofilter.milestone", selection: filter.milestoneID) {
                Text("ofilter.any").tag(UUID?.none)
                ForEach(list) { Text(verbatim: $0.milestone.title).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
    }

    private func due(_ current: OverviewFilter) -> some View {
        chip("due", "ofilter.due", value: current.due.map { Text(LocalizedStringKey("ofilter.due." + $0.rawValue)) }) {
            Picker("ofilter.due", selection: filter.due) {
                Text("ofilter.any").tag(OverviewFilter.Due?.none)
                ForEach(OverviewFilter.Due.allCases, id: \.self) { Text(LocalizedStringKey("ofilter.due." + $0.rawValue)).tag(OverviewFilter.Due?.some($0)) }
            }
            .pickerStyle(.inline).labelsHidden()
        }
    }

    /// Saved filters of the account (server, shared with the PWA): the ones of this project and those without a project.
    private func saved(_ current: OverviewFilter) -> some View {
        let mine = (cc.savedFilters ?? []).filter { $0.criteria.projectID == nil || $0.criteria.projectID == projectID }
        return chip("saved", "ofilter.saved", value: nil) {
            ForEach(mine) { saved in
                Button { app.overviewFilters[projectID] = OverviewFilter(saved.criteria) } label: { Text(verbatim: saved.name) }
            }
            if cc.savedFilters == nil {
                if cc.savedFiltersFailed {
                    Text("ofilter.saved.failed")
                    retry { await cc.retrySavedFilters(app) }
                } else { Text("ofilter.saved.loading") }
            } else if mine.isEmpty { Text("ofilter.saved.none") }
            Divider()
            Button { name = ""; naming = true } label: { Label("ofilter.save", systemImage: "plus") }
                .disabled(current.savableCriteria(projectID: projectID) == nil)
            if !mine.isEmpty {
                Menu {
                    ForEach(mine) { saved in
                        Button(role: .destructive) { Task { await cc.deleteFilter(saved, app) } } label: { Text("ofilter.delete.one \(saved.name)") }
                    }
                } label: { Label("ofilter.delete", systemImage: "trash") }
            }
        }
    }

    // MARK: Who

    /// People who can be responsible here (needs the edit role) plus whoever is named on a loaded card; without this account.
    private func people() -> [UUID] {
        let ids = Set(cc.allCards.map(\.id))
        var found = Set(app.tasks.filter { ids.contains($0.id) }.compactMap(\.assigneeID))
        found.formUnion(app.directory.people(projectID).filter { $0.assignableTo.contains(AssignmentKind.task.rawValue) }.map(\.userID))
        if let me = app.user?.id { found.remove(me) }
        return found.sorted { personName($0).localizedCaseInsensitiveCompare(personName($1)) == .orderedAscending }
    }

    private func personName(_ id: UUID) -> String {
        app.directory.label(id, serverName: app.tasks.first { $0.assigneeID == id && $0.assigneeName != nil }?.assigneeName, projectID: projectID, me: app.user)
    }

    private func agents() -> [String] {
        Set(cc.allCards.compactMap { $0.agent?.claimedLabel }).sorted()
    }
}

/// Nothing to show: nothing matches, or the filter's milestone is still loading or could not be loaded. Says why and offers the way on.
struct OverviewFilterEmpty: View {
    @Environment(AppModel.self) private var app
    let cc: CommandCenterModel
    let projectID: UUID
    /// Little room (keyboard open, small screen): no symbol, and no second reset button, the bar's one is right above.
    let compact: Bool

    var body: some View {
        if app.overviewFilters[projectID]?.milestoneID != nil, cc.milestones == nil {
            if cc.milestonesFailed {
                state("ofilter.failed", symbol: "wifi.exclamationmark", title: "ofilter.milestone.failed", message: "ofilter.milestone.failed.message") {
                    Button("forMe.retry") { Task { await cc.retryMilestones(app) } }.buttonStyle(.primaryKey)
                }
            } else {
                ProgressView("ofilter.milestone.loading")
            }
        } else {
            state("ofilter.empty", symbol: "line.3.horizontal.decrease.circle", title: "ofilter.empty.title", message: "ofilter.empty.message") {
                if !compact { Button("ofilter.reset") { app.overviewFilters[projectID] = nil }.buttonStyle(.primaryKey) }
            }
        }
    }

    private func state(_ id: String, symbol: String, title: LocalizedStringKey, message: LocalizedStringKey, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: Space.s) {
            if compact {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(Color.textSecondary)
            } else {
                EmptyState(symbol: symbol, title: title, message: message).fixedSize(horizontal: false, vertical: true)
            }
            action()
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}
