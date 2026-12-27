#if os(iOS)
import SwiftUI
import TodoCore

// MARK: Einstieg „Mit dem Brain sprechen“ (Karte 18ADA170)
//
// Ein Zustand für alle Stellen: Brain-Kopf, feste Leiste über den Tabs (iPhone), Seitenleiste (iPad) und jede offene
// Frage. Der Einstieg bleibt in jedem Zustand sichtbar; was fehlt (Freigabe, Monatsgrenze, Mac), steht darunter oder in
// der Erklärung hinter dem Tippen. Der Gesprächsbildschirm selbst ist `PhoneCallView` (Karte 484EFAA9).

@MainActor @Observable
final class PhoneEntry {
    var account: PhoneAccount?
    /// After a call that hit the limit (or when the month is already used up): #brain says so above the text field.
    var limit: PhoneUsage?
    var call: PhoneCall?
    var askConsent = false
    var explain: PhoneEntryState?
    var startFailure: PhoneFailure?

    /// Test double for screenshots and UI tests (debug host); `nil` uses the signed-in server.
    var testCall: ((PhoneFocus?) -> PhoneCall)?
    var testAccount: UUID?
    var testStatus: PhoneAccount?

    private var focus: PhoneFocus?
    private var consented = false
    /// The card of an answered call that waits for the consent question (card EE26B1A2).
    private var waitingCard: (() -> Void)?
    private var shown: PhoneCall?
    private let consent = UserDefaultsVoiceConsentStore()

    var state: PhoneEntryState { account?.entryState ?? .ready }
    var macOffline: Bool { account?.macOffline ?? false }

    /// The one short line under the button; `nil` when everything is fine.
    var note: LocalizedStringKey? {
        switch state {
        case .notAllowed: "phone.entry.note.notAllowed"
        case .noRoute: "phone.entry.note.noRoute"
        case .limitReached: "phone.entry.note.limitReached"
        case .ready: macOffline ? "phone.entry.note.macOffline" : nil
        }
    }

    /// Own consent: unlike voice messages (processed on the Mac), a call goes to OpenAI.
    private func consentServer(_ app: AppModel) -> String { "\(app.client?.baseURL.absoluteString ?? "")|gespraech2" }

    private func consentGiven(_ user: UUID, _ app: AppModel) -> Bool {
        #if DEBUG
        // UI tests: a given consent stays on the simulator; `TODO_DEBUG_PHONE_CONSENT=ask` shows the sheet again.
        if ProcessInfo.processInfo.environment["TODO_DEBUG_PHONE_CONSENT"] == "ask" { return false }
        #endif
        return consent.isGranted(account: user, server: consentServer(app))
    }

    func load(_ app: AppModel) async {
        var forced = testStatus
        #if DEBUG
        // Screenshots against a test server without a Mac runner: `TODO_DEBUG_PHONE_ACCOUNT=<server JSON>`.
        if let json = ProcessInfo.processInfo.environment["TODO_DEBUG_PHONE_ACCOUNT"] {
            forced = try? JSONDecoder().decode(PhoneAccount.self, from: Data(json.utf8))
        }
        #endif
        let status: PhoneAccount? = if let forced { forced } else { try? await app.client?.phoneAccount() }
        guard let status else { return }
        show(status)
    }

    /// Also used before the first screen, with the answer of the last run, so the note under the day meter does not pop in.
    func show(_ status: PhoneAccount?) {
        account = status
        if let usage = status?.usage { limit = usage.reached ? usage : nil }
    }

    /// The button was tapped; `focus` on a card: only that question.
    func open(_ app: AppModel, focus: PhoneFocus? = nil) {
        self.focus = focus
        Task { await load(app) }
        guard state == .ready else { explain = state; return }
        guard let user = testAccount ?? app.user?.id else { return }
        if consentGiven(user, app) { begin(app) } else { askConsent = true }
    }

    func accept(_ app: AppModel) {
        askConsent = false
        guard let user = testAccount ?? app.user?.id else { return }
        consent.save(VoiceConsentRecord(version: VoiceConsent.currentVersion, acceptedAt: Date()), account: user, server: consentServer(app))
        consented = true
    }

    /// Shows the card of a call without a conversation. While the consent is still being asked nothing has failed
    /// yet: the card then comes only if it is refused or the conversation cannot start (card EE26B1A2).
    func showWhenFailed(_ card: @escaping () -> Void) {
        if askConsent { waitingCard = card } else { card() }
    }

    /// The call starts after the consent sheet is gone; two presentations cannot overlap.
    func sheetClosed(_ app: AppModel) {
        let card = waitingCard
        waitingCard = nil
        guard consented else { card?(); return }
        consented = false
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            begin(app)
            guard let card else { return }
            if let phone = call {
                await phone.start()  // joins the start of the screen
                while phone.state.phase == .connecting { try? await Task.sleep(for: .milliseconds(100)) }
                guard phone.failure != nil else { return }
            }
            card()
        }
    }

    /// May a conversation start without another tap: the right is there, the limit not reached, the consent given.
    /// Otherwise `open` shows what the button would show (consent sheet or explanation). For an answered call (card 6135A4BD).
    func ready(_ app: AppModel) async -> Bool {
        await load(app)
        app.callLog.dismiss()  // a new call replaces the card of an earlier one
        if state == .ready, let user = testAccount ?? app.user?.id ?? app.cachedUser?.id, consentGiven(user, app) { return true }
        open(app)
        return false
    }

    /// `callID`: the answered server call (card 6B48648C); the button has none.
    func begin(_ app: AppModel, systemAudio: Bool = false, callID: UUID? = nil) {
        if let testCall { call = testCall(focus) }
        else if let client = app.client { call = PhoneCall(backend: client, audio: audio(systemAudio), focus: focus, callID: callID) }
        shown = call
    }

    private func audio(_ systemAudio: Bool) -> any PhoneAudio {
        #if DEBUG
        // UI tests against a real server: the simulator's audio unit times out and aborts the app.
        if ProcessInfo.processInfo.environment["TODO_DEBUG_PHONE_SILENT"] == "1" { return SilentAudio() }
        #endif
        return PhoneAudioEngine(systemManaged: systemAudio)
    }

    /// Konzept Szene 05: after a call that hit the limit, #brain says so above the text field.
    func ended(_ app: AppModel) {
        if let state = shown?.state { limit = state.limitReached ? state.usage : nil }
        shown = nil
        focus = nil
        Task { await load(app) }
    }
}

enum PhoneEntryLook { case bar, row, card, toolbar }

/// "Mit dem Brain sprechen" in four looks: `bar` (iPhone, fixed above the tabs), `row` (iPad sidebar), `card` (on an open
/// question, about exactly that one), `toolbar` (head of #brain, short title).
struct PhoneEntryButton: View {
    @Environment(AppModel.self) private var app
    let look: PhoneEntryLook
    var focus: PhoneFocus?

    private var entry: PhoneEntry { app.phone }
    private var blocked: Bool { entry.state != .ready }
    private var title: LocalizedStringKey { look == .card ? "phone.button.question" : "phone.button" }

    var body: some View {
        Group { content }
            // The state is read once per screen that offers the entry; a tap reads it again before deciding.
            .task { if entry.account == nil { await entry.load(app) } }
    }

    @Environment(\.pwaLook) private var pwa

    @ViewBuilder private var content: some View {
        if pwa, look == .card { pwaCard } else { standard }
    }

    /// The web app's card button: outlined, and absent while a conversation is not possible.
    @ViewBuilder private var pwaCard: some View {
        if entry.account != nil, !blocked {
            Button { entry.open(app, focus: focus) } label: {
                Label(title, systemImage: "phone")
                    .font(PWA.font(14, .medium, relativeTo: .subheadline)).foregroundStyle(Color.brandText)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.brandText.opacity(0.7), lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("phone.button.question.a11y"))
            .accessibilityIdentifier("phone.entry.question")
        } else {
            // Not an empty view: the `.task` above has to run so the state gets read.
            Color.clear.frame(height: 0).padding(.top, -12).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var standard: some View {
        switch look {
        case .toolbar:
            Button { entry.open(app) } label: {
                // Not a `Label`: the toolbar would drop its title (Konzept 3.1: symbol and text).
                HStack(spacing: Space.xs) {
                    Image(systemName: "phone.fill").foregroundStyle(Color.brandText)
                    // Brand red text on the glass capsule is 3.7:1 in dark mode.
                    // Short here: the long title pushed "Brain" and the call list out of the title bar.
                    Text("phone.button.short").foregroundStyle(Color.primary)
                }
            }
            .tint(.brandText)
            .accessibilityLabel(Text("phone.button.a11y"))
            .accessibilityIdentifier("brain.call")
        case .bar, .row, .card:
            VStack(alignment: .leading, spacing: Space.xs) {
                if look == .card { Divider() }
                Button { entry.open(app, focus: focus) } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "phone.fill").foregroundStyle(Color.brandText).accessibilityHidden(true)
                        Text(title).font(look == .card ? .subheadline.weight(.semibold) : .body.weight(.semibold)).foregroundStyle(look == .card ? Color.brandText : Color.primary)
                        if look != .card { Spacer(minLength: 0) }
                    }
                    .padding(.horizontal, Space.m)
                    .frame(maxWidth: look == .card ? nil : .infinity, minHeight: TapTarget.minimum, alignment: .leading)
                    // On a card the button must not look like an answer option: no fill, no frame, only a rule above it.
                    // On a card: an outlined button in the brand colour, unlike the filled answer options.
                    .background(Color.brand.opacity(look == .card ? 0 : 0.12), in: Capsule())
                    .overlay(Capsule().stroke(look == .card ? Color.brand : Color.brand.opacity(0.6), lineWidth: look == .card ? 1.5 : 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(look == .card ? "phone.button.question.a11y" : "phone.button.a11y"))
                .accessibilityIdentifier(look == .card ? "phone.entry.question" : "phone.entry")
                if look == .card ? blocked : entry.note != nil, let note = entry.note {
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        if blocked { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange).accessibilityHidden(true) }
                        Text(note)
                    }
                    .font(.caption).foregroundStyle(blocked ? Color.primary : Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.xs)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("phone.entry.note")
                }
            }
        }
    }
}

/// Consent, explanation, failure and the call itself, once at the root (replaces the former modifier on the #brain title bar).
struct PhoneEntryHost: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var entry = app.phone
        content
            // Own sheet, not a system alert: its grey text on glass stayed below 4.5:1.
            .sheet(isPresented: $entry.askConsent) {
                PhoneConsentSheet(usage: entry.account?.usage?.label, accept: { entry.accept(app) }, decline: { entry.askConsent = false })
            }
            .onChange(of: entry.askConsent) { _, open in if !open { entry.sheetClosed(app) } }
            .fullScreenCover(item: $entry.call, onDismiss: { entry.ended(app) }) { call in
                PhoneCallView(call: call, onStartFailure: { entry.startFailure = $0; entry.call = nil }, onRetry: {
                    // The cover has to be gone before the next one comes up (as after the consent sheet).
                    entry.call = nil
                    Task { try? await Task.sleep(for: .milliseconds(600)); entry.begin(app) }
                })
            }
            .sheet(item: $entry.startFailure) { failure in
                PhoneFailureSheet(failure: failure, retry: { entry.startFailure = nil; entry.begin(app) }, close: { entry.startFailure = nil })
            }
            .sheet(item: $entry.explain) { state in
                PhoneEntryExplanation(state: state, account: entry.account, write: { entry.explain = nil; app.selection = .brain }, close: { entry.explain = nil })
            }
    }
}

extension PhoneEntryState: @retroactive Identifiable { public var id: Self { self } }

/// Why a conversation cannot start now, in plain words, with the way out: write to the Brain.
struct PhoneEntryExplanation: View {
    let state: PhoneEntryState
    let account: PhoneAccount?
    let write: () -> Void
    let close: () -> Void

    private var content: (symbol: String, title: LocalizedStringKey, text: LocalizedStringKey) {
        let label = account?.usage?.label ?? ""
        switch state {
        case .notAllowed, .ready:
            if let who = account?.limitManagedBy { return ("lock", "phone.start.notAllowed.title", "phone.entry.notAllowed.by \(who)") }
            return ("lock", "phone.start.notAllowed.title", "phone.failure.notAllowed")
        case .noRoute:
            // Here the cause is known (no OpenAI access on the server); `phone.failure.noRoute` after a failed start has to name both.
            if let who = account?.limitManagedBy { return ("phone.down.circle", "phone.start.noRoute.title", "phone.entry.noRoute.by \(who)") }
            return ("phone.down.circle", "phone.start.noRoute.title", "phone.entry.noRoute")
        case .limitReached:
            if account?.usage?.limitCents == 0 {
                if let who = account?.limitManagedBy { return ("exclamationmark.octagon", "phone.limit.title", "phone.limit.text.zero.by \(who)") }
                return ("exclamationmark.octagon", "phone.limit.title", "phone.limit.text.zero")
            }
            if let who = account?.limitManagedBy { return ("exclamationmark.octagon", "phone.limit.title", "phone.limit.text.by \(label) \(who)") }
            return ("exclamationmark.octagon", "phone.limit.title", "phone.limit.text.self \(label)")
        }
    }

    var body: some View {
        VStack(spacing: Space.m) {
            ScrollView {
                VStack(spacing: Space.m) {
                    Image(systemName: content.symbol).font(.system(size: 44)).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                    Text(content.title).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(content.text).accessibilityIdentifier("phone.entry.explain")
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Space.l)
            }
            Button(action: write) { Text("phone.write").foregroundStyle(Color.onBrand).frame(maxWidth: .infinity) }
                .buttonStyle(.primaryKey).accessibilityIdentifier("phone.entry.write")
            Button(action: close) { Text("phone.entry.close").foregroundStyle(Color.primary).frame(maxWidth: .infinity) }
                .buttonStyle(.bordered).accessibilityIdentifier("phone.entry.close")
        }
        .controlSize(.large)
        .padding(Space.l)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.canvas)
    }
}
#endif
