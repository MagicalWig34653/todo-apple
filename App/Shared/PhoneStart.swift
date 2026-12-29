#if os(iOS)
import SwiftUI
import TodoCore

/// The start page of the web app's phone view ("Übersicht", `DashboardView.svelte`, card 0D43EA32): greeting, range and
/// "Anpassen", then one column of widgets in the order stored for the account.
struct PhoneStartPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = PhoneStartModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PhoneHeader()
                heading
                if model.editing { hint }
                if model.saveFailed {
                    Text("start.saveFailed").font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.bad)
                }
                let shown = model.editing ? model.layout : model.layout.filter(\.visible)
                if shown.isEmpty {
                    PhoneStartEmpty(title: "start.allHidden").padding(16).frame(maxWidth: .infinity).pwaModule()
                } else {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, widget in
                        PhoneWidget(model: model, widget: widget, first: index == 0, last: index == shown.count - 1)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 32)
            .foregroundStyle(PWA.text)
            .font(PWA.font(15))
            .environment(\.pwaLook, true)
        }
        .background(Color.canvas)
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle("start.title")
        .refreshable { await model.load(app) }
        .task {
            LiveHub.shared.subscribe(model) { [weak model, weak app] in
                guard let model, let app else { return }
                await model.load(app)
            }
            await model.load(app)
        }
        .task { await app.systemStatus.poll(app) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.load(app) } } }
        .accessibilityIdentifier("start.screen")
    }

    private var hint: some View {
        Text("start.customizeHint").font(PWA.font(14, relativeTo: .subheadline))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Heading

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = app.user?.displayName.split(separator: " ").first.map(String.init) ?? ""
        if hour < 11 { return String(localized: "start.morning \(name)") }
        return hour < 18 ? String(localized: "start.day \(name)") : String(localized: "start.evening \(name)")
    }

    private var summary: Text? {
        guard let n = model.numbers else { return nil }
        let open = n.open + n.done == 0 ? Text("start.noTasks") : Text("start.openCount \(n.open)")
        guard n.overdue > 0 else { return open }
        return open + Text(verbatim: " · ") + Text("start.overdueCount \(n.overdue)").foregroundStyle(PWA.bad).fontWeight(.semibold)
    }

    private var chartShown: Bool {
        guard let n = model.numbers, n.open + n.done > 0 else { return false }
        return model.layout.contains { $0.id == .openTasks && $0.visible }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                Text(verbatim: greeting)
                    .font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("start.greeting")
                if let summary {
                    summary.font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
                        .padding(.top, 4)
                        .accessibilityIdentifier("start.summary")
                }
            }
            PWAFlow(spacing: 12) {
                if chartShown {
                    PWASegmented(options: [("week", "start.range.week"), ("month", "start.range.month"), ("year", "start.range.year")],
                                 chosen: model.range.rawValue) { model.range = DashboardRange(rawValue: $0) ?? .month }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(Text("start.range.label"))
                }
                if model.editing {
                    Button("start.reset") { model.change(DashboardLayout.standard, app) }
                        .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                        .accessibilityIdentifier("start.reset")
                }
                Button { model.editing.toggle() } label: {
                    Label(model.editing ? "start.done" : "start.customize", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(PWAKey(primary: model.editing, height: 34, radius: 9, fontSize: 12.8, fill: false))
                .accessibilityAddTraits(model.editing ? .isSelected : [])
                .accessibilityIdentifier("start.customize")
            }
        }
        .padding(.bottom, 4)
    }
}

/// Items side by side, wrapping onto further lines (`flex flex-wrap items-center`).
struct PWAFlow: Layout {
    var spacing: CGFloat = 8

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        var lines: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width { size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { lines.append([]); x = 0 }
            lines[lines.count - 1].append((index, size))
            x += size.width + spacing
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let all = lines(width, subviews)
        let height = all.map { $0.map(\.size.height).max() ?? 0 }.reduce(0, +) + spacing * CGFloat(max(0, all.count - 1))
        let used = all.map { $0.map(\.size.width).reduce(0, +) + spacing * CGFloat(max(0, $0.count - 1)) }.max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            let height = line.map(\.size.height).max() ?? 0
            var x = bounds.minX
            for item in line {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += height + spacing
        }
    }
}

struct PhoneStartEmpty: View {
    let title: LocalizedStringKey
    var body: some View {
        Text(title).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 16)
            .accessibilityIdentifier("start.widget.empty")
    }
}
#endif
