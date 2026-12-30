#if os(iOS)
import SwiftUI
import TodoCore

/// The seats on top of "Jetzt" (`SeatsSection.svelte`, card 0D43EA32): tiles, instant seat, quota box, who sees them and
/// the seats team members share.
@Observable @MainActor
final class PhoneSeatsModel {
    private(set) var page: SeatsPage?
    private(set) var failed = false
    private(set) var actionFailed: String?
    private(set) var busy = false
    private var clockOffset: TimeInterval = 0

    var now: Date { Date().addingTimeInterval(clockOffset) }

    func load(_ app: AppModel) async {
        guard let client = app.client else { return }
        do {
            let next = try await client.seatsPage()
            page = next
            clockOffset = next.serverTime.timeIntervalSince(Date())
            failed = false
        } catch is CancellationError {} catch { failed = true }
    }

    func assign(_ taskID: UUID, _ app: AppModel) async { await run(app, String(localized: "seats.instant.error")) { _ = try await $0.assignInstantSeat(taskID: taskID) } }
    func withdraw(_ app: AppModel) async { await run(app, String(localized: "seats.instant.errorWithdraw")) { try await $0.withdrawInstantSeat() } }
    func setVisible(_ team: UUID, _ visible: Bool, _ app: AppModel) async {
        await run(app, String(localized: "seats.visibility.error")) { _ = try await $0.setSeatsVisibility(teamID: team, visible: visible) }
    }

    private func run(_ app: AppModel, _ failure: String, _ call: (APIClient) async throws -> Void) async {
        guard let client = app.client, !busy else { return }
        busy = true
        defer { busy = false }
        do { try await call(client); actionFailed = nil } catch { actionFailed = failure }
        await load(app)
    }
}

struct PhoneSeats: View {
    @Environment(AppModel.self) private var app
    let model: PhoneSeatsModel
    let open: (UUID, UUID, String) -> Void
    @State private var choosing = false
    @State private var sharing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let page = model.page {
                if model.failed { note(Text("seats.errorStale"), ink: PWA.bad) }
                if let failure = model.actionFailed { note(Text(verbatim: failure), ink: PWA.bad) }
                own(page)
                ForEach(page.shared) { shared($0) }
                if page.snapshot == nil, page.shared.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("seats.empty").font(PWA.font(14, .medium, relativeTo: .subheadline))
                        Text("seats.emptyHint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                    }
                    .accessibilityIdentifier("seats.empty")
                }
            } else if model.failed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("seats.error").font(PWA.font(14, relativeTo: .subheadline))
                    Button("now.retry") { Task { await model.load(app) } }.buttonStyle(PWAKey(fill: false))
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
            } else {
                ProgressView("seats.loading").frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $choosing) { PhoneSeatPicker { task in Task { await model.assign(task, app) } } }
        .sheet(isPresented: $sharing) { PhoneSeatsSharing(model: model) }
    }

    @ViewBuilder private func own(_ page: SeatsPage) -> some View {
        if let report = page.snapshot, let counts = page.counts {
            VStack(alignment: .leading, spacing: 4) {
                Text(summary(counts)).font(PWA.font(14, .medium, relativeTo: .subheadline)).accessibilityIdentifier("seats.summary")
                Text(lastReport(report.updatedAt)).font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
            }
            if report.stale {
                note(Text("seats.staleNote"), ink: PWA.color(0x6e4400, 0xffc81f))
            }
            ForEach(page.ownSeats.filter { $0.kind != "instant" }) { tile($0) }
            if let seat = page.ownSeats.first(where: { $0.kind == "instant" }) {
                PWALabel(text: Text("seats.instant.group")).padding(.top, 8)
                instantTile(seat, page.instant)
            }
            quota(report.header)
            if let line = visibleTo(page.visibleTo) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: line).font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                    Button("seats.visibility.change") { sharing = true }.buttonStyle(PhoneLinkStyle())
                        .accessibilityLabel(Text("seats.visibility.changeLabel"))
                        .accessibilityIdentifier("seats.visibility.change")
                }
            }
        }
    }

    private func note(_ text: Text, ink: Color) -> some View {
        text.font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(ink)
            .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
    }

    private func summary(_ c: SeatCounts) -> String {
        var line = String(localized: "seats.summary \(c.free) \(c.total) \(c.running)")
        if c.blocked > 0 { line += " · " + String(localized: "seats.summaryBlocked \(c.blocked)") }
        return line
    }

    private func lastReport(_ date: Date) -> String {
        guard let age = NowDuration.text(model.now.timeIntervalSince(date)) else { return String(localized: "seats.lastReportNow") }
        return String(localized: "seats.lastReport \(age)")
    }

    private func visibleTo(_ list: [SeatTeamVisibility]) -> String? {
        guard !list.isEmpty else { return nil }
        let teams = list.filter(\.visible).map { String(localized: "seats.team \($0.teamName) \($0.memberCount)") }
        return teams.isEmpty ? String(localized: "seats.visibleToNone") : String(localized: "seats.visibleTo \(teams.joined(separator: ", "))")
    }

    // MARK: Tiles

    private func name(_ seat: SeatInfo) -> String { seat.kind == "instant" ? String(localized: "seats.instant.name") : seat.id }

    private func tile(_ seat: SeatInfo, owner: String? = nil) -> some View {
        let free = seat.state == "free"
        return VStack(alignment: .leading, spacing: 6) {
            titleRow(name(seat)) { state(seat) }
            if seat.showsOtherProject {
                Label("seats.otherProject", systemImage: "eye.slash").font(PWA.font(14, .medium, relativeTo: .subheadline))
                if let owner {
                    Text("seats.otherProjectHint \(owner)").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
                }
            } else if seat.state == "running" {
                if let project = seat.project {
                    HStack(spacing: 6) {
                        if let id = seat.projectID { PhoneProjectMark(color: app.projectColor(id)) }
                        Text(verbatim: project)
                    }
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                if let card = seat.card {
                    if let taskID = seat.taskID, let projectID = seat.projectID {
                        Button("seats.openCard \(card)") { open(taskID, projectID, card) }.buttonStyle(PhoneLinkStyle())
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("seats.reportedCard \(card)").font(PWA.font(14, .medium, relativeTo: .subheadline))
                            Text("seats.cardWithoutLink").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                        }
                    }
                }
            } else if seat.state == "blocked" {
                if let reason = seat.blockReason ?? seat.blockCategory.map(category), !reason.isEmpty {
                    Text("seats.blocked \(reason)").font(PWA.font(14, relativeTo: .subheadline))
                } else {
                    Text("seats.blockedNoReason").font(PWA.font(14, relativeTo: .subheadline))
                }
            } else {
                Text("seats.freeText").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
            }
            if let tags = seat.tags, !tags.isEmpty {
                PWAFlow(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Label { Text(verbatim: tag) } icon: { Image(systemName: "tag") }.font(PWA.mono(12))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(PWA.line))
                    }
                }
            }
        }
        .modifier(PhoneSeatBox(recessed: free || seat.showsOtherProject))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seats.tile.\(seat.id)")
    }

    private func category(_ raw: String) -> String {
        switch raw {
        case "weeklyGoal": String(localized: "seats.block.weeklyGoal")
        case "timeWindow": String(localized: "seats.block.timeWindow")
        case "machineLoad": String(localized: "seats.block.machineLoad")
        case "disk": String(localized: "seats.block.disk")
        case "quota": String(localized: "seats.block.quota")
        default: String(localized: "seats.block.other")
        }
    }

    @ViewBuilder private func state(_ seat: SeatInfo) -> some View {
        if seat.state == "blocked" {
            PhoneWarnBadge(Text("\(Image(systemName: "nosign")) ") + Text("seats.state.blocked"))
        } else if seat.state == "running" {
            PhoneStateChip(symbol: "circle.lefthalf.filled", tint: PWA.color(0x6e4400, 0xffc81f), title: "seats.state.running")
        } else {
            PhoneStateChip(symbol: "circle", tint: PWA.muted, title: "seats.state.free")
        }
    }

    /// Name left, state right; at large text the state moves below the name.
    private func titleRow(_ title: String, @ViewBuilder state: () -> some View) -> some View {
        let heading = Text(verbatim: title).font(PWA.font(16, .semibold)).accessibilityAddTraits(.isHeader)
        let chip = state()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { heading.fixedSize(); Spacer(minLength: 0); chip.fixedSize() }
            VStack(alignment: .leading, spacing: 4) { heading; chip }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func instantTile(_ seat: SeatInfo, _ assignment: InstantAssignment?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            titleRow(String(localized: "seats.instant.name")) {
                if seat.state == "blocked" { PhoneWarnBadge(Text("seats.state.blocked")) }
                else { PhoneStateChip(symbol: assignment == nil ? "circle" : "circle.lefthalf.filled", tint: PWA.muted, title: assignment == nil ? "seats.state.free" : "seats.instant.assigned") }
            }
            if let assignment {
                HStack(spacing: 6) {
                    PhoneProjectMark(color: app.projectColor(assignment.projectID))
                    Text(verbatim: assignment.projectName)
                }
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                Button("seats.openCard \(assignment.title)") { open(assignment.taskID, assignment.projectID, assignment.title) }.buttonStyle(PhoneLinkStyle())
                Text("seats.instant.since \(assignment.assignedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                Button("seats.instant.withdraw") { Task { await model.withdraw(app) } }
                    .buttonStyle(PWAKey(height: 40, radius: 12, fontSize: 13, fill: false))
                    .disabled(model.busy)
                    .accessibilityIdentifier("seats.instant.withdraw")
            } else if seat.state == "blocked" {
                Text("seats.instant.blockedHelp").font(PWA.font(14, relativeTo: .subheadline))
            } else {
                Text("seats.instant.hint").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                Button("seats.instant.choose") { choosing = true }
                    .buttonStyle(PWAKey(primary: true, height: 40, radius: 12, fontSize: 13, fill: false))
                    .disabled(model.busy)
                    .accessibilityIdentifier("seats.instant.choose")
            }
        }
        .modifier(PhoneSeatBox(recessed: assignment == nil && seat.state == "free"))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seats.instant")
    }

    // MARK: Quota

    private func quota(_ h: SeatsHeaderInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                cell("seats.ampel") {
                    PhoneStateChip(symbol: h.ampel == "rot" ? "exclamationmark.triangle" : "checkmark.circle",
                                   tint: h.ampel == "rot" ? PWA.bad : h.ampel == "gelb" ? PWA.color(0x6e4400, 0xffc81f) : PWA.color(0x17834a, 0x33b06c),
                                   title: h.ampel == "gruen" ? "seats.ampel.green" : h.ampel == "gelb" ? "seats.ampel.yellow" : h.ampel == "rot" ? "seats.ampel.red" : "seats.ampel.none")
                        .foregroundStyle(PWA.text)
                }
                cell("seats.freeForBrain") { value(h.freeForBrain.map { String(localized: "seats.accounts \($0.formatted(.number.precision(.fractionLength(0...2))))") }) }
                cell("seats.codex") {
                    value(h.codexUsedPct.map { String(localized: "seats.codexUsed \(Int($0.rounded()))") }
                          ?? h.codexAllowedPct.map { String(localized: "seats.codexAllowed \(Int($0.rounded()))") })
                    if h.codexUsedPct != nil, let allowed = h.codexAllowedPct {
                        Text("seats.codexAllowed \(Int(allowed.rounded()))").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PhoneScreen.ink2)
                    }
                }
                if let reset = h.nextReset {
                    cell("seats.nextReset") { value(reset.formatted(date: .numeric, time: .shortened)) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(LinearGradient(colors: [PhoneScreen.top, PhoneScreen.bottom], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .foregroundStyle(PhoneScreen.ink)
            if let text = h.note?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                Text(verbatim: text).font(PWA.font(14, relativeTo: .subheadline)).padding(.horizontal, 16).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("seats.header"))
        .accessibilityIdentifier("seats.header")
    }

    private func cell(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(PWA.mono(12)).foregroundStyle(PhoneScreen.ink2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func value(_ text: String?) -> some View {
        Text(verbatim: text ?? "–").font(PWA.font(20, relativeTo: .title3)).foregroundStyle(text == nil ? PhoneScreen.ink2 : PhoneScreen.ink)
    }

    // MARK: Shared

    @ViewBuilder private func shared(_ block: SharedSeatsInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PWALabel(text: Text("seats.shared.title \(block.ownerName)")).padding(.top, 12)
            Text("seats.shared.intro \(block.ownerName) \(block.teamName)").font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PWA.muted)
            if block.stale { note(Text("seats.shared.staleNote \(block.ownerName)"), ink: PWA.color(0x6e4400, 0xffc81f)) }
            ForEach(block.seats) { tile($0, owner: block.ownerName) }
        }
    }
}

private struct PhoneSeatBox: ViewModifier {
    let recessed: Bool
    func body(content: Content) -> some View {
        let padded = content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        if recessed {
            padded.pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            padded.pwaModule()
        }
    }
}

// MARK: Sheets

/// "Karte wählen": open cards, newest first, or a search.
private struct PhoneSeatPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let choose: (UUID) -> Void
    @State private var term = ""
    @State private var hits: [SearchHit]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed {
                    Text("seats.instant.searchFailed")
                } else if let hits {
                    if hits.isEmpty { Text("seats.instant.noHit").foregroundStyle(Color.textSecondary) }
                    ForEach(hits) { hit in
                        Button {
                            if let task = hit.task { choose(task.id) }
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(verbatim: hit.task?.title ?? "").foregroundStyle(Color.primary)
                                Text(verbatim: hit.project.name).font(.footnote).foregroundStyle(Color.textSecondary)
                            }
                        }
                    }
                } else {
                    ProgressView("seats.instant.searching")
                }
            }
            .navigationTitle("seats.instant.choose")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $term, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("seats.instant.search"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("seats.instant.cancel") { dismiss() } } }
            .task(id: term) { await search() }
        }
    }

    private func search() async {
        guard let client = app.client else { return }
        let q = term.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await Task.sleep(for: .milliseconds(q.isEmpty ? 0 : 300))
            let page = try await client.search(q.count >= 2 ? q : nil, status: q.count >= 2 ? nil : .open, sort: "recent")
            hits = page.items.filter { $0.task != nil && $0.task?.status != TaskStatus.done.rawValue }
            failed = false
        } catch is CancellationError {} catch { failed = true }
    }
}

/// "Wer sieht deine Plätze?": one switch per team, saved at once.
private struct PhoneSeatsSharing: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let model: PhoneSeatsModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(model.page?.visibleTo ?? []) { team in
                        Toggle(isOn: Binding(get: { team.visible }, set: { on in Task { await model.setVisible(team.teamID, on, app) } })) {
                            Text("seats.team \(team.teamName) \(team.memberCount)")
                        }
                        .disabled(model.busy)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("seats.visibility.hint")
                        if let failure = model.actionFailed { Text(verbatim: failure).foregroundStyle(Color.dueOverdue) }
                    }
                }
            }
            .navigationTitle("seats.visibility.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("start.done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
