#if os(iOS)
import SwiftUI
import TodoCore

/// The decision stack (card 8D7100AF): one card at a time, newest on top, swipe or keys. It sits on "Für dich" only
/// (Lino 29.12.2026); `model.load` happens here.
struct DecisionStackView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.undoManager) private var undoManager
    @Environment(\.decisionStackVisit) private var visit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let model: DecisionStackModel
    var extras: [DecisionStackExtra] = []
    /// Say that nothing waits; off where the page has its own word for an empty page.
    var showsEmpty = true
    let openTask: (UUID, UUID, String) -> Void
    var changed: () async -> Void = {}

    @State private var drag: CGSize = .zero
    @State private var picture: FeedImage?

    private var items: [DecisionItem] { model.open(app) }

    private var order: [String] {
        let refs = items.map { DecisionStackRef(id: $0.id, createdAt: $0.createdAt) }
            + extras.map { DecisionStackRef(id: $0.id, createdAt: $0.createdAt) }
        return model.state.order(of: refs)
    }

    private var current: String? {
        if let pinned = model.pinned, order.contains(pinned) { return pinned }
        return order.first
    }

    var body: some View {
        let order = order
        let current = current
        let count = order.count + max(0, model.total - model.items.count)
        VStack(alignment: .leading, spacing: 10) {
            if model.failed, !model.loaded {
                loadFailed
            } else if !model.loaded {
                SkeletonRows(count: 3).frame(maxWidth: .infinity).padding(16).pwaModule()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("forMe.loading"))
                    .accessibilityIdentifier("stack.loading")
            } else {
                if current != nil || model.state.canTakeBack {
                    header(count: count, newer: current.flatMap(order.firstIndex) ?? 0)
                    if let note = model.note {
                        Text(verbatim: note).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                            .accessibilityIdentifier("stack.note")
                    }
                }
                if let current {
                    pile(current, behind: min(2, order.count - 1)).id(current)
                } else if showsEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.title2).foregroundStyle(PWA.muted).accessibilityHidden(true)
                        Text("stack.empty").font(PWA.font(16, .semibold)).multilineTextAlignment(.center)
                    }
                    .padding(24).frame(maxWidth: .infinity).pwaModule()
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("stack.empty")
                }
            }
        }
        .foregroundStyle(PWA.text)
        .font(PWA.font(15))
        .environment(\.pwaLook, true)
        .background(ShakeUndo(manager: undoManager, target: model, steps: model.state.canTakeBack) { [model, app] in
            Task { await model.takeBack(app) }
        })
        .task {
            model.onChanged = changed
            await model.load(app)
        }
        .onChange(of: visit) { _, _ in model.flush(); model.reopen() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { model.flush() } }
        .sheet(item: $picture) { image in
            NavigationStack {
                RemoteImage(attachmentID: image.attachmentID, contentMode: .fit).padding(Space.l)
                    .navigationTitle(Text(verbatim: image.label ?? image.filename))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { picture = nil } } }
            }
        }
    }

    private var loadFailed: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("stack.failed").font(PWA.font(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("stack.failed")
            Button("forMe.retry") { Task { await model.load(app) } }
                .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                .accessibilityIdentifier("stack.retry")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func header(count: Int, newer: Int) -> some View {
        let title = PWALabel(text: Text("stack.count \(count)")).accessibilityIdentifier("stack.count")
        let keys = HStack(spacing: 8) {
            if newer > 0 {
                Button("stack.newer \(newer)") { model.showNewest() }
                    .buttonStyle(PWAKey(height: 36, radius: 10, fontSize: 12.8, fill: false))
                    .accessibilityIdentifier("stack.newer")
            }
            Button { Task { await model.takeBack(app) } } label: {
                Label("stack.undo", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(PWAKey(height: 36, radius: 10, fontSize: 12.8, fill: false))
            .disabled(!model.state.canTakeBack)
            .accessibilityIdentifier("stack.undo")
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { title.fixedSize(); Spacer(minLength: 8); keys.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { title; keys }
        }
    }

    // MARK: Pile

    private func pile(_ id: String, behind: Int) -> some View {
        let item = items.first { $0.id == id }
        let swipe = DecisionSwipe(x: drag.width, y: drag.height)
        return Group {
            if let item {
                DecisionCardView(model: model, item: item, showPicture: { picture = $0 },
                                 open: { open(item) }, changed: changed, later: { model.postpone(id) },
                                 headerDrag: AnyGesture(dragGesture(item, vertical: true).map { _ in () }))
            } else if let extra = extras.first(where: { $0.id == id }) {
                VStack(spacing: 8) {
                    extra.view
                    Button { model.postpone(id) } label: { Label("stack.later", systemImage: "arrow.down") }
                        .buttonStyle(PWAKey(fill: false))
                        .accessibilityIdentifier("decision.later")
                }
            }
        }
        .overlay(alignment: swipe == .yes ? .topLeading : swipe == .no ? .topTrailing : .top) {
            if let item, let swipe, let word = word(swipe, item) {
                Text(verbatim: word).font(PWA.font(18, .semibold))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(PWA.text, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(PWA.moduleTop)
                    .padding(16)
                    .accessibilityHidden(true)
            }
        }
        .offset(drag)
        .rotationEffect(.degrees(Double(drag.width / 40)))
        .background(alignment: .bottom) {
            // Up to two edges of the cards behind.
            ZStack(alignment: .bottom) {
                if behind > 1 { RoundedRectangle(cornerRadius: 16).fill(PWA.moduleTop).opacity(0.5).padding(.horizontal, 24).offset(y: 14).frame(height: 40) }
                if behind > 0 { RoundedRectangle(cornerRadius: 16).fill(PWA.moduleTop).opacity(0.8).padding(.horizontal, 12).offset(y: 7).frame(height: 40) }
            }
            .accessibilityHidden(true)
        }
        .padding(.bottom, CGFloat(behind) * 7)
        // Sideways only here; the list still scrolls up and down.
        .simultaneousGesture(dragGesture(item, vertical: false))
    }

    private func dragGesture(_ item: DecisionItem?, vertical: Bool) -> some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard let item else { return }
                let move = value.translation
                if vertical {
                    guard move.height > abs(move.width) else { return }
                    drag = CGSize(width: 0, height: max(0, move.height))
                } else {
                    guard abs(move.width) > abs(move.height) || drag.width != 0 else { return }
                    drag = CGSize(width: move.width, height: 0)
                }
                if model.pinned != item.id { model.pin(item.id) }
            }
            .onEnded { _ in
                let swipe = DecisionSwipe(x: drag.width, y: drag.height)
                withAnimation(reduceMotion ? nil : .spring(duration: 0.25)) { drag = .zero }
                guard let item, let swipe, word(swipe, item) != nil else { return }
                perform(swipe, item)
            }
    }

    private func word(_ swipe: DecisionSwipe, _ item: DecisionItem) -> String? {
        if swipe == .later { return String(localized: "stack.later") }
        guard let pair = item.yesNo else { return nil }
        if swipe == .yes {
            // With a change request in the field nothing accepts (card 05B87E9E).
            if item.kind == .review, model.hasDraft(item.id) { return nil }
            return item.kind == .review ? String(localized: "pwa.accept") : pair.yes
        }
        return item.kind == .review ? String(localized: "cc.review.requestChanges") : pair.no
    }

    private func perform(_ swipe: DecisionSwipe, _ item: DecisionItem) {
        guard let pair = item.yesNo else {
            if swipe == .later { model.postpone(item.id) }
            return
        }
        switch swipe {
        case .later: model.postpone(item.id)
        case .yes: model.accept(item, option: pair.yes, app)
        case .no:
            if item.kind == .review { model.pin(item.id); model.modes[item.id] = .changes }
            else { model.answer(item, pair.no, app) }
        }
    }

    private func open(_ item: DecisionItem) {
        let focus: CardFocus? = item.questionID.map { .question($0) } ?? item.reviewID.map { .review($0) }
        if let focus { app.cardFocus = .init(taskID: item.taskID, focus: focus) }
        openTask(item.taskID, item.projectID, item.taskTitle)
    }
}

extension DecisionItem {
    var yesNo: DecisionYesNo? { DecisionYesNo(kind: kind, options: options, tapOnly: tapOnly, hasVariants: !variants.isEmpty) }
}

extension DecisionStackModel {
    func hasDraft(_ id: String) -> Bool { !(drafts[id]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }

    func answer(_ item: DecisionItem, _ text: String, own: Bool = false, _ app: AppModel) {
        guard let question = item.questionID else { return }
        let freeText = own && !item.options.isEmpty
        app.sentAnswers[question] = text
        decide(item, label: text, app) { _ = try await $0.answerQuestion(question, answer: text, freeText: freeText) }
    }

    /// "Ja": a review is accepted, a question gets its first answer.
    func accept(_ item: DecisionItem, option: String, _ app: AppModel) {
        switch item.kind {
        case .question: answer(item, option, app)
        case .review:
            guard !hasDraft(item.id) else { return }
            let task = item.taskID
            decide(item, label: String(localized: "pwa.accept"), app) { _ = try await $0.decideReview(taskID: task, decision: .accept) }
        case .plan:
            guard !hasDraft(item.id), let version = item.planVersion else { return }
            let task = item.taskID
            decide(item, label: String(localized: "stack.approvePlan"), app) {
                _ = try await $0.decidePlan(taskID: task, decision: .approve, version: version)
            }
        }
    }
}

// MARK: Card

/// One entry of the stack: who and where, picture, question, recommendation and the keys that answer it.
private struct DecisionCardView: View {
    @Environment(AppModel.self) private var app
    @Bindable var model: DecisionStackModel
    let item: DecisionItem
    let showPicture: (FeedImage) -> Void
    let open: () -> Void
    let changed: () async -> Void
    let later: () -> Void
    let headerDrag: AnyGesture<Void>

    @Environment(\.dynamicTypeSize) private var typeSize
    /// Keys sit side by side only while their words fit: with larger text they get fewer per row, and one each at
    /// the accessibility sizes.
    @ScaledMetric(relativeTo: .subheadline) private var keyBasis: CGFloat = 92
    @ScaledMetric(relativeTo: .subheadline) private var optionBasis: CGFloat = 128

    private var mode: DecisionReply? {
        model.modes[item.id] ?? (item.kind == .question && item.options.isEmpty ? .answer : nil)
    }
    private var draft: Binding<String> {
        Binding(get: { model.drafts[item.id] ?? "" }, set: { model.drafts[item.id] = $0; model.pin(item.id) })
    }
    /// Text in the field of a review or plan is meant as a change request: nothing accepts it then.
    private var locked: Bool { item.kind != .question && model.hasDraft(item.id) }

    private var kind: LocalizedStringKey {
        switch item.kind {
        case .question: "feed.kind.question"
        case .review: "feed.kind.review"
        case .plan: "pwa.kind.plan"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                head
                pictures
            }
            .contentShape(Rectangle())
            .gesture(headerDrag)
            content
            keys
            responsibility
            footer
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule(hatched: !item.attachmentIDs.isEmpty || !item.variants.isEmpty)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision.card.\(item.id)")
        .accessibilityAction(named: Text("stack.later"), later)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 4) {
            PWAStatus(state: .waiting, title: Text(kind))
            AuditTimeText(date: item.createdAt, label: item.kind == .question ? "time.asked" : "time.requested",
                          identifier: item.kind == .question ? "audit.asked" : "audit.requested")
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            Text(verbatim: "\(item.projectName) · \(item.taskTitle)")
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            if item.waitingAgents > 0 || item.blocking {
                Text(verbatim: [item.waitingAgents > 0 ? String(localized: "stack.waiting \(item.waitingAgents)") : nil,
                                item.blocking ? String(localized: "stack.blocking") : nil].compactMap { $0 }.joined(separator: " · "))
                    .font(PWA.font(12, .semibold, relativeTo: .caption))
                    .accessibilityIdentifier("decision.waiting")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Review files and variants have their own tiles: nothing is shown twice.
    @ViewBuilder private var pictures: some View {
        if item.attachmentIDs.isEmpty, item.variants.isEmpty, !item.images.isEmpty {
            ForEach(item.images.prefix(1)) { image in
                Button { showPicture(image) } label: { tile(image.attachmentID) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: image.label ?? image.filename))
                    .accessibilityHint(Text("cc.build.open"))
            }
            if item.images.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(item.images.dropFirst()) { image in
                            Button { showPicture(image) } label: {
                                RemoteImage(attachmentID: image.attachmentID)
                                    .frame(width: 88, height: 66).clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: image.label ?? image.filename))
                        }
                    }
                }
            }
        }
        ForEach(item.attachmentIDs, id: \.self) { file in
            Button(action: open) { tile(file) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("pwa.reviewFile"))
                .accessibilityIdentifier("review.file")
        }
    }

    private func tile(_ attachment: UUID) -> some View {
        // As high as on the web's phone view, so the keys stay on the first screen (card 8D7100AF).
        RemoteImage(attachmentID: attachment, contentMode: .fit)
            .frame(maxWidth: .infinity).frame(height: 144)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private var content: some View {
        MarkdownText(item.title).font(PWA.font(16, .semibold)).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("decision.title")
        if let detail = item.detail, !detail.isEmpty {
            Text(verbatim: plain(detail)).font(PWA.font(14, relativeTo: .subheadline)).foregroundStyle(PWA.muted).lineLimit(4)
        }
        if let recommendation = item.recommendation, !recommendation.isEmpty {
            Text("stack.recommendation \(plain(recommendation))").font(PWA.font(14, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .pwaWell(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("decision.recommendation")
        }
        if !item.variants.isEmpty {
            ReviewVariantsView(variants: item.variants, busy: false, choosingID: nil) { variant in
                guard !locked else { return }
                let task = item.taskID
                let label = item.variants.first { $0.id == variant }?.label ?? variant
                model.decide(item, label: label, app) { _ = try await $0.decideReview(taskID: task, decision: .accept, variantID: variant) }
            }
            .environment(\.variantTaskID, item.taskID)
        }
    }

    /// Below the keys: passing the decision on is the rarer step.
    @ViewBuilder private var responsibility: some View {
        if let id = item.questionID ?? item.reviewID {
            ResponsibilityLine(kind: item.kind == .question ? .question : .review, itemID: id, projectID: item.projectID,
                               assigneeID: item.assigneeID, assigneeName: item.assigneeName, runner: item.actor.type == "Run",
                               onChanged: changed)
        }
    }

    @ViewBuilder private var keys: some View {
        if item.kind == .question, item.yesNo == nil, !item.options.isEmpty {
            PWAKeyRow(basis: typeSize.isAccessibilitySize ? .infinity : optionBasis) {
                ForEach(Array(item.options.enumerated()), id: \.offset) { index, option in
                    Button { model.answer(item, option, app) } label: { Text(verbatim: option) }
                        .buttonStyle(PWAKey(primary: index == 0))
                        .accessibilityIdentifier("decision.option")
                }
            }
        }
        if let mode {
            PWAField(placeholder: placeholder(mode), text: draft, busy: model.sending,
                     sendLabel: mode == .changes ? "cc.review.requestChanges" : "cc.question.send",
                     fieldID: "decision.field", sendID: "decision.send") { send(mode) }
            if locked {
                Text("cc.review.accept.lockedHint").font(PWA.font(12, .medium, relativeTo: .caption))
            }
        }
        // Left is "Nein", right is "Ja", as the swipe.
        PWAKeyRow(basis: typeSize.isAccessibilitySize ? .infinity : keyBasis) {
            if let pair = item.yesNo, item.kind == .question {
                Button { model.answer(item, pair.no, app) } label: { Text(verbatim: pair.no) }
                    .buttonStyle(PWAKey()).accessibilityIdentifier("decision.no")
            } else if item.kind != .question {
                Button("cc.review.requestChanges") { model.pin(item.id); model.modes[item.id] = mode == .changes ? nil : .changes }
                    // Narrow padding: a third of an iPhone card must hold "Änderungen" in one piece.
                    .buttonStyle(PWAKey(horizontalPadding: 4)).accessibilityIdentifier("decision.changes")
            }
            Button(action: later) { Text("stack.later") }
                .buttonStyle(PWAKey()).accessibilityIdentifier("decision.later")
            if let pair = item.yesNo, item.kind == .question {
                Button { model.answer(item, pair.yes, app) } label: { Text(verbatim: pair.yes) }
                    .buttonStyle(PWAKey(primary: true)).accessibilityIdentifier("decision.yes")
            } else if item.kind == .review, item.variants.isEmpty {
                Button("pwa.accept") { model.accept(item, option: "", app) }
                    .buttonStyle(PWAKey(primary: true)).disabled(locked).accessibilityIdentifier("decision.accept")
            } else if item.kind == .plan {
                Button("stack.approvePlan") { model.accept(item, option: "", app) }
                    .buttonStyle(PWAKey(primary: true)).disabled(locked).accessibilityIdentifier("decision.approve")
            }
        }
        if item.tapOnly {
            Text("stack.tapOnly").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("decision.tapOnly")
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            PWA.line.frame(height: 1).padding(.horizontal, -16)
            HStack(spacing: 12) {
                if !(item.kind == .question && item.options.isEmpty) {
                    let reply: DecisionReply = item.kind == .question ? .answer : .comment
                    Button { model.pin(item.id); model.modes[item.id] = model.modes[item.id] == reply ? nil : reply } label: {
                        Label("stack.reply", systemImage: "arrowshape.turn.up.left").frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("decision.reply")
                }
                if item.kind == .question, let question = item.questionID, app.phone.account != nil, app.phone.state == .ready {
                    PhoneEntryButton(look: .card, focus: .question(question))
                }
                Spacer(minLength: 0)
                Button(action: open) {
                    Label("pwa.openDetails", systemImage: "chevron.right").labelStyle(TrailingIcon())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("decision.open")
            }
            .buttonStyle(.plain)
            .font(PWA.font(12.8, .semibold, relativeTo: .footnote))
        }
        .padding(.bottom, -12)
    }

    private func placeholder(_ mode: DecisionReply) -> LocalizedStringKey {
        switch mode {
        case .changes: "pwa.notePlaceholder"
        case .comment: "stack.commentPlaceholder"
        case .answer: item.options.isEmpty ? "pwa.answerPlaceholder" : "pwa.ownAnswer"
        }
    }

    private func send(_ mode: DecisionReply) {
        let text = (model.drafts[item.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        switch mode {
        case .answer: model.answer(item, text, own: true, app)
        case .comment: Task { await model.comment(item, text, app) }
        case .changes:
            let task = item.taskID
            if item.kind == .plan, let version = item.planVersion {
                model.decide(item, label: String(localized: "cc.review.requestChanges"), app) {
                    _ = try await $0.decidePlan(taskID: task, decision: .requestChanges, version: version, comment: text)
                }
            } else {
                model.decide(item, label: String(localized: "cc.review.requestChanges"), app) {
                    _ = try await $0.decideReview(taskID: task, decision: .requestChanges, note: text)
                }
            }
        }
    }

    private func plain(_ markdown: String) -> String { String(MarkdownFormat.attributed(markdown).characters) }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.title; configuration.icon }
    }
}

// MARK: Shake

/// Shaking takes back like the key, through iOS's own undo (the setting "Shake to Undo" decides). The view holds the
/// first responder while there is something to take back and no keyboard is up.
private struct ShakeUndo: UIViewRepresentable {
    let manager: UndoManager?
    let target: AnyObject
    let steps: Bool
    let undo: @MainActor () -> Void

    func makeUIView(context: Context) -> ResponderView { ResponderView() }

    func updateUIView(_ view: ResponderView, context: Context) {
        view.apply(manager: manager, target: target, steps: steps, undo: undo)
    }

    static func dismantleUIView(_ view: ResponderView, coordinator: ()) { view.clear() }

    final class ResponderView: UIView {
        private let own = UndoManager()
        private var shared: UndoManager?
        private weak var target: AnyObject?
        private var steps = false
        private var keyboard = false
        private var action: (@MainActor () -> Void)?

        override var canBecomeFirstResponder: Bool { true }
        override var undoManager: UndoManager? { shared ?? own }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = false
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(keyboardShown), name: UIResponder.keyboardWillShowNotification, object: nil)
            center.addObserver(self, selector: #selector(keyboardHidden), name: UIResponder.keyboardDidHideNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        @objc private func keyboardShown() { keyboard = true }
        @objc private func keyboardHidden() { keyboard = false; claim() }

        override func didMoveToWindow() { super.didMoveToWindow(); claim() }

        func apply(manager: UndoManager?, target: AnyObject, steps: Bool, undo: @escaping @MainActor () -> Void) {
            shared = manager
            self.target = target
            self.steps = steps
            action = undo
            register()
            claim()
        }

        private func claim() {
            if steps, window != nil, !keyboard, !isFirstResponder { becomeFirstResponder() }
        }

        /// Exactly one entry, "the last step": the model keeps the history.
        private func register() {
            guard let target, let manager = undoManager, !manager.isUndoing else { return }
            manager.removeAllActions(withTarget: target)
            guard steps else { return }
            manager.registerUndo(withTarget: target) { [weak self] _ in
                MainActor.assumeIsolated {
                    let undo = self?.action
                    Task { @MainActor in undo?(); self?.register() }
                }
            }
            manager.setActionName(String(localized: "stack.undoName"))
        }

        func clear() {
            if let target { undoManager?.removeAllActions(withTarget: target) }
            resignFirstResponder()
        }
    }
}

#if DEBUG
/// Invented data only.
private struct DecisionStackPreview: View {
    @State private var model = DecisionStackModel()
    private static let page = """
    {"total": 2, "items": [
      {"id": "question:1", "kind": "question", "projectID": "00000000-0000-0000-0000-000000000001", "projectName": "Gartenfest",
       "taskID": "00000000-0000-0000-0000-000000000002", "taskTitle": "Einladung drucken", "title": "Welche Farbe bekommt die Einladung?",
       "options": ["Gelb", "Grau"], "recommendation": "Gelb", "blocking": true, "waitingAgents": 1, "actor": {"type": "Integration", "id": "00000000-0000-0000-0000-000000000003", "name": "Claude"}},
      {"id": "question:2", "kind": "question", "projectID": "00000000-0000-0000-0000-000000000001", "projectName": "Gartenfest",
       "taskID": "00000000-0000-0000-0000-000000000002", "taskTitle": "Einladung drucken", "title": "Laden wir die Nachbarn ein?",
       "options": ["Ja", "Nein"], "tapOnly": false, "actor": {"type": "Integration", "id": "00000000-0000-0000-0000-000000000003", "name": "Claude"}}
    ]}
    """

    var body: some View {
        ScrollView {
            DecisionStackView(model: model, openTask: { _, _, _ in }).padding(16)
        }
        .background(PWA.sunken)
        .environment(AppModel())
        .task {
            if let page = try? JSONDecoder().decode(DecisionStackPage.self, from: Data(Self.page.utf8)) { model.preview(page) }
        }
    }
}

#Preview("Decision stack light") { DecisionStackPreview().preferredColorScheme(.light) }
#Preview("Decision stack dark") { DecisionStackPreview().preferredColorScheme(.dark) }
#Preview("Decision stack accessibility5") { DecisionStackPreview().dynamicTypeSize(.accessibility5) }
#endif
#endif
