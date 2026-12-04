#if DEBUG && os(iOS)
import SwiftUI
import TodoCore

// MARK: Test double for screenshots and UI tests: `TODO_DEBUG_PHONE_PREVIEW=run|connecting|warning|failure`

private actor PreviewStream: PhoneStream {
    private var queue: [PhoneServerEvent]
    private var waiter: CheckedContinuation<PhoneServerEvent, any Error>?
    private var closed = false

    init(_ queue: [PhoneServerEvent]) { self.queue = queue }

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

    func startPhoneCall() async throws -> PhoneStart {
        if scene == "connecting" { try await Task.sleep(for: .seconds(600)) }
        if scene == "failure" { throw APIError.notFound }
        return PhoneStart(id: UUID(), streamPath: "/preview")
    }
    func openPhoneStream(_ path: String) async throws -> any PhoneStream {
        let item = """
        {"type":"item","kind":"question","id":"\(UUID().uuidString)","project":"Todolino","task":"Server entschlacken",
         "text":"Sollen wir die alten Sync-Pfade jetzt entfernen?",
         "options":[{"key":"A","label":"Jetzt entfernen (Empfehlung)"},{"key":"B","label":"Erst nach dem nächsten TestFlight"},{"key":"C","label":"So lassen"}],"recommended":"A","blocking":true,"position":1,"total":3}
        """
        let used = scene == "warning" ? (410, true, "4,10 € von 5 €") : (120, false, "1,20 € von 5 €")
        var events: [PhoneServerEvent] = [.state("Z2")]
        events.append(.usage(PhoneUsage(usedCents: used.0, limitCents: 500, warning: used.1, label: used.2)))
        if let decoded = PhoneServerEvent.decode(Data(item.utf8)) { events.append(decoded) }
        return PreviewStream(events)
    }
    func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String {
        "Also \(option ?? text ?? ""), jetzt entfernen, richtig?"
    }
    func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws {}
    func endPhoneCall(_ id: UUID) async throws {}
}

@MainActor private final class SilentAudio: PhoneAudio {
    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws {}
    func play(_ pcm: Data) {}
    func flush() {}
    func stop() {}
}

struct PhoneCallPreviewHost: View {
    @State private var call: PhoneCall

    init(scene: String) { _call = State(initialValue: PhoneCall(backend: PreviewBackend(scene: scene), audio: SilentAudio())) }

    var body: some View {
        PhoneCallView(call: call)
            .preferredColorScheme(ProcessInfo.processInfo.environment["TODO_DEBUG_PHONE_DARK"] == "1" ? .dark : .light)
    }
}
#endif
