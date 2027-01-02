#if os(iOS)
import SwiftUI
import TodoCore

/// The iPhone page "Aufgaben" (`TasksView.svelte`, card 90421CDE): Liste | Kalender, four segments, task modules.
struct PhoneTasksView: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @State private var adding = false

    /// "+" on "Heute" makes a task due today; the same for the empty page's button.
    private var newDueDate: Date? { model.planSection == .today ? DueFormat.today() : nil }

    /// Tasks without a due date, as "Eingang" of the web app.
    private var inbox: [TodoTask] { model.tasks.filter { !$0.isDone && !meta.isSubtask($0.id) && meta.planning(for: $0.id)?.dueAt == nil } }
    private var today: [TodoTask] {
        (meta.overdue + model.today.sorted { ($0.planning.dueAt ?? .distantFuture) < ($1.planning.dueAt ?? .distantFuture) }).map(\.task)
    }

    private var items: [TodoTask] {
        switch model.planSection {
        case .today: today
        case .upcoming: model.upcoming.sorted { ($0.planning.dueAt ?? .distantFuture) < ($1.planning.dueAt ?? .distantFuture) }.map(\.task)
        case .upNext: model.upNext.map(\.task)
        case .inbox: inbox
        }
    }

    private var hint: LocalizedStringKey {
        switch model.planSection {
        case .today: "pwa.tasks.hint.today"
        case .upcoming: "pwa.tasks.hint.upcoming"
        case .upNext: "pwa.tasks.hint.upNext"
        case .inbox: "pwa.tasks.hint.inbox"
        }
    }

    private var empty: LocalizedStringKey {
        switch model.planSection {
        case .today: "pwa.tasks.empty.today"
        case .upcoming: "pwa.tasks.empty.upcoming"
        case .upNext: "pwa.tasks.empty.upNext"
        case .inbox: "pwa.tasks.empty.inbox"
        }
    }

    private var loaded: Bool { model.planSection == .inbox ? model.agendaLoaded || !model.tasks.isEmpty : model.agendaLoaded }
    private var failed: Bool { model.planSection == .upNext && model.upNextFailed && model.upNext.isEmpty }

    var body: some View {
        PhonePageList {
            VStack(alignment: .leading, spacing: 14) {
                PhonePageHead(title: "view.plan")
                PhoneModeSwitch()
                PhoneSectionKeys(counts: [.today: today.count, .inbox: inbox.count])
                Text(hint).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .phoneRow(top: 10, bottom: 10)

            if !meta.overdue.isEmpty && model.planSection == .today {
                // Only the app has this: move everything overdue to today in one step.
                Button("agenda.reschedule") { Task { for p in meta.overdue { await meta.schedule(p.task, to: DueFormat.today(), model) } } }
                    .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                    .phoneRow(top: 0)
                    .accessibilityIdentifier("phone.reschedule")
            }

            if failed {
                PhoneLoadFailed { await model.reloadAgenda() }.phoneRow()
            } else if items.isEmpty && !loaded {
                PhoneSkeleton().phoneRow()
                PhoneSkeleton().phoneRow()
            } else if items.isEmpty {
                PhoneEmpty(symbol: model.planSection == .inbox ? "tray" : "checkmark.circle", title: empty) {
                    if model.planSection == .today && !inbox.isEmpty {
                        Text("pwa.tasks.inboxWaiting \(inbox.count)").multilineTextAlignment(.center)
                        Button("pwa.tasks.openInbox") { model.planSection = .inbox }.buttonStyle(.plain).underline()
                            .frame(minHeight: 44)
                    }
                    Button("pwa.newTask") { adding = true }
                        .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                }
                .phoneRow()
                .accessibilityIdentifier("phone.tasks.empty")
            } else {
                ForEach(items) { PhoneTaskLine(task: $0, planned: model.planSection != .inbox).phoneRow() }
            }
        }
        .refreshable { await model.reloadAgenda(); await model.reload() }
        .task { await model.reloadAgenda() }
        .quickAdd(dueDate: newDueDate)
        .sheet(isPresented: $adding) { QuickAddSheet(projectID: nil, dueDate: newDueDate).environment(\.pwaLook, false) }
    }
}

/// Liste | Kalender.
struct PhoneModeSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        PWASegmented(options: PlanMode.allCases.map { (id: $0.rawValue, title: $0.title) }, chosen: model.planMode.rawValue) {
            model.planMode = PlanMode(rawValue: $0) ?? .list
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planMode")
    }
}

/// The four segments, two keys per row (`Segmented wrap`); one per row at accessibility text sizes.
struct PhoneSectionKeys: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let counts: [PlanSection: Int]
    @Namespace private var thumb

    var body: some View {
        let all = PlanSection.allCases
        let perRow = typeSize.isAccessibilitySize ? 1 : 2
        VStack(spacing: 2) {
            ForEach(Array(stride(from: 0, to: all.count, by: perRow)), id: \.self) { start in
                HStack(spacing: 2) { ForEach(all[start..<min(start + perRow, all.count)]) { key($0) } }
            }
        }
        .padding(5)
        .pwaWell(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.25), value: model.planSection)
        .sensoryFeedback(.selection, trigger: model.planSection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planSection")
    }

    private func key(_ section: PlanSection) -> some View {
        let on = section == model.planSection
        return Button { model.planSection = section } label: {
            HStack(spacing: 6) {
                Text(section.title).font(PWA.font(13.5, on ? .semibold : .medium, relativeTo: .footnote))
                    .foregroundStyle(on ? PWA.text : PWA.text2)
                if let count = counts[section], count > 0 {
                    Text(verbatim: String(count)).font(PWA.mono(12, .regular)).foregroundStyle(on ? PWA.text2 : PWA.muted)
                }
            }
            .padding(.horizontal, 8).padding(.bottom, on ? 3 : 0)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if on {
                    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                        .background(PWA.keyRim, in: shape.offset(y: 3))
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 5)
                        .padding(.bottom, 3)
                        .matchedGeometryEffect(id: "thumb", in: thumb)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The count is a value, so the key keeps the section's name.
        .accessibilityLabel(Text(section.title))
        .accessibilityValue(counts[section].map { $0 > 0 ? String($0) : "" } ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
#endif
