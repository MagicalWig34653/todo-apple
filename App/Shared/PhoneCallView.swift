#if os(iOS)
import SwiftUI
import TodoCore

// MARK: Gesprächsbildschirm (Konzept 046BF783, Variante A: Plakette oben)

/// Button in the title bar of #brain: consent once, then the full screen call.
struct PhoneCallButton: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var call: PhoneCall?
    @State private var askConsent = false
    private let consent = UserDefaultsVoiceConsentStore()

    /// Own consent: unlike voice messages (processed on the Mac), a call goes to OpenAI.
    private var consentServer: String { "\(app.client?.baseURL.absoluteString ?? "")|gespraech" }

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard let user = app.user?.id else { return }
                        if consent.isGranted(account: user, server: consentServer) { begin() } else { askConsent = true }
                    } label: {
                        Label("phone.button", systemImage: "phone.fill").labelStyle(.titleAndIcon)
                    }
                    .tint(.brand)
                    .accessibilityLabel(Text("phone.button.a11y"))
                    .accessibilityIdentifier("brain.call")
                }
            }
            .alert("phone.consent.title", isPresented: $askConsent) {
                Button("phone.consent.accept") {
                    if let user = app.user?.id {
                        consent.save(VoiceConsentRecord(version: VoiceConsent.currentVersion, acceptedAt: Date()), account: user, server: consentServer)
                        begin()
                    }
                }
                Button("voice.consent.decline", role: .cancel) {}
            } message: { Text("phone.consent.message") }
            .fullScreenCover(item: $call) { PhoneCallView(call: $0) }
    }

    private func begin() {
        guard let client = app.client else { return }
        call = PhoneCall(backend: client, audio: PhoneAudioEngine())
    }
}

extension PhoneCall: @retroactive Identifiable {}

struct PhoneCallView: View {
    let call: PhoneCall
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
            if !ended { badge; hints }
            ScrollView {
                VStack(spacing: Space.l) {
                    if ended { endSummary } else { statusLine; if let item = state.item { card(item) } }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.s)
            }
            if ended {
                Button { dismiss() } label: { Text("phone.done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(.brand)
                    .accessibilityIdentifier("phone.done")
            } else {
                if typing { keyboardRow }
                bottomBar
            }
        }
        .padding(Space.l)
        .background(Color.canvas)
        .task { await call.start() }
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
        let warning = state.usage?.warning == true
        let text: String = if state.phase == .connecting {
            String(localized: "phone.badge.connecting")
        } else if let label = state.usage?.label {
            "OpenAI · \(label)"
        } else { "OpenAI" }
        return HStack(spacing: Space.s) {
            if state.phase == .connecting {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: warning ? "exclamationmark.triangle.fill" : "cloud")
                    .foregroundStyle(warning ? Color.orange : Color.chipPurple)
            }
            Text(text).font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .background(warning ? Color.orange.opacity(0.18) : Color.canvasRaised, in: Capsule())
        .overlay(Capsule().stroke(Color.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("phone.badge.a11y \(text)"))
        .accessibilityIdentifier("phone.badge")
    }

    @ViewBuilder private var hints: some View {
        if state.usage?.warning == true, let usage = state.usage {
            hint("exclamationmark.triangle.fill", "phone.hint.limit \(Self.euro(usage.remainingCents))")
        }
        if call.info?.kubusNotice == true, let notice = call.info?.kubusNoticeText {
            hint("lock.fill", "\(notice)")
        }
        if let skipped = call.info?.agenda?.localOnlySkipped, skipped > 0 {
            hint("lock.fill", "phone.hint.skipped \(skipped)")
        }
        if call.failure == .actionFailed { hint("wifi.exclamationmark", "phone.hint.actionFailed") }
    }

    private func hint(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(Color.textSecondary)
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
                .symbolEffect(.variableColor, isActive: !state.muted && (state.phase == .listening || state.phase == .speaking))
                .frame(height: 56)
                .accessibilityHidden(true)
            Text(status.key).font(.headline).multilineTextAlignment(.center)
                .accessibilityIdentifier("phone.status")
        }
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
            } else if let proposal = state.proposal {
                Text(proposal).accessibilityIdentifier("phone.proposal")
                HStack {
                    Button("phone.yes") { Task { await call.confirm() } }
                        .buttonStyle(.borderedProminent).tint(.brand).accessibilityIdentifier("phone.yes")
                    Button("phone.no") { call.reject() }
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
        Button { Task { await call.control(action) } } label: { Label(title, systemImage: symbol).font(.footnote) }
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
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered).tint(.chipPurple).controlSize(.large)
        .accessibilityIdentifier("phone.option.\(option.letter)")
    }

    // MARK: End

    private var endSummary: some View {
        VStack(spacing: Space.m) {
            Image(systemName: call.failure == nil ? "phone.down.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 44)).foregroundStyle(Color.chipPurple).accessibilityHidden(true)
            Text("phone.ended.title").font(.headline)
            if let failure = call.failure, failure != .actionFailed {
                Text(Self.explanation(failure)).multilineTextAlignment(.center).accessibilityIdentifier("phone.failure")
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

    private static func explanation(_ failure: PhoneFailure) -> LocalizedStringKey {
        switch failure {
        case .notAllowed: "phone.failure.notAllowed"
        case .noRoute: "phone.failure.noRoute"
        case .serverTooOld: "phone.failure.serverTooOld"
        case .microphone: "phone.failure.microphone"
        case .unreachable: "phone.failure.unreachable"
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
