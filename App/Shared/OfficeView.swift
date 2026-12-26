#if os(macOS)
import AppKit
import SwiftUI
import TodoCore

/// The agent office (card 7BBD6482, design/agent-office/): one figure per seat of the Brain's report, one room per project.
/// Read only; a click shows what the agent does and leads to its card.
@MainActor @Observable
final class OfficeModel {
    enum Failure: Equatable { case signedOut, forbidden, unreachable }

    /// The last good answer; kept when a later load fails.
    private(set) var response: SeatsResponse?
    private(set) var failure: Failure?
    private(set) var loading = false
    var selected: String?
    /// Set by tests and pictures; nil = the wall clock.
    var fixedNow: Date?

    var now: Date { fixedNow ?? Date() }
    var office: Office? { response.map { Office($0, now: now) } }

    init(response: SeatsResponse? = nil, failure: Failure? = nil, now: Date? = nil) {
        self.response = response
        self.failure = failure
        fixedNow = now
    }

    func load(_ fetch: (() async throws -> SeatsResponse)?) async {
        guard let fetch else { response = nil; failure = .signedOut; return }
        loading = true
        defer { loading = false }
        do {
            response = try await fetch()
            failure = nil
        } catch is CancellationError {
        } catch let error as APIError {
            if case .forbidden = error { response = nil; failure = .forbidden } else { failure = .unreachable }
        } catch {
            failure = .unreachable
        }
    }
}

/// The window: loads on its own while it is open.
struct OfficeWindow: View {
    static let id = "office"
    static let refreshSeconds = 20

    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var model = OfficeModel()

    var body: some View {
        OfficeView(model: model, reload: load, open: open)
            .task(id: app.sessionGeneration) {
                model = OfficeModel()
                // Restored on its own (no main window): start the session. Otherwise the main window does.
                if app.phase == .launching {
                    try? await Task.sleep(for: .seconds(2))
                    if app.phase == .launching { await app.start() }
                }
                while !Task.isCancelled {
                    await load()
                    try? await Task.sleep(for: .seconds(Self.refreshSeconds))
                }
            }
            .onChange(of: app.phase) { Task { await load() } }
            .preferredColorScheme(app.colorScheme.swiftUI)
    }

    private func load() async {
        let client = app.phase == .signedIn ? app.client : nil
        guard app.phase != .launching else { return }
        await model.load(client.map { client in { try await client.seats() } })
    }

    private func open(_ link: PushLink) {
        PushCoordinator.shared.open(link)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true && $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Everything the window shows, from the model alone (tests render it without a server).
struct OfficeView: View {
    let model: OfficeModel
    let reload: () async -> Void
    let open: (PushLink) -> Void

    static let floorSpace = "office.floor"
    @State private var detailLeading = false
    @State private var floorWidth: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(minWidth: 620, minHeight: 440)
        .background(Color.canvas)
    }

    // MARK: Header and banners

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            if let office = model.office, office.reported {
                counts(office).accessibilityIdentifier("office.counts")
            }
            Spacer(minLength: Space.s)
            if let updated = model.office?.updatedAt {
                Text("office.updated \(updated.formatted(date: .omitted, time: .shortened))")
                    .font(.callout).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("office.updated")
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
    }

    private func counts(_ office: Office) -> some View {
        var parts: [(String, Int, Color)] = [
            (office.count(.working) == 1 ? String(localized: "office.count.working.one") : String(localized: "office.count.working"), office.count(.working), .primary),
            (String(localized: "office.count.busy"), office.count(.busy), .primary),
            (office.count(.waiting) == 1 ? String(localized: "office.count.waiting.one") : String(localized: "office.count.waiting"), office.count(.waiting), .primary),
            (office.count(.idle) == 1 ? String(localized: "office.count.idle.one") : String(localized: "office.count.idle"), office.count(.idle), .officeWarn),
            (office.count(.stuck) == 1 ? String(localized: "office.count.stuck.one") : String(localized: "office.count.stuck"), office.count(.stuck), .officeBad),
            (String(localized: "office.count.free"), office.count(.free) + office.hiddenFree, .primary),
            (String(localized: "office.count.blocked"), office.count(.blocked) + office.hiddenBlocked, .primary),
            // Reported as a number only: the report holds 24 seats.
            (String(localized: "office.count.hidden"), office.hiddenRunning, .primary),
        ]
        parts.removeAll { $0.1 == 0 }
        let line = parts.enumerated().reduce(Text(verbatim: "")) { text, item in
            let (index, part) = item
            let piece = Text(verbatim: "\(part.1) ").bold() + Text(verbatim: part.0)
            return text + Text(verbatim: index == 0 ? "" : " · ") + piece.foregroundColor(part.2)
        }
        return line.font(.callout)
    }

    @ViewBuilder private var banner: some View {
        if let office = model.office, let updated = office.updatedAt {
            let time = updated.formatted(date: .omitted, time: .shortened)
            if model.failure == .unreachable {
                band("office.offline \(time)") {
                    Button("office.reload") { Task { await reload() } }.disabled(model.loading)
                }
            } else if office.stale {
                band("office.stale \(time)") { EmptyView() }
            }
        }
    }

    private func band(_ text: LocalizedStringKey, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: Space.m) {
            Label { Text(text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.officeWarn) }
            Spacer(minLength: Space.s)
            action()
        }
        .font(.callout)
        .padding(Space.m)
        .background(Color.questionFill, in: RoundedRectangle(cornerRadius: Radius.s))
        .foregroundStyle(Color.questionText)
        .accessibilityIdentifier("office.banner")
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let office = model.office, office.reported {
            floor(office)
        } else if model.response != nil {
            message("office.empty.title", "office.empty.text", retry: false)
        } else {
            switch model.failure {
            case .signedOut: message("office.signedOut.title", "office.signedOut.text", retry: false)
            case .forbidden: message("office.forbidden.title", "office.forbidden.text", retry: false)
            case .unreachable: message("office.failed.title", "office.failed.text", retry: true)
            case nil: placeholder
            }
        }
    }

    /// Loading: rooms with empty desks, shaped like what comes.
    private var placeholder: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                ProgressView().controlSize(.small)
                Text("office.loading")
            }
            .font(.callout)
            FlowLayout(spacing: Space.m) {
                ForEach([3, 2, 1], id: \.self) { desks in
                    HStack(alignment: .bottom, spacing: Space.xl) {
                        ForEach(0..<desks, id: \.self) { _ in
                            VStack(spacing: Space.s) {
                                RoundedRectangle(cornerRadius: 3).fill(Color.officeWall.opacity(0.5)).frame(width: 96, height: 34)
                                Capsule().fill(Color.officeWall.opacity(0.35)).frame(width: 80, height: 10)
                                Capsule().fill(Color.officeWall.opacity(0.35)).frame(width: 56, height: 10)
                            }
                        }
                    }
                    .padding(Space.xl)
                    .background(Color.officeRoom, in: RoundedRectangle(cornerRadius: Radius.xs))
                    .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(Color.officeWall, lineWidth: 4))
                }
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Space.l)
        .background(OfficeFloor())
    }

    private func message(_ title: LocalizedStringKey, _ text: LocalizedStringKey, retry: Bool) -> some View {
        VStack(spacing: Space.m) {
            Text(title).font(.headline)
            Text(text).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            if retry {
                Button("office.reload") { Task { await reload() } }
                    .buttonStyle(.borderedProminent).disabled(model.loading)
            }
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("office.message")
    }

    private func floor(_ office: Office) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                banner
                if let owner = office.sharedOwner {
                    Text("office.shared \(owner)").font(.callout)
                }
                if office.figures.allSatisfy({ $0.state == .free || $0.state == .blocked }) {
                    Text("office.nobody").font(.callout)
                        .accessibilityIdentifier("office.nobody")
                }
                if let note = OfficeWords.hidden(office) {
                    Label(note, systemImage: "info.circle")
                        .font(.callout)
                        .padding(Space.s)
                        .background(Color.canvas, in: RoundedRectangle(cornerRadius: Radius.s))
                        .accessibilityIdentifier("office.hidden")
                }
                RoomColumns(minWidth: 3 * (OfficeFigureButton.width + Space.xs) - Space.xs + Space.s * 2, spacing: Space.m) {
                    ForEach(office.rooms) { room in roomView(room) }
                }
                .grayscale(office.stale || model.failure != nil ? 1 : 0)
                Text("office.credit").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.l)
        }
        .background(OfficeFloor())
        .coordinateSpace(.named(Self.floorSpace))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { floorWidth = $0 }
        .overlay(alignment: detailLeading ? .topLeading : .topTrailing) {
            if let figure = office.figures.first(where: { $0.id == model.selected }) {
                OfficeDetail(figure: figure, now: model.now, open: open, close: { model.selected = nil })
                    .padding(Space.l)
            }
        }
    }

    private func roomView(_ room: Office.Room) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(verbatim: Self.title(room.kind)).font(.headline).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: Space.xs) {
                ForEach(room.figures) { figure in
                    OfficeFigureButton(figure: figure, now: model.now, selected: model.selected == figure.id) {
                        model.selected = model.selected == figure.id ? nil : figure.id
                    } position: { midX in
                        if model.selected == figure.id { detailLeading = midX > floorWidth / 2 }
                    }
                }
            }
        }
        .padding(Space.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.officeRoom, in: RoundedRectangle(cornerRadius: Radius.xs))
        .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(Color.officeWall, lineWidth: 4))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: Self.title(room.kind)))
    }

    static func title(_ kind: Office.RoomKind) -> String {
        switch kind {
        case .project(let name): name
        case .noProject: String(localized: "office.room.noProject")
        case .otherProject: String(localized: "office.room.otherProject")
        case .breakCorner: String(localized: "office.room.break")
        case .blocked: String(localized: "office.room.blocked")
        }
    }
}

/// The office's own surfaces and signal colours, light and dark in the asset catalog.
private extension ShapeStyle where Self == Color {
    static var officeFloor: Color { Color("OfficeFloor") }
    static var officeTile: Color { Color("OfficeTile") }
    static var officeRoom: Color { Color("OfficeRoom") }
    static var officeWall: Color { Color("OfficeWall") }
    static var officeDesk: Color { Color("OfficeDesk") }
    static var officeDeskTop: Color { Color("OfficeDeskTop") }
    static var officeScreen: Color { Color("OfficeScreen") }
    static var officeScreenOff: Color { Color("OfficeScreenOff") }
    static var officeScreenRim: Color { Color("OfficeScreenRim") }
    static var officeOk: Color { Color("OfficeOk") }
    static var officeBad: Color { Color("OfficeBad") }
    static var officeWarn: Color { Color("OfficeWarn") }
}

/// Words and colour of a state; text first, colour only on top.
enum OfficeWords {
    static func state(_ state: Office.State) -> String {
        switch state {
        case .working: String(localized: "office.state.working")
        case .waiting: String(localized: "office.state.waiting")
        case .idle: String(localized: "office.state.idle")
        case .stuck: String(localized: "office.state.stuck")
        case .busy: String(localized: "office.state.busy")
        case .free: String(localized: "office.state.free")
        case .blocked: String(localized: "office.state.blocked")
        }
    }

    static func color(_ state: Office.State) -> Color {
        switch state {
        case .working: .officeOk
        case .waiting, .idle: .officeWarn
        case .stuck: .officeBad
        case .busy, .free, .blocked: .textSecondary
        }
    }

    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return String(localized: "office.minutes \(minutes)") }
        if minutes < 48 * 60 { return String(localized: "office.hours \(minutes / 60)") }
        return String(localized: "office.days \(minutes / (24 * 60))")
    }

    static func stateLine(_ figure: Office.Figure, now: Date) -> String {
        let word = state(figure.state)
        guard figure.state != .free, figure.state != .blocked, let minutes = figure.minutes(now) else { return word }
        return "\(word) · \(duration(minutes))"
    }

    /// Spelled out: a key put together at run time is looked up as "office.block.%@" and shows as raw text.
    /// The seats the report only counts, in the words and numbers of the header: no second total to reconcile.
    static func hidden(_ office: Office) -> String? {
        let parts = [(office.hiddenRunning, String(localized: "office.count.hidden")),
                     (office.hiddenFree, String(localized: "office.count.free")),
                     (office.hiddenBlocked, String(localized: "office.count.blocked"))]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        guard !parts.isEmpty else { return nil }
        return String(localized: "office.hidden \(parts.joined(separator: ", "))")
    }

    static func block(_ category: String) -> String {
        switch category {
        case "weeklyGoal": String(localized: "office.block.weeklyGoal")
        case "timeWindow": String(localized: "office.block.timeWindow")
        case "machineLoad": String(localized: "office.block.machineLoad")
        case "disk": String(localized: "office.block.disk")
        case "quota": String(localized: "office.block.quota")
        default: String(localized: "office.block.other")
        }
    }

    static func subtitle(_ figure: Office.Figure) -> String {
        switch figure.state {
        case .free: return String(localized: "office.noJob")
        case .blocked:
            if let category = figure.blockCategory { return block(category) }
            return figure.blockReason ?? String(localized: "office.noReason")
        default:
            if let title = figure.title { return title }
            return figure.taskID.map { String(localized: "office.cardID \(String($0.uuidString.prefix(8)))") } ?? String(localized: "office.noCard")
        }
    }
}

private struct OfficeFigureButton: View {
    static let width: CGFloat = 124

    let figure: Office.Figure
    let now: Date
    let selected: Bool
    let action: () -> Void
    /// Horizontal middle on the floor, reported while the facts need to know it.
    let position: (CGFloat) -> Void
    @State private var midX: CGFloat = 0

    var body: some View {
        Button {
            action()
            position(midX)
        } label: {
            VStack(spacing: Space.xxs) {
                OfficeScene(figure: figure)
                Text(verbatim: figure.name).font(.callout.weight(.semibold)).multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                if let agent = figure.agent {
                    Text(verbatim: agent).font(.caption2).foregroundStyle(Color.textSecondary)
                }
                Text(verbatim: OfficeWords.subtitle(figure))
                    .font(.caption).multilineTextAlignment(.center)
                    .lineLimit(3, reservesSpace: true)
                Text(verbatim: OfficeWords.stateLine(figure, now: now))
                    .font(.caption.weight(.semibold)).foregroundStyle(OfficeWords.color(figure.state))
                if figure.isOverdue(now) {
                    Text("office.overdue").font(.caption2.weight(.bold)).foregroundStyle(Color.officeBad)
                }
            }
            .padding(Space.xs)
            .frame(width: Self.width)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: Radius.s).fill(selected ? Color.brand.opacity(0.1) : .clear))
            .overlay(RoundedRectangle(cornerRadius: Radius.s).strokeBorder(selected ? Color.brand : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(OfficeView.floorSpace)).midX } action: {
            midX = $0
            position($0)
        }
        .accessibilityLabel(Text(verbatim: [figure.name, figure.agent, figure.project, OfficeWords.subtitle(figure),
                                            OfficeWords.stateLine(figure, now: now),
                                            figure.isOverdue(now) ? String(localized: "office.overdue") : nil]
            .compactMap { $0 }.joined(separator: ", ")))
        .accessibilityIdentifier("office.figure.\(figure.name)")
    }
}

/// Rooms in equal columns that fill the window; each room goes into the currently shortest column.
private struct RoomColumns: Layout {
    let minWidth: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minWidth
        return CGSize(width: width, height: arrange(width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let count = max(1, min(subviews.count, Int((width + spacing) / (minWidth + spacing))))
        let column = (width - CGFloat(count - 1) * spacing) / CGFloat(count)
        var bottoms = Array(repeating: CGFloat.zero, count: count)
        return subviews.map { view in
            let height = view.sizeThatFits(ProposedViewSize(width: column, height: nil)).height
            let index = bottoms.indices.min { bottoms[$0] < bottoms[$1] }!
            let y = bottoms[index]
            bottoms[index] += height + spacing
            return CGRect(x: CGFloat(index) * (column + spacing), y: y, width: column, height: height)
        }
    }
}

/// Figure at its desk; free agents stand with a cup. A speech bubble repeats the state as a sign.
private struct OfficeScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let figure: Office.Figure

    var body: some View {
        ZStack(alignment: .bottom) {
            if figure.state == .free {
                sprite(frame: 0).padding(.bottom, Space.s)
                cup.offset(x: 24, y: -28)
            } else {
                if figure.state != .blocked {
                    Group {
                        if figure.state == .working, !reduceMotion {
                            TimelineView(.periodic(from: .now, by: 0.6)) { context in
                                sprite(frame: Int(context.date.timeIntervalSinceReferenceDate / 0.6) % 2)
                            }
                        } else {
                            sprite(frame: 0)
                        }
                    }
                    .offset(y: -18)
                }
                desk
            }
        }
        .frame(width: 112, height: 96, alignment: .bottom)
        .overlay(alignment: .topTrailing) { bubble }
        .accessibilityHidden(true)
    }

    private func sprite(frame: Int) -> some View {
        Image(decorative: OfficeSprites.image(look: figure.look, frame: frame), scale: 1)
            .interpolation(.none).resizable()
            .frame(width: 80, height: 80)
    }

    private var desk: some View {
        RoundedRectangle(cornerRadius: 3).fill(Color.officeDesk)
            .frame(width: 96, height: 34)
            .overlay(alignment: .top) { Rectangle().fill(Color.officeDeskTop).frame(height: 6) }
            .overlay(alignment: .topTrailing) {
                Rectangle().fill(figure.state == .working || figure.state == .busy ? Color.officeScreen : Color.officeScreenOff)
                    .frame(width: 28, height: 20)
                    .border(Color.officeScreenRim, width: 3)
                    .offset(x: -8, y: -20)
            }
    }

    private var cup: some View {
        Image(systemName: "cup.and.saucer.fill").font(.system(size: 14)).foregroundStyle(Color.textSecondary)
    }

    @ViewBuilder private var bubble: some View {
        let symbol: String? = switch figure.state {
        case .working: "chevron.right"
        case .waiting: "ellipsis"
        case .idle: "questionmark"
        case .stuck: "exclamationmark"
        case .blocked: "xmark"
        case .busy, .free: nil
        }
        if let symbol {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .foregroundStyle(figure.state == .stuck ? Color.canvas : OfficeWords.color(figure.state))
                .frame(width: 24, height: 20)
                .background(RoundedRectangle(cornerRadius: 7).fill(figure.state == .stuck ? Color.officeBad : Color.canvas))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.textSecondary, lineWidth: 1.5))
        }
    }
}

/// What the clicked figure does, and the two ways into Todolino.
struct OfficeDetail: View {
    let figure: Office.Figure
    let now: Date
    let open: (PushLink) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: figure.name).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text(verbatim: OfficeWords.stateLine(figure, now: now)).foregroundStyle(OfficeWords.color(figure.state))
                }
                Spacer(minLength: Space.s)
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
                    .tapTarget()
                    .accessibilityLabel(Text("office.close"))
                    .accessibilityIdentifier("office.detail.close")
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Space.m, verticalSpacing: Space.xs) {
                row("office.fact.agent", figure.agent)
                row("office.fact.project", figure.project)
                row("office.fact.card", figure.state == .free || figure.state == .blocked ? nil : OfficeWords.subtitle(figure))
                row("office.fact.now", figure.doing == figure.title ? nil : figure.doing)
                row("office.fact.reason", figure.reason)
                row("office.fact.blocked", figure.state == .blocked || figure.state == .free ? OfficeWords.subtitle(figure) : nil)
                row("office.fact.lastSign", figure.lastSign.map {
                    String(localized: "office.ago \(OfficeWords.duration(max(0, Int(now.timeIntervalSince($0) / 60))))")
                })
                row("office.fact.deadline", figure.deadline.map {
                    let date = $0.formatted(date: .abbreviated, time: .shortened)
                    return figure.isOverdue(now) ? "\(date) · \(String(localized: "office.overdue"))" : date
                })
            }
            if let taskID = figure.taskID {
                HStack(spacing: Space.s) {
                    Button("office.openCard") { open(.task(taskID: taskID, projectID: figure.projectID)) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("office.openCard")
                    Button("office.openChat") { open(.card(taskID: taskID, projectID: figure.projectID, focus: .chat)) }
                        .accessibilityIdentifier("office.openChat")
                }
                .padding(.top, Space.xs)
            }
        }
        .padding(Space.l)
        .frame(width: 340, alignment: .leading)
        .background(Color.canvas, in: RoundedRectangle(cornerRadius: Radius.m))
        .overlay(RoundedRectangle(cornerRadius: Radius.m).strokeBorder(Color.hairline))
        .shadow(radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("office.detail")
    }

    @ViewBuilder private func row(_ label: LocalizedStringKey, _ value: String?) -> some View {
        if let value {
            GridRow {
                Text(label).foregroundStyle(Color.textSecondary)
                Text(verbatim: value).fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
        }
    }
}

/// Checkered floor.
private struct OfficeFloor: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.officeFloor))
            let tile: CGFloat = 24
            for row in 0...Int(size.height / tile) {
                for column in stride(from: row % 2, through: Int(size.width / tile), by: 2) {
                    context.fill(Path(CGRect(x: CGFloat(column) * tile, y: CGFloat(row) * tile, width: tile, height: tile)),
                                 with: .color(.officeTile))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Layers of the MetroCity atlas (scripts/build-office-sprites.swift): 32-pixel cells, six front frames per row;
/// rows 0-5 skin, 6-11 outfit, 12-19 hair.
@MainActor
enum OfficeSprites {
    private static let atlas = NSImage(named: "OfficeSprites")?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    private static var cache: [Int: CGImage] = [:]

    static func image(look: Int, frame: Int) -> CGImage {
        let layers = [look % 6, 6 + (look / 6) % 6, 12 + (look / 36) % 8]
        let key = layers[0] + 100 * layers[1] + 10_000 * layers[2] + 1_000_000 * frame
        if let cached = cache[key] { return cached }
        let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for row in layers {
            if let cell = atlas?.cropping(to: CGRect(x: frame * 32, y: row * 32, width: 32, height: 32)) {
                context.draw(cell, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            }
        }
        let image = context.makeImage()!
        cache[key] = image
        return image
    }
}
#endif
