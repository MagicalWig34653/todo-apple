#if DEBUG && os(iOS)
import SwiftUI
import TodoCore

// MARK: Test double for screenshots and UI tests: `TODO_DEBUG_PHONE_PREVIEW=run|listening|answer|answerback|order|blocked|notfound|connecting|speaking|waiting|warning|limit|kubus|failure|notallowed|unreachable|refused|signedout|streamblocked`

private actor PreviewStream: PhoneStream {
    private var queue: [PhoneServerEvent]
    private var waiter: CheckedContinuation<PhoneServerEvent, any Error>?
    private var closed = false

    /// A channel that never comes up fails like the real one: the open succeeds, the first receive throws.
    private let refusal: PhoneStreamError?

    init(_ queue: [PhoneServerEvent], refusal: PhoneStreamError? = nil) { self.queue = queue; self.refusal = refusal }

    private func push(_ event: PhoneServerEvent) {
        if let waiter { self.waiter = nil; waiter.resume(returning: event) } else { queue.append(event) }
    }
    func send(_ message: PhoneClientMessage) async throws {
        if message == .end {
            push(.summary("Per Telefon geklärt: 1 Frage beantwortet (Entschlacken, Variante A). 2 Einträge bleiben offen."))
            push(.ended("person"))
        }
    }
    func receive() async throws -> PhoneServerEvent {
        if let refusal { throw refusal }
        if !queue.isEmpty { return queue.removeFirst() }
        if closed { throw CancellationError() }
        return try await withCheckedThrowingContinuation { waiter = $0 }
    }
    func close() async {
        closed = true
        waiter?.resume(throwing: CancellationError()); waiter = nil
    }
}

private struct PreviewBackend: PhoneBackend {
    let scene: String
    /// A conversation about one question only (card 18ADA170): the agenda has exactly one entry.
    var focused = false

    func startPhoneCall(focus: PhoneFocus?, callID _: UUID?) async throws -> PhoneStart {
        if scene == "connecting" { try await Task.sleep(for: .seconds(600)) }
        if scene == "failure" { throw APIError.notFound }
        if scene == "notallowed" { throw APIError.forbidden(reason: nil) }
        if scene == "unreachable" { throw APIError.transport("offline") }
        if scene == "refused" { throw APIError.server(status: 502, reason: nil) }
        if scene == "signedout" { throw APIError.unauthorized(reason: nil) }
        let json = scene == "kubus" ? #"{"localOnlySkipped":2,"open":3}"# : #"{"open":3}"#
        let agenda = try JSONDecoder().decode(PhoneStart.Agenda.self, from: Data(json.utf8))
        return PhoneStart(id: UUID(), streamPath: "/preview", agenda: agenda)
    }
    func openPhoneStream(_ path: String) async throws -> any PhoneStream {
        if scene == "provider" { return PreviewStream([.state("Z11"), .ended("fehler")]) }
        if scene == "streamblocked" { return PreviewStream([], refusal: .handshake(status: 521)) }
        let item = """
        {"type":"item","kind":"question","id":"\(UUID().uuidString)","project":"Todolino","task":"Server entschlacken",
         "text":"Sollen wir die alten Sync-Pfade jetzt entfernen?",
         "options":[{"key":"A","label":"Jetzt entfernen (Empfehlung)"},{"key":"B","label":"Erst nach dem nächsten TestFlight"},{"key":"C","label":"So lassen"}],"recommended":"A","blocking":true,"position":1,"total":\(focused ? 1 : 3)}
        """
        let used = scene == "warning" ? (410, true, "4,10 € von 5 €") : (120, false, "1,20 € von 5 €")
        var events: [PhoneServerEvent] = [.state(scene == "speaking" ? "Z3" : scene == "waiting" ? "Z4" : "Z2")]
        events.append(.usage(PhoneUsage(usedCents: used.0, limitCents: 500, warning: used.1, label: used.2)))
        // After connecting the call only listens; these scenes show it before any entry was asked for.
        let listening = ["listening", "answer", "order", "blocked", "notfound"].contains(scene)
        if !listening, let decoded = PhoneServerEvent.decode(Data(item.utf8)) { events.append(decoded) }
        if scene == "answer" {
            events.append(.answer("Zwei Karten laufen gerade: „Fußzeile prüfen“ und „Server entschlacken“. Auf dich wartet eine Frage.", question: "Wie steht es?"))
        }
        if scene == "answerback" {
            events.append(.answer("Die Karte „Server entschlacken“ läuft. Dort wartet die Frage zu den alten Sync-Pfaden auf dich.", question: "Wie steht es um „Server entschlacken“?"))
        }
        if scene == "order" {
            events.append(.answer("Verstanden, ich gebe das ans Brain.", question: "Leg eine Karte an: Fußzeile prüfen."))
        }
        if scene == "blocked" {
            events.append(.answer("Das mache ich nicht per Sprache. Du findest es in der Karte.", question: "Deploye den Server."))
        }
        if scene == "notfound" {
            events.append(.answer("Eine Karte „Gartenhaus“ finde ich nicht. Soll ich das ans Brain geben?", question: "Wie steht es um das Gartenhaus?"))
        }
        if scene == "limit" {
            events += [.usage(PhoneUsage(usedCents: 500, limitCents: 500, warning: true, reached: true, label: "5 € von 5 €")), .state("Z8"), .ended("grenze")]
        }
        return PreviewStream(events)
    }
    func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String {
        "Also \(option ?? text ?? ""), jetzt entfernen, richtig?"
    }
    func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws {}
    func endPhoneCall(_ id: UUID) async throws {}
    func reportPhoneTurn(call: UUID, timing: PhoneTurnTiming) async throws {}
}

@MainActor final class SilentAudio: PhoneAudio {
    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws {}
    func play(_ pcm: Data) {}
    func flush() {}
    func stop() {}
}

/// The real entry on the test double: `scene` is a call scene (see above) or `entry`, `entry-online`, `entry-notallowed`,
/// `entry-noroute`, `entry-limitreached`, `entry-question` (card 18ADA170); the last shows an open question with its button.
struct PhoneCallPreviewHost: View {
    let scene: String
    @State private var app = AppModel()
    @State private var model = BrainModel()
    @State private var account = UUID()

    private static func status(_ scene: String) -> PhoneAccount? {
        // This scene reaches the limit during the call; a fixed "not reached" would overwrite that.
        if scene == "limit" { return nil }
        let usage = #""usage":{"usedCents":120,"limitCents":500,"warning":false,"reached":false,"label":"1,20 € von 5 €"}"#
        let reached = #""usage":{"usedCents":500,"limitCents":500,"warning":true,"reached":true,"label":"5 € von 5 €"}"#
        let json = switch scene {
        case "limit-before": #"{"allowed":true,\#(reached),"limitManagedBy":"Kim"}"#
        case "entry-limitreached": #"{"allowed":true,"routeConfigured":true,"brainReachable":true,\#(reached),"limitManagedBy":"Kim"}"#
        case "entry-limitzero": #"{"allowed":true,"routeConfigured":true,"brainReachable":true,"usage":{"usedCents":0,"limitCents":0,"warning":false,"reached":true,"label":"0 € von 0 €"},"limitManagedBy":"Kim"}"#
        case "entry-notallowed": #"{"allowed":false,"routeConfigured":true,"brainReachable":true,"limitManagedBy":"Lino"}"#
        case "entry-noroute": #"{"allowed":true,"routeConfigured":false,"brainReachable":true,\#(usage),"limitManagedBy":"Lino"}"#
        case "entry-online": #"{"allowed":true,"routeConfigured":true,"brainReachable":true,\#(usage)}"#
        case "entry", "entry-question": #"{"allowed":true,"routeConfigured":true,"brainReachable":false,\#(usage)}"#
        default: #"{"allowed":true,\#(usage)}"#
        }
        return try? JSONDecoder().decode(PhoneAccount.self, from: Data(json.utf8))
    }

    var body: some View {
        content
            .modifier(PhoneEntryHost())
            .environment(app).environment(TaskMeta())
            .onAppear {
                app.phone.testAccount = account
                app.phone.testStatus = Self.status(scene)
                app.phone.testCall = { focus in
                    PhoneCall(backend: PreviewBackend(scene: scene.hasPrefix("entry") ? "run" : scene, focused: focus != nil), audio: SilentAudio(), focus: focus)
                }
                model.seedPreview([], outgoing: [])
            }
    }

    @ViewBuilder private var content: some View {
        if scene == "entry-question" {
            ScrollView {
                QuestionAnswerView(prompt: "Sollen wir die alten Sync-Pfade jetzt entfernen?", options: ["Jetzt entfernen", "Erst nach dem nächsten TestFlight"],
                                   asker: "Claude", blocking: true, askedAt: nil, taskTitle: "Server entschlacken", busy: false,
                                   talkFocus: .question(UUID())) { _ in }
                    .padding(Space.page)
            }
            .background(Color.canvas)
        } else if scene.hasPrefix("entry") {
            PhoneTabs()
        } else {
            NavigationStack {
                BrainContent(model: model)
                    .navigationTitle("view.brain")
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { PhoneEntryButton(look: .toolbar) } }
            }
        }
    }
}
#endif
