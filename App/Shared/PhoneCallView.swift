#if os(iOS)
import SwiftUI
import TodoCore

// MARK: Gesprächsbildschirm (Konzept 046BF783, Variante A: Plakette oben)

/// Button in the title bar of #brain: consent once, then the full screen call.
struct PhoneCallButton: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var call: PhoneCall?
    @State private var askConsent = false
    @State private var consented = false
    @State private var shown: PhoneCall?
    @State private var startFailure: PhoneFailure?
    let model: BrainModel
    /// Test double for screenshots and UI tests (debug host); `nil` uses the signed-in server.
    var testCall: (() -> PhoneCall)?
    var testAccount: UUID?
    var testStatus: PhoneAccount?
    private let consent = UserDefaultsVoiceConsentStore()

    /// Own consent: unlike voice messages (processed on the Mac), a call goes to OpenAI.
    private var consentServer: String { "\(app.client?.baseURL.absoluteString ?? "")|gespraech2" }

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard let user = testAccount ?? app.user?.id else { return }
                        if consent.isGranted(account: user, server: consentServer) { begin() } else { askConsent = true }
                    } label: {
                        // Not a `Label`: the toolbar would drop its title (Konzept 3.1: symbol and text).
                        HStack(spacing: Space.xs) {
                            Image(systemName: "phone.fill").foregroundStyle(Color.brand)
                            // Brand red text on the glass capsule is 3.7:1 in dark mode.
                            Text("phone.button").foregroundStyle(Color.primary)
                        }
                    }
                    .tint(.brand)
                    .accessibilityLabel(Text("phone.button.a11y"))
                    .accessibilityIdentifier("brain.call")
                }
            }
            // Own sheet, not a system alert: its grey text on glass stayed below 4.5:1.
            .sheet(isPresented: $askConsent) {
                PhoneConsentSheet(usage: model.phoneAccount?.usage?.label, accept: {
                    askConsent = false
                    if let user = testAccount ?? app.user?.id {
                        consent.save(VoiceConsentRecord(version: VoiceConsent.currentVersion, acceptedAt: Date()), account: user, server: consentServer)
                        consented = true
                    }
                }, decline: { askConsent = false })
            }
            .onChange(of: askConsent) { _, open in
                // The call starts after the sheet is gone; two presentations cannot overlap.
                if !open, consented { consented = false; Task { try? await Task.sleep(for: .milliseconds(600)); begin() } }
            }
            .task { await loadAccount() }
            .fullScreenCover(item: $call, onDismiss: ended) { call in
                PhoneCallView(call: call, onStartFailure: { startFailure = $0; self.call = nil }, onRetry: {
                    // The cover has to be gone before the next one comes up (as after the consent sheet).
                    self.call = nil
                    Task { try? await Task.sleep(for: .milliseconds(600)); begin() }
                })
            }
            .sheet(item: $startFailure) { failure in
                PhoneFailureSheet(failure: failure, retry: { startFailure = nil; begin() }, close: { startFailure = nil })
            }
    }

    /// Konzept Szene 05: after a call that hit the limit, #brain says so above the text field.
    private func ended() {
        if let state = shown?.state { model.phoneLimit = state.limitReached ? state.usage : nil }
        shown = nil
        Task { await loadAccount() }
    }

    /// An older server has no month state (404): then only the call itself can say.
    private func loadAccount() async {
        let status: PhoneAccount? = if let testStatus { testStatus } else { try? await app.client?.phoneAccount() }
        guard let status else { return }
        model.phoneAccount = status
        if let usage = status.usage { model.phoneLimit = usage.reached ? usage : nil }
    }

    private func begin() {
        if let testCall { call = testCall() }
        else if let client = app.client { call = PhoneCall(backend: client, audio: PhoneAudioEngine()) }
        shown = call
    }
}

extension PhoneCall: @retroactive Identifiable {}
extension PhoneFailure: @retroactive Identifiable { public var id: Self { self } }

/// Consent once per server: what goes where, what it costs, what was used this month.
struct PhoneConsentSheet: View {
    let usage: String?
    let accept: () -> Void
    let decline: () -> Void

    var body: some View {
        VStack(spacing: Space.m) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    Text("phone.consent.title").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    Text("phone.consent.message")
                    if let usage { Text("phone.consent.usage \(usage)").font(.subheadline.weight(.semibold)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, Space.l)
            }
            Button(action: accept) { Text("phone.consent.accept").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(.brand).accessibilityIdentifier("phone.consent.accept")
            Button(action: decline) { Text("voice.consent.decline").foregroundStyle(Color.primary).frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .padding(Space.l)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.canvas)
    }
}

/// Konzept Szene 06: why no call came about, as a sheet over #brain.
struct PhoneFailureSheet: View {
    let failure: PhoneFailure
    let retry: () -> Void
    let close: () -> Void

    private var content: (symbol: String, title: LocalizedStringKey, text: LocalizedStringKey) {
        switch failure {
        case .notAllowed: ("lock", "phone.start.notAllowed.title", "phone.failure.notAllowed")
        case .noRoute: ("phone.down.circle", "phone.start.noRoute.title", "phone.failure.noRoute")
        case .serverTooOld: ("arrow.down.circle", "phone.start.serverTooOld.title", "phone.failure.serverTooOld")
        case .microphone: ("mic.slash", "phone.start.microphone.title", "phone.failure.microphone")
        case .unreachable, .disconnected, .actionFailed: ("wifi.exclamationmark", "phone.start.unreachable.title", "phone.failure.unreachable")
        case .signedOut: ("person.crop.circle.badge.exclamationmark", "phone.start.signedOut.title", "phone.failure.signedOut")
        case .refused: ("exclamationmark.triangle", "phone.start.refused.title", "phone.failure.refused")
        case .streamBlocked: ("point.3.connected.trianglepath.dotted", "phone.start.streamBlocked.title", "phone.failure.streamBlocked")
        case .provider: ("cloud.bolt", "phone.start.provider.title", "phone.failure.provider")
        }
    }

    var body: some View {
        VStack(spacing: Space.m) {
            ScrollView {
                VStack(spacing: Space.m) {
                    Image(systemName: content.symbol).font(.system(size: 44)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                    Text(content.title).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(content.text).accessibilityIdentifier("phone.failure")
                    if let detail = failure.detail {
                        Text("phone.failure.detail \(detail)").font(.footnote).foregroundStyle(Color.textSecondary)
                            .textSelection(.enabled).accessibilityIdentifier("phone.failure.detail")
                    }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Space.l)
            }
            // Without the right or against an old server a retry cannot help.
            if failure != .notAllowed, failure != .serverTooOld, failure != .signedOut {
                Button(action: retry) { Text("phone.retry").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(.brand).accessibilityIdentifier("phone.retry")
            }
            // Signed out nothing can be written, so this sheet only closes.
            Button(action: close) { Text(failure == .signedOut ? "phone.done" : "phone.write").foregroundStyle(Color.primary).frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).tint(.brand).accessibilityIdentifier(failure == .signedOut ? "phone.done" : "phone.write")
        }
        .controlSize(.large)
        .padding(Space.l)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.canvas)
    }
}

private struct Breathing: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        if #available(iOS 18, *) { content.symbolEffect(.breathe.plain, isActive: active) } else { content }
    }
}

struct PhoneCallView: View {
    let call: PhoneCall
    var onStartFailure: (PhoneFailure) -> Void = { _ in }
    var onRetry: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var began = Date()
    @State private var typing = false
    @State private var typed = ""
    @FocusState private var fieldFocused: Bool

    private var state: PhoneCallState { call.state }
    private var ended: Bool { state.phase == .ended }

    var body: some View {
        VStack(spacing: Space.m) {
            header
            if !ended || state.limitReached { badge }
            if !ended { hints }
            ScrollView {
                VStack(spacing: Space.l) {
                    if ended { endSummary } else {
                        statusLine
                        Text("phone.hint.ask").font(.footnote).foregroundStyle(Color.textSecondary)
                            .multilineTextAlignment(.center).accessibilityIdentifier("phone.hint.ask")
                        if let answer = state.answer { answerCard(answer) }
                        // One thing at a time: the answer and the open entry never stand next to each other.
                        if let item = state.item {
                            if state.answer == nil {
                                card(item)
                            } else {
                                Button { call.closeAnswer() } label: { Text("phone.answer.back").foregroundStyle(Color.primary) }
                                    .buttonStyle(.bordered).controlSize(.large).tint(.chipPurple).accessibilityIdentifier("phone.answer.back")
                            }
                        } else if (call.info?.agenda?.open ?? 0) > 0, state.phase != .connecting, state.phase != .reconnecting {
                            Button { Task { await call.control(.next) } } label: {
                                Label { Text("phone.agenda.start").foregroundStyle(Color.primary) }
                                    icon: { Image(systemName: "arrowshape.turn.up.right").foregroundStyle(Color.chipPurple) }
                            }
                            .buttonStyle(.bordered).controlSize(.large).tint(.chipPurple).accessibilityIdentifier("phone.agenda.start")
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.s)
            }
            if ended {
                // A failed call can be tried again (not without the right, against an old server or without a sign-in).
                if let failure = call.failure, failure.canRetry {
                    Button(action: onRetry) { Text("phone.retry").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(.brand).accessibilityIdentifier("phone.retry")
                    Button { dismiss() } label: { Text("phone.write").foregroundStyle(Color.primary).frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).controlSize(.large).tint(.brand).accessibilityIdentifier("phone.write")
                } else if call.failure != nil, call.failure != .actionFailed, call.failure != .signedOut {
                    // Same way out as on the start sheet and in the PWA; „Fertig“ stays for a call that ended normally.
                    Button { dismiss() } label: { Text("phone.write").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(.brand).accessibilityIdentifier("phone.write")
                } else {
                    Button { dismiss() } label: { Text("phone.done").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(.brand)
                        .accessibilityIdentifier("phone.done")
                }
            } else {
                if typing { keyboardRow }
                bottomBar
            }
        }
        .padding(Space.l)
        .background(Color.canvas)
        .task {
            await call.start()
            if let failure = call.failure, failure.preventsStart { onStartFailure(failure) }
        }
        .onChange(of: state.phase) { old, _ in if old == .connecting { began = Date() } }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; Task { await call.end() } }
    }

    private var header: some View {
        HStack {
            Text("phone.title").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            if !ended, state.phase != .connecting {
                Text(began, style: .timer).monospacedDigit().foregroundStyle(Color.textSecondary)
            }
        }
    }

    // MARK: Plakette

    private var badge: some View {
        let reached = state.limitReached
        let warning = state.usage?.warning == true
        let label = state.usage?.label
        let text: String = if reached {
            [String(localized: "phone.badge.reached"), label].compactMap { $0 }.joined(separator: " · ")
        } else if state.phase == .connecting {
            String(localized: "phone.badge.connecting")
        } else {
            ["OpenAI", label].compactMap { $0 }.joined(separator: " · ")
        }
        // Konzept 3.10: orange from 80 %, error red only for "limit reached".
        let tint: Color? = reached ? .dueOverdue : warning ? .orange : nil
        return HStack(spacing: Space.s) {
            if state.phase == .connecting {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: reached ? "exclamationmark.octagon.fill" : warning ? "exclamationmark.triangle.fill" : "cloud")
                    .foregroundStyle(tint ?? Color.chipPurple)
            }
            Text(text).font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .background(tint?.opacity(0.14) ?? Color.canvasRaised, in: Capsule())
        .overlay(Capsule().stroke(Color.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(badgeSpoken(text))
        .accessibilityIdentifier("phone.badge")
    }

    /// Konzept 3.4/3.6: VoiceOver says the sentence, not the abbreviation.
    private func badgeSpoken(_ text: String) -> Text {
        guard let usage = state.usage, !state.limitReached, state.phase != .connecting else { return Text(text) }
        let used = Self.euro(usage.usedCents), limit = Self.euro(usage.limitCents)
        return usage.warning ? Text("phone.badge.a11y.warning \(used) \(limit) \(Self.euro(usage.remainingCents))")
            : Text("phone.badge.a11y.usage \(used) \(limit)")
    }

    @ViewBuilder private var hints: some View {
        if state.usage?.warning == true, !state.limitReached, let usage = state.usage {
            hint("exclamationmark.triangle.fill", "phone.hint.limit \(Self.euro(usage.remainingCents))", symbolColor: .orange)
        }
        if call.info?.kubusNotice == true, let notice = call.info?.kubusNoticeText {
            hint("lock.fill", "\(notice)")
        }
        if let skipped = call.info?.agenda?.localOnlySkipped, skipped > 0 {
            hint("lock.fill", "phone.hint.skipped \(skipped)")
        }
        if call.failure == .actionFailed { hint("wifi.exclamationmark", "phone.hint.actionFailed") }
    }

    private func hint(_ symbol: String, _ text: LocalizedStringKey, symbolColor: Color = .textSecondary) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(symbolColor) }
            .font(.footnote).foregroundStyle(Color.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func euro(_ cents: Int) -> String {
        (Double(cents) / 100).formatted(.currency(code: "EUR").locale(Locale(identifier: "de_DE")))
    }

    // MARK: Middle

    private var status: (symbol: String, key: LocalizedStringKey) {
        if state.muted { return ("mic.slash.fill", "phone.status.muted") }
        return switch state.phase {
        case .connecting: ("ellipsis", "phone.status.connecting")
        case .listening: ("waveform", "phone.status.listening")
        case .speaking: ("speaker.wave.2.fill", "phone.status.speaking")
        case .waiting: ("ellipsis", "phone.status.waiting")
        case .reconnecting: ("wifi.exclamationmark", "phone.status.reconnecting")
        case .ended: ("phone.down.fill", "phone.ended.title")
        }
    }

    private var statusLine: some View {
        VStack(spacing: Space.s) {
            Image(systemName: status.symbol)
                .font(.system(size: 44)).foregroundStyle(Color.chipPurple)
                // Scales only: effects that dim layers fall below 3:1 in dark mode.
                .modifier(Breathing(active: !state.muted && (state.phase == .listening || state.phase == .speaking)))
                .frame(height: 56)
                .accessibilityHidden(true)
            Text(status.key).font(.headline).multilineTextAlignment(.center)
                .accessibilityIdentifier("phone.status")
        }
    }

    private func answerCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let question = state.question, !question.isEmpty {
                Text("phone.asked \(question)").font(.footnote).foregroundStyle(Color.textSecondary).accessibilityIdentifier("phone.asked")
            }
            Text("phone.answer").font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary)
            Text(text).accessibilityIdentifier("phone.answer.text")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.m)
        .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: 16))
    }

    private func card(_ item: PhoneItem) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text([item.project, item.task].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Color.textSecondary)
            if item.total > 0 {
                Text(item.kind == "review" ? "phone.item.review \(item.position) \(item.total)" : "phone.item.question \(item.position) \(item.total)")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary)
            }
            if item.blocking {
                Label("phone.item.blocking", systemImage: "exclamationmark.octagon.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.dueOverdue)
            }
            Text(item.text).font(.body.weight(.semibold)).accessibilityIdentifier("phone.item.text")
            if state.itemSaved {
                Label("phone.saved", systemImage: "checkmark").foregroundStyle(Color.chipTeal)
                    .accessibilityIdentifier("phone.saved")
                Text(item.position < item.total ? "phone.saved.next" : "phone.saved.last")
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            } else if let proposal = state.proposal {
                Text(proposal).accessibilityIdentifier("phone.proposal")
                HStack {
                    Button { Task { await call.confirm() } } label: { Text("phone.yes").foregroundStyle(Color.onBrand) }
                        .buttonStyle(.borderedProminent).tint(.brand).accessibilityIdentifier("phone.yes")
                    Button { call.reject() } label: { Text("phone.no").foregroundStyle(Color.primary) }
                        .buttonStyle(.bordered).tint(.chipPurple).accessibilityIdentifier("phone.no")
                }
                .controlSize(.large)
            } else {
                ForEach(item.options) { option in optionButton(option, recommended: option.letter == item.recommended) }
            }
            ViewThatFits {
                HStack { controls }
                VStack(alignment: .leading) { controls }
            }
            .buttonStyle(.bordered)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.hairline))
    }

    @ViewBuilder private var controls: some View {
        control(.next, "phone.next", "forward.fill")
        control(.later, "phone.later", "clock")
        control(.explain, "phone.explain", "info.circle")
    }

    private func control(_ action: PhoneControl, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        Button { Task { await call.control(action) } } label: {
            Label { Text(title).foregroundStyle(Color.primary) } icon: { Image(systemName: symbol).foregroundStyle(Color.chipPurple) }
                .font(.footnote)
                .frame(minHeight: 32) // with the bordered padding at least 44 pt
        }
            .tint(.chipPurple)
            .accessibilityIdentifier("phone.control.\(action.rawValue)")
    }

    private func optionButton(_ option: PhoneOption, recommended: Bool) -> some View {
        Button { Task { await call.choose(option.letter) } } label: {
            HStack(alignment: .firstTextBaseline) {
                Text(option.letter).bold()
                VStack(alignment: .leading) {
                    Text(option.label).multilineTextAlignment(.leading)
                    if recommended, !option.label.localizedCaseInsensitiveContains("empfehlung") {
                        Text("phone.recommended").font(.caption).foregroundStyle(Color.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            // `.primary` alone would resolve to the tint (3.6:1 in dark mode).
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered).tint(.chipPurple).controlSize(.large)
        .accessibilityIdentifier("phone.option.\(option.letter)")
    }

    // MARK: End

    private var endSummary: some View {
        VStack(spacing: Space.m) {
            Image(systemName: call.failure == nil ? "phone.down.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 44)).foregroundStyle(call.failure == nil ? Color.chipPurple : .orange).accessibilityHidden(true)
            Text(call.failure.flatMap { Self.endTitle($0) } ?? "phone.ended.title").font(.headline)
            if let failure = call.failure, failure != .actionFailed {
                Text(Self.explanation(failure)).multilineTextAlignment(.center).accessibilityIdentifier("phone.failure")
                if let detail = failure.detail {
                    Text("phone.failure.detail \(detail)").font(.footnote).foregroundStyle(Color.textSecondary)
                        .textSelection(.enabled).accessibilityIdentifier("phone.failure.detail")
                }
            } else {
                if state.endReason == "grenze" { Text("phone.ended.limit").multilineTextAlignment(.center) }
                Text("phone.ended.counts \(state.savedCount) \(state.laterCount)").foregroundStyle(Color.textSecondary)
                if let summary = state.summary {
                    Text(summary).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Space.m)
                        .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityIdentifier("phone.summary")
                    Text("phone.ended.inBrain").font(.footnote).foregroundStyle(Color.textSecondary)
                }
            }
        }
        .padding(.top, Space.l)
    }

    /// A call that never began or broke off is not „Gespräch beendet“; the titles match the start sheet.
    private static func endTitle(_ failure: PhoneFailure) -> LocalizedStringKey? {
        switch failure {
        case .provider: "phone.start.provider.title"
        case .disconnected: "phone.start.disconnected.title"
        case .streamBlocked: "phone.start.streamBlocked.title"
        case .refused: "phone.start.refused.title"
        case .unreachable: "phone.start.unreachable.title"
        case .signedOut: "phone.start.signedOut.title"
        default: nil
        }
    }

    private static func explanation(_ failure: PhoneFailure) -> LocalizedStringKey {
        switch failure {
        case .notAllowed: "phone.failure.notAllowed"
        case .noRoute: "phone.failure.noRoute"
        case .serverTooOld: "phone.failure.serverTooOld"
        case .microphone: "phone.failure.microphone"
        case .unreachable: "phone.failure.unreachable"
        case .signedOut: "phone.failure.signedOut"
        case .refused: "phone.failure.refused"
        case .streamBlocked: "phone.failure.streamBlocked"
        case .provider: "phone.failure.provider"
        case .disconnected: "phone.failure.disconnected"
        case .actionFailed: "phone.hint.actionFailed"
        }
    }

    // MARK: Bottom

    private var keyboardRow: some View {
        HStack {
            TextField("phone.type.placeholder", text: $typed, axis: .vertical)
                .textFieldStyle(.roundedBorder).focused($fieldFocused)
                .accessibilityIdentifier("phone.type")
            Button("phone.type.send") {
                let text = typed
                typed = ""; typing = false
                Task { await call.answer(text) }
            }
            .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || state.item == nil)
        }
    }

    private var bottomBar: some View {
        let busy = state.phase == .connecting
        return HStack(alignment: .top, spacing: Space.l) {
            round("phone.mute", "mic.slash.fill", filled: state.muted, a11y: state.muted ? "phone.mute.off" : "phone.mute.on") {
                Task { await call.toggleMute() }
            }
            .disabled(busy)
            round("phone.keyboard", "keyboard", filled: typing, a11y: "phone.keyboard.a11y") {
                typing.toggle(); fieldFocused = typing
            }
            .disabled(busy || state.item == nil)
            round("phone.hangup", "phone.down.fill", filled: true, tint: .red, a11y: "phone.hangup.a11y") {
                Task { await call.end() }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func round(_ title: LocalizedStringKey, _ symbol: String, filled: Bool, tint: Color = .gray,
                       a11y: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        VStack(spacing: Space.s) {
            Button(action: action) {
                Image(systemName: symbol).font(.title2).frame(width: 64, height: 64)
                    .foregroundStyle(filled ? Color.white : Color.primary)
                    .background(filled ? tint : Color.gray.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(a11y))
            Text(title).font(.caption).accessibilityHidden(true)
        }
        .frame(minWidth: 72)
    }
}
#endif
