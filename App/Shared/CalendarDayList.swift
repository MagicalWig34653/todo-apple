import SwiftUI
import TodoCore

/// iPhone (and every layout at accessibility text sizes): header with date, week strip to pick a day, the day's cards in
/// time order, "Ohne Termin" as a sheet. Static in phase 1 (no dragging, no writing).
struct CalendarDayList: View {
    @Bindable var model: CalendarModel
    @State private var showUnscheduled = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                CalendarWeekStrip(model: model)
                if model.isSample { CalendarSampleNote() }
                CalendarLoadNotice(model: model)
                cards
            }
            .pageMargins().padding(.vertical, Space.s)
            .readableWidth()
        }
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { unscheduledBar }
        .sheet(isPresented: $showUnscheduled) { CalendarUnscheduledSheet(model: model) }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            // Accessibility sizes: the full week title wraps and the controls sit below it; everything scrolls with the page.
            if typeSize.isAccessibilitySize {
                Text(verbatim: CalendarFormat.weekTitle(model.window, calendar: model.calendar))
                    .font(.sectionTitle).foregroundStyle(Color.textSecondary)
                CalendarWeekControls(model: model)
            } else {
                HStack(spacing: Space.s) {
                    Text(verbatim: CalendarFormat.weekTitle(model.window, calendar: model.calendar))
                        .font(.sectionTitle).foregroundStyle(Color.textSecondary).lineLimit(1)
                    Spacer(minLength: Space.s)
                    CalendarWeekControls(model: model)
                }
            }
            Text(verbatim: CalendarFormat.dayLong(model.selectedDay))
                .screenTitleStyle().lineLimit(typeSize.isAccessibilitySize ? nil : 2).minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.7)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: summary).font(.subheadline.weight(.medium)).foregroundStyle(Color.textSecondary)
        }
    }

    private var summary: String {
        let content = model.selectedContent
        let count = content.allDay.count + content.timed.count
        let conflicts = (content.allDay + content.timed.map(\.entry)).filter { !model.marks(for: $0).isEmpty }.count
        var text = String(localized: "calendar.cardCount \(count)")
        if conflicts > 0 { text += " · " + String(localized: "calendar.conflictCount \(conflicts)") }
        return text
    }

    // MARK: Cards of the day

    private enum Row: Identifiable {
        case planned(ScheduleEntry), dueOnly(ScheduleEntry)
        var id: String {
            switch self {
            case .planned(let e): "p-\(e.id)"
            case .dueOnly(let e): "d-\(e.id)"
            }
        }
    }

    /// All-day cards first, then planned cards and plain due dates by time of day.
    private var rows: [Row] {
        let content = model.selectedContent
        let shown = Set((content.allDay + content.timed.map(\.entry)).map(\.id))
        var timed: [(minute: Int, order: Int, row: Row)] = content.timed.map { ($0.startMinute, 0, .planned($0.entry)) }
        for e in content.due where !shown.contains(e.id) {
            let c = model.calendar.dateComponents([.hour, .minute], from: e.dueAt ?? model.selectedDay)
            timed.append(((c.hour ?? 0) * 60 + (c.minute ?? 0), 1, .dueOnly(e)))
        }
        timed.sort { ($0.minute, $0.order) < ($1.minute, $1.order) }
        return content.allDay.map { .planned($0) } + timed.map(\.row)
    }

    @ViewBuilder private var cards: some View {
        let rows = rows
        if rows.isEmpty && model.state != .loading {
            EmptyState(symbol: "calendar", title: "calendar.empty", message: "calendar.emptyHint", tint: .tilePurple)
                .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: Space.s) {
                ForEach(rows) { row in
                    switch row {
                    case .planned(let e): card(e, marks: model.cardMarks(e))
                    case .dueOnly(let e): card(e, marks: model.cardMarks(e).filter { !$0.isDue })
                    }
                }
            }
        }
    }

    /// Tap opens the detail (full title, start, duration, due date); long press offers "Start und Dauer" and "Entplanen".
    private func card(_ e: ScheduleEntry, marks: [CalendarMark]) -> some View {
        Button { model.openDetail(e.id) } label: {
            CalendarEntryCard(entry: e, marks: marks, projectName: model.projectName(e.projectID), projectColor: model.projectColor(e.projectID))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("calendar.card.\(e.title)")
        .calendarMenu(model, e)
    }

    // MARK: "Ohne Termin"

    private var unscheduledBar: some View {
        Button { showUnscheduled = true } label: {
            // At accessibility sizes the label gets the whole width ("Ohne Termin" broke into "Ohn/e/Ter-/min" beside icon, badge and chevron).
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s)) : AnyLayout(HStackLayout(spacing: Space.m))
            layout {
                HStack(spacing: Space.m) {
                    Image(systemName: "tray.full").foregroundStyle(Color.brandText)
                    Text("calendar.unscheduled").font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: Space.s) }
                HStack(spacing: Space.m) {
                    if !model.unscheduled.isEmpty { CountBadge(count: model.unscheduled.count, tint: .brand) }
                    Image(systemName: "chevron.up").font(.caption.weight(.bold)).foregroundStyle(Color.textSecondary)
                }
            }
            .padding(Space.m)
            .frame(minHeight: TapTarget.minimum)
            .cardSurface(radius: Radius.l)
        }
        .buttonStyle(PressableStyle())
        .pageMargins().padding(.vertical, Space.s).readableWidth()
        .background(.bar)
        .accessibilityIdentifier("calendar.unscheduledButton")
        .accessibilityValue(Text("calendar.unscheduledCount \(model.unscheduled.count)"))
    }
}

// MARK: Week strip

/// Seven days to pick from. At accessibility sizes the strip scrolls sideways instead of squeezing seven columns.
struct CalendarWeekStrip: View {
    @Bindable var model: CalendarModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) { buttons }
                }
                .onAppear { proxy.scrollTo(model.calendar.startOfDay(for: model.selectedDay), anchor: .center) }
            }
        } else {
            HStack(spacing: Space.xs) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        ForEach(model.window.days, id: \.self) { day in
            CalendarDayButton(day: day, selected: model.calendar.isDate(day, inSameDayAs: model.selectedDay),
                              isToday: model.calendar.isDate(day, inSameDayAs: model.today), count: count(day)) { model.select(day) }
                .id(day)
        }
    }

    private func count(_ day: Date) -> Int {
        let c = model.content(for: day)
        return c.allDay.count + c.timed.count
    }
}

struct CalendarDayButton: View {
    let day: Date
    let selected: Bool
    let isToday: Bool
    let count: Int
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var height = CalendarMetrics.dayButtonHeight

    var body: some View {
        Button(action: action) {
            VStack(spacing: Space.xxs) {
                Text(verbatim: CalendarFormat.weekdayShort(day)).font(.caption.weight(.semibold))
                    .foregroundStyle(selected ? Color.onBrand : Color.textSecondary)
                Text(verbatim: CalendarFormat.dayNumber(day)).font(.title3.weight(.bold)).monospacedDigit()
                    .foregroundStyle(selected ? Color.onBrand : (isToday ? Color.brandText : Color.primary))
                Circle().fill(count > 0 ? (selected ? Color.onBrand : Color.brand) : Color.clear).frame(width: Space.xs, height: Space.xs)
            }
            .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity, minHeight: height)
            .padding(.horizontal, typeSize.isAccessibilitySize ? Space.m : 0)
            .background(selected ? Color.brand : Color.clear, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            .overlay {
                if isToday && !selected {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous).strokeBorder(Color.brand, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: CalendarFormat.dayLong(day) + (isToday ? ", " + String(localized: "calendar.today") : "")))
        .accessibilityValue(Text("calendar.cardCount \(count)"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("calendar.day.\(CalendarFormat.dayNumber(day))")
    }
}

// MARK: Sheet "Ohne Termin"

struct CalendarUnscheduledSheet: View {
    let model: CalendarModel
    @Environment(\.dismiss) private var dismiss

    /// Closes the sheet first: two sheets of one screen cannot swap in the same frame.
    private func open(_ id: UUID) {
        dismiss()
        Task { try? await Task.sleep(for: .milliseconds(450)); model.openDetail(id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s) {
                    if model.unscheduled.isEmpty {
                        EmptyState(symbol: "tray", title: "calendar.unscheduled.empty", message: "calendar.unscheduled.emptyHint", tint: .tileBlue)
                            .frame(maxWidth: .infinity)
                    }
                    ForEach(model.unscheduled) { e in
                        Button { open(e.id) } label: {
                            UnscheduledCard(entry: e, projectName: model.projectName(e.projectID), projectColor: model.projectColor(e.projectID))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isButton)
                        .calendarMenu(model, e)
                    }
                }
                .pageMargins().padding(.vertical, Space.s)
                .readableWidth()
            }
            .background(Color.canvas)
            .navigationTitle("calendar.unscheduled")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("ok") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 480, minHeight: 380, idealHeight: 520)
        #endif
    }
}

/// Shown while loading and after a failed load (live model only).
struct CalendarLoadNotice: View {
    let model: CalendarModel
    @Environment(AppModel.self) private var app

    var body: some View {
        switch model.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity).accessibilityLabel(Text("loading"))
        case .failed:
            HStack(spacing: Space.s) {
                Image(systemName: "exclamationmark.triangle")
                Text("calendar.loadFailed").font(.footnote.weight(.medium))
                Spacer(minLength: 0)
                Button("calendar.retry") { Task { await model.load(app) } }.font(.footnote.weight(.semibold)).tapTarget()
            }
            .foregroundStyle(Color.dueOverdue)
            .padding(Space.m)
            .background(Color.dueOverdue.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        case .idle, .loaded:
            EmptyView()
        }
    }
}
