#if os(iOS)
import SwiftUI
import TodoCore

extension DashboardWidgetID {
    var title: String {
        switch self {
        case .openTasks: String(localized: "start.widget.openTasks")
        case .projects: String(localized: "start.widget.projects")
        case .forYou: String(localized: "start.widget.forYou")
        case .utilization: String(localized: "start.widget.utilization")
        case .flow: String(localized: "start.widget.flow")
        case .dueThisWeek: String(localized: "start.widget.dueThisWeek")
        case .activity: String(localized: "start.widget.activity")
        case .nextDone: String(localized: "start.widget.nextDone")
        }
    }
}

/// `DashboardWidget.svelte`: the module with its title, the content and, while customising, the arrange controls.
struct PhoneWidget: View {
    @Environment(AppModel.self) private var app
    let model: PhoneStartModel
    let widget: WidgetPlacement
    let first: Bool
    let last: Bool

    private var name: String { widget.id.title }
    private var openNeeds: [FeedNeedsYou] { model.open(needsOf: app) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if widget.visible {
                content
            } else {
                Text("start.hidden").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
        .opacity(widget.visible ? 1 : 0.6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityIdentifier("start.widget.\(widget.id.rawValue)")
    }

    // MARK: Head

    private var header: some View {
        PWAFlow(spacing: 8) {
            Text(verbatim: name).font(PWA.font(16, .semibold, relativeTo: .headline)).accessibilityAddTraits(.isHeader)
            if !model.editing, widget.visible { aside }
            if model.editing { controls }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var aside: some View {
        if widget.id == .openTasks, let n = model.numbers, n.open + n.done > 0 {
            PhoneLegend()
        } else if widget.id == .forYou, !openNeeds.isEmpty {
            Text(verbatim: String(openNeeds.count)).font(PWA.mono(12)).foregroundStyle(PWA.signalInk)
                .frame(minWidth: 24, minHeight: 24).padding(.horizontal, 2)
                .background(PWA.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var controls: some View {
        PWAFlow(spacing: 4) {
            control("arrow.up", "start.moveUp \(name)", "up", disabled: first) { model.change(DashboardLayout.move(model.layout, widget.id, by: -1), app) }
            control("arrow.down", "start.moveDown \(name)", "down", disabled: last) { model.change(DashboardLayout.move(model.layout, widget.id, by: 1), app) }
            PWASegmented(options: [("small", "start.size.small"), ("medium", "start.size.medium"), ("large", "start.size.large")],
                         chosen: widget.size.rawValue) { size in
                model.change(DashboardLayout.resize(model.layout, widget.id, to: DashboardWidgetSize(rawValue: size) ?? .small), app)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("start.sizeFor \(name)"))
            control(widget.visible ? "eye" : "eye.slash", widget.visible ? "start.hide \(name)" : "start.show \(name)", "toggle", disabled: false) {
                model.change(DashboardLayout.toggle(model.layout, widget.id), app)
            }
        }
    }

    private func control(_ symbol: String, _ label: LocalizedStringKey, _ id: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier("start.\(id).\(widget.id.rawValue)")
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch widget.id {
        case .utilization: utilization
        case .forYou: forYou
        case .flow: flow
        case .activity: activity
        case .openTasks, .projects, .dueThisWeek, .nextDone:
            if let numbers = model.numbers {
                switch widget.id {
                case .openTasks: openTasks(numbers)
                case .projects: projects(numbers)
                case .dueThisWeek: dueThisWeek(numbers)
                default: nextDone(numbers)
                }
            } else if model.centerFailed || model.center != nil {
                failed
            } else {
                loading
            }
        }
    }

    private var failed: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("start.failed").font(PWA.font(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("start.widget.failed")
            Button("start.retry") { Task { await model.load(app) } }
                .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                .accessibilityIdentifier("start.widget.retry")
        }
    }

    private var loading: some View {
        SkeletonRows(count: 2).frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("start.loading"))
            .accessibilityIdentifier("start.widget.loading")
    }

    // MARK: Erledigte Aufgaben

    @ViewBuilder private func openTasks(_ n: DashboardNumbers) -> some View {
        if n.open + n.done == 0 {
            PhoneStartEmpty(title: "start.done.empty")
        } else {
            let chart = DashboardChart(perDay: n.donePerDay, latePerDay: n.latePerDay, plannedPerDay: n.plannedPerDay, range: model.range, today: Date())
            let label: LocalizedStringKey = switch model.range { case .week: "start.done.week"; case .month: "start.done.month"; case .year: "start.done.year" }
            let word = switch model.range { case .week: String(localized: "start.done.week"); case .month: String(localized: "start.done.month"); case .year: String(localized: "start.done.year") }
            PhoneDotDisplay(chart: chart, label: label,
                            summary: String(localized: "start.chart.summary \(chart.total) \(word) \(chart.late.reduce(0, +)) \(chart.planned.reduce(0, +))")) {
                if let change = chart.change, model.range != .year {
                    PWAFlow(spacing: 8) {
                        Text(verbatim: "\(change < 0 ? "↓" : "↑") \(abs(change)) %").font(PWA.mono(12)).foregroundStyle(PWA.color(0x6e4400, 0xffc81f))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(PWA.signal.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(model.range == .week ? "start.change.week" : "start.change.month")
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PhoneScreen.ink2)
                    }
                    .padding(.top, 8)
                }
                VStack(spacing: 0) {
                    figure("start.row.open", n.open, rule: true)
                    figure("start.row.inProgress", n.inProgress, rule: true)
                    figure("start.row.overdue", n.overdue, alert: n.overdue > 0, rule: false)
                }
                .padding(.top, 8)
            }
        }
    }

    private func figure(_ title: LocalizedStringKey, _ value: Int, alert: Bool = false, rule: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title).opacity(0.75)
                Spacer(minLength: 0)
                Text(verbatim: String(value)).font(PWA.mono(14)).foregroundStyle(alert ? PhoneScreen.badInk : PhoneScreen.ink)
            }
            .font(PWA.font(14, relativeTo: .subheadline))
            .padding(.vertical, 8)
            if rule { PhoneDottedRule().foregroundStyle(PhoneScreen.ink2.opacity(0.5)) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Projekte

    @ViewBuilder private func projects(_ n: DashboardNumbers) -> some View {
        if n.projects.isEmpty {
            PhoneStartEmpty(title: "start.projects.empty")
        } else {
            PWAFlow(spacing: 8) {
                Text(verbatim: String(n.projects.filter(\.onSchedule).count)).font(PWA.font(36, relativeTo: .largeTitle)).fontWeight(.ultraLight)
                    .monospacedDigit().accessibilityIdentifier("start.onSchedule")
                Text("start.projects.summary \(n.projects.count)").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
            }
            VStack(spacing: 0) {
                ForEach(Array(n.projects.enumerated()), id: \.element.id) { index, project in
                    if index > 0 { PhoneDottedRule().foregroundStyle(PWA.line) }
                    projectRow(project)
                }
            }
            Text("start.projects.hint").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
        }
    }

    private func projectRow(_ p: DashboardNumbers.Project) -> some View {
        let waiting = model.center?.waitingProjects.contains(p.projectID) == true
        let mark: Color? = waiting ? PWA.signal : p.onSchedule ? nil : PhoneScreen.alert
        return Button { app.selection = .project(p.projectID) } label: {
            VStack(alignment: .leading, spacing: 6) {
                PWAFlow(spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: p.name).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                        (p.total > 0 ? Text("start.projects.doneOf \(p.done) \(p.total)") : Text("start.projects.noTasks"))
                            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                    }
                    PWAFlow(spacing: 4) {
                        if waiting { PWAStatus(state: .waiting, title: Text("start.projects.waiting")) }
                        if !p.onSchedule {
                            PWAStatus(state: .late, title: (p.daysLate ?? 0) == 0 ? Text("start.projects.late") : Text("start.projects.daysLate \(p.daysLate ?? 0)"))
                        }
                        if p.stale { PhoneStateChip(symbol: "circle.lefthalf.filled", tint: PWA.color(0x6e4400, 0xffc81f), title: "start.projects.stale") }
                        if p.onSchedule, !p.stale, !waiting { PhoneStateChip(symbol: "checkmark.circle", tint: PWA.color(0x17834a, 0x33b06c), title: "start.projects.onTrack") }
                    }
                }
                PhoneTicks(percent: p.percent, mark: mark)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Für dich

    @ViewBuilder private var forYou: some View {
        if !model.needs.state.loaded, model.needs.failed {
            failed
        } else if !model.needs.state.loaded {
            loading
        } else if openNeeds.isEmpty {
            PhoneStartEmpty(title: "start.forYou.empty")
        } else {
            VStack(spacing: 8) {
                ForEach(openNeeds.prefix(2)) { item in need(item) }
            }
            if openNeeds.count > 2 {
                Button("start.forYou.all \(openNeeds.count)") { app.selection = .feed }
                    .buttonStyle(PhoneLinkStyle())
                    .accessibilityIdentifier("start.forYou.all")
            }
        }
    }

    private func need(_ item: FeedNeedsYou) -> some View {
        let question = item.kind == "question"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(verbatim: item.projectName)
                if let at = item.createdAt { Text(verbatim: " · "); Text(at, format: .relative(presentation: .named)) }
            }
            .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            Text(verbatim: PreviewText.plain(question ? item.title : item.taskTitle))
                .font(PWA.font(14, .semibold, relativeTo: .subheadline)).lineLimit(3)
            if question {
                if !item.options.isEmpty, item.options.count <= 3 {
                    PWAKeyRow(basis: 96) {
                        ForEach(Array(item.options.enumerated()), id: \.offset) { index, option in
                            Button { Task { await model.needs.answer(item, with: option, app) } } label: { Text(verbatim: option) }
                                .buttonStyle(PWAKey(primary: index == 0, height: 36, radius: 9, fontSize: 13))
                        }
                    }
                    .disabled(model.needs.busy.contains(item.id))
                }
                Button("start.forYou.open") { open(item.taskID, item.projectID, item.taskTitle) }.buttonStyle(PhoneLinkStyle())
                    .accessibilityIdentifier("start.forYou.open")
            } else {
                Button("start.forYou.review") { open(item.taskID, item.projectID, item.taskTitle) }
                    .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                    .accessibilityIdentifier("start.forYou.review")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("start.forYou.item")
    }

    private func open(_ taskID: UUID, _ projectID: UUID, _ title: String) {
        app.path = [app.tasks.first { $0.id == taskID } ?? TodoTask(id: taskID, projectID: projectID, title: title)]
    }

    // MARK: Als Nächstes fertig

    @ViewBuilder private func nextDone(_ n: DashboardNumbers) -> some View {
        if let next = n.nextMilestone {
            PhoneDial(percent: next.percent).frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("start.next.ring"))
                .accessibilityValue(Text(verbatim: "\(next.percent) %"))
            VStack(spacing: 4) {
                Button { app.selection = .project(next.projectID) } label: {
                    Text(verbatim: next.projectName).font(PWA.font(16, .medium)).multilineTextAlignment(.center)
                        .frame(minHeight: 44).padding(.horizontal, 12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                let days = next.daysLeft == 0 ? Text("start.next.today") : Text("start.next.days \(next.daysLeft)")
                Group {
                    Text("start.next.tasks \(next.done) \(next.total)")
                    Text("start.next.milestone \(next.title) \(next.dueAt.formatted(.dateTime.day().month(.wide)))") + Text(verbatim: " · ") + days
                }
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        } else {
            PhoneStartEmpty(title: "start.next.empty")
        }
    }

    // MARK: Fällig diese Woche

    @ViewBuilder private func dueThisWeek(_ n: DashboardNumbers) -> some View {
        if n.dueThisWeek.total == 0 {
            PhoneStartEmpty(title: "start.due.empty")
        } else {
            VStack(spacing: 0) {
                ForEach(Array(n.dueThisWeek.tasks.enumerated()), id: \.element.id) { index, task in
                    if index > 0 { PhoneDottedRule().foregroundStyle(PWA.line) }
                    HStack(spacing: 12) {
                        VStack(spacing: 0) {
                            if let due = task.dueAt {
                                Text(due, format: .dateTime.day()).font(PWA.font(14, .semibold, relativeTo: .subheadline))
                                Text(due, format: .dateTime.weekday(.abbreviated)).font(PWA.font(12, relativeTo: .caption))
                            }
                        }
                        .foregroundStyle(task.overdue ? PWA.bad : PWA.text)
                        .frame(minWidth: 44, minHeight: 44)
                        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .accessibilityHidden(true)
                        row(task.taskID, task.projectID, task.title,
                            Text(verbatim: task.projectName) + (task.overdue ? Text(verbatim: " · ") + Text("start.due.overdue") : Text(verbatim: "")))
                    }
                    .padding(.vertical, 4)
                }
            }
            if n.dueThisWeek.total > n.dueThisWeek.tasks.count {
                Text("start.due.more \(n.dueThisWeek.total - n.dueThisWeek.tasks.count)").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
        }
    }

    private func row(_ taskID: UUID, _ projectID: UUID, _ title: String, _ detail: Text) -> some View {
        Button { open(taskID, projectID, title) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).font(PWA.font(14, .medium, relativeTo: .subheadline))
                detail.font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("start.task")
    }

    // MARK: Aktivität

    @ViewBuilder private var activity: some View {
        if let items = model.activity {
            if items.isEmpty {
                PhoneStartEmpty(title: "start.activity.empty")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { PhoneDottedRule().foregroundStyle(PWA.line) }
                        activityRow(item).padding(.vertical, 4)
                    }
                }
            }
        } else if model.activityFailed {
            failed
        } else {
            loading
        }
    }

    @ViewBuilder private func activityRow(_ item: ActivityItem) -> some View {
        let actor: Text = item.actorType == "Person"
            ? (item.actorID == app.user?.id ? Text("activity.actor.you") : item.actorName.map { Text(verbatim: $0) } ?? Text("activity.actor.person"))
            : Text(item.actorType == "Run" ? "activity.actor.run" : "activity.actor.integration")
        let detail = actor + Text(verbatim: " · ") + activityWords(item.kind)
            + Text(verbatim: item.createdAt.map { " · " + $0.formatted(.dateTime.day().month(.abbreviated).hour().minute()) } ?? "")
        if let taskID = item.taskID {
            row(taskID, item.projectID, item.taskTitle ?? "", detail)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: item.projectName).font(PWA.font(14, .medium, relativeTo: .subheadline))
                detail.font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
        }
    }

    // MARK: Auslastung

    @ViewBuilder private var utilization: some View {
        let seatsFailed = model.seatsFailed && model.seats == nil
        if (model.numbers == nil && model.centerFailed) || seatsFailed { failed }
        VStack(spacing: 0) {
            if model.numbers != nil {
                stat("start.util.agents", Text(verbatim: String(model.center?.activeAgents ?? 0)), rule: !seatsFailed)
            } else if !model.centerFailed {
                stat("start.util.agents", Text(verbatim: "–"), rule: !seatsFailed)
            }
            if !seatsFailed {
                if let use = model.seats?.use {
                    stat("start.util.seats", Text("start.util.seatsValue \(use.running) \(use.total)"), rule: false)
                } else {
                    stat("start.util.seats", model.seats == nil ? Text(verbatim: "–") : Text("start.util.seatsNone"), rule: false)
                }
            }
        }
        SystemStatusBar()
    }

    private func stat(_ title: LocalizedStringKey, _ value: Text, rule: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title).foregroundStyle(PWA.muted)
                Spacer(minLength: 0)
                value.font(PWA.mono(14))
            }
            .font(PWA.font(14, relativeTo: .subheadline))
            .padding(.vertical, 8)
            if rule { PhoneDottedRule().foregroundStyle(PWA.line) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Ablauf

    @ViewBuilder private var flow: some View {
        if let seats = model.seats {
            let flow = seats.flow(userID: app.user?.id)
            if flow.isEmpty {
                PhoneStartEmpty(title: "start.flow.empty")
            } else {
                VStack(spacing: 8) {
                    ForEach(PipelineStation.allCases, id: \.self) { station in
                        let count = flow.count(station)
                        HStack(spacing: 8) {
                            Text(station.title).font(PWA.font(12, count > 0 ? .semibold : .regular, relativeTo: .caption))
                                .foregroundStyle(count > 0 ? PWA.text : PWA.muted)
                            Spacer(minLength: 0)
                            Text(verbatim: String(count)).font(PWA.font(30, relativeTo: .title)).fontWeight(.ultraLight).monospacedDigit()
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
                if flow.mine > 0 {
                    Text("start.flow.mine \(flow.mine)").font(PWA.mono(12)).foregroundStyle(PWA.color(0x6e4400, 0xffc81f))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(PWA.signal.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        } else if model.seatsFailed {
            failed
        } else {
            loading
        }
    }
}

extension PipelineStation {
    var title: LocalizedStringKey {
        switch self {
        case .ready: "start.station.ready"
        case .work: "start.station.work"
        case .waiting: "start.station.waiting"
        case .test: "start.station.test"
        case .review: "start.station.review"
        case .merge: "start.station.merge"
        case .release: "start.station.release"
        case .use: "start.station.use"
        }
    }
}

struct PhoneLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(PWA.font(12.8, .semibold, relativeTo: .footnote)).foregroundStyle(PWA.text)
            .frame(minHeight: 34).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// `border-dotted` between rows.
struct PhoneDottedRule: View {
    var body: some View {
        Line().stroke(style: StrokeStyle(lineWidth: 1, dash: [1, 2])).frame(height: 1).accessibilityHidden(true)
    }
    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// `status.svelte` for the two states `PWAStatus` does not have: in progress and done.
struct PhoneStateChip: View {
    let symbol: String
    let tint: Color
    let title: LocalizedStringKey
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(tint).accessibilityHidden(true)
            Text(title).font(PWA.font(12, .medium, relativeTo: .caption))
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .pwaWell(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// `ticks.svelte` with its mark: the next tick after the finished ones carries the state.
struct PhoneTicks: View {
    let percent: Int
    let mark: Color?
    var body: some View {
        let filled = DotMatrix.filledDots(percent: percent, total: 20)
        HStack(spacing: 3) {
            ForEach(0..<20, id: \.self) { i in
                let marked = mark != nil && i == min(19, filled)
                RoundedRectangle(cornerRadius: 2)
                    .fill(marked ? mark! : i < filled ? PWA.tickOn : PWA.dotOff)
                    .frame(width: 4, height: i < filled ? 18 : 17)
            }
        }
        .accessibilityHidden(true)
    }
}

/// `dial.svelte`: a ring of dots lit for the percentage, the figure in the middle.
struct PhoneDial: View {
    let percent: Int
    private static let count = 32
    var body: some View {
        let filled = DotMatrix.filledDots(percent: percent, total: Self.count)
        ZStack {
            ForEach(0..<Self.count, id: \.self) { i in
                Circle()
                    .fill(i < filled ? PWA.tickOn : i == filled && filled > 0 ? PWA.signal : PWA.dotOff)
                    .frame(width: i < filled ? 9 : 7, height: i < filled ? 9 : 7)
                    .offset(y: -64)
                    .rotationEffect(.degrees(Double(i) / Double(Self.count) * 360))
            }
            Text(verbatim: "\(percent) %").font(DisplayFont.font(size: 32, relativeTo: .title)).tracking(-1.9)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(width: 140, height: 140)
    }
}
#endif
