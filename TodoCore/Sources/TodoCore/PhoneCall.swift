import Foundation
import Observation

// MARK: Telefon T2, erster Ausbau: Fragen klären per Gespräch (Karte 48BD0E19)
//
// Server-Schnittstelle: Todolino-Server `docs/telefon-t2/FRAGEN-PER-GESPRAECH.md` (contracts/voice.yaml 1.6.0).
// Der Server führt das Gespräch: Reihenfolge, Zuordnen der Antwort, Wiederholen, Speichern nach dem Ja, Vermerk
// „per Telefon“, Zusammenfassung in #brain. Die App sortiert und deutet nichts selbst, sie zeigt und steuert.

public struct PhoneUsage: Codable, Equatable, Sendable {
    public let usedCents: Int
    public let limitCents: Int
    public let warning: Bool
    public let reached: Bool
    /// Server wording, e.g. „1,20 € von 5 €“.
    public let label: String?
    public var remainingCents: Int { max(0, limitCents - usedCents) }

    public init(usedCents: Int, limitCents: Int, warning: Bool = false, reached: Bool = false, label: String? = nil) {
        self.usedCents = usedCents; self.limitCents = limitCents; self.warning = warning; self.reached = reached; self.label = label
    }
}

/// `GET /v1/me/voice-conversation`: right, the month's usage and who raises the limit.
public struct PhoneAccount: Decodable, Equatable, Sendable {
    public let allowed: Bool
    public let usage: PhoneUsage?
    /// `nil`: the person manages the limit themselves.
    public let limitManagedBy: String?
    /// The server has the OpenAI key. `nil`: an older server that does not say (card 18ADA170).
    public let routeConfigured: Bool?
    /// A Mac runner with the capability `sprache` beat within 90 s. `nil`: an older server that does not say.
    public let brainReachable: Bool?

    public init(allowed: Bool, usage: PhoneUsage? = nil, limitManagedBy: String? = nil, routeConfigured: Bool? = nil, brainReachable: Bool? = nil) {
        self.allowed = allowed; self.usage = usage; self.limitManagedBy = limitManagedBy
        self.routeConfigured = routeConfigured; self.brainReachable = brainReachable
    }

    /// Order as the server checks a start: right, key, limit. What an older server does not say counts as fine.
    public var entryState: PhoneEntryState {
        if !allowed { return .notAllowed }
        if routeConfigured == false { return .noRoute }
        if usage?.reached == true { return .limitReached }
        return .ready
    }

    /// Only when the server says so: "Mac offline" must never be guessed.
    public var macOffline: Bool { brainReachable == false }
}

/// What the entry "Mit dem Brain sprechen" can do right now (card 18ADA170). The entry stays visible in every case.
public enum PhoneEntryState: Equatable, Sendable { case ready, notAllowed, noRoute, limitReached }

/// A conversation about exactly one question or review (button on a card); without it the whole agenda.
public struct PhoneFocus: Codable, Equatable, Sendable {
    public let kind: String
    public let id: UUID
    public init(kind: String, id: UUID) { self.kind = kind; self.id = id }
    public static func question(_ id: UUID) -> PhoneFocus { PhoneFocus(kind: "question", id: id) }

    private enum CodingKeys: String, CodingKey { case kind, id }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(id.uuidString.lowercased(), forKey: .id)
    }
}

public struct PhoneStart: Decodable, Equatable, Sendable {
    public struct Agenda: Decodable, Equatable, Sendable {
        /// Entries of local-only (Kubus) projects; the OpenAI route does not read them out.
        public let localOnlySkipped: Int?
        /// Entries waiting at the start; the button to walk through them only shows when there are some.
        public var open: Int?
    }
    public let id: UUID
    public let streamPath: String
    public let usage: PhoneUsage?
    public let kubusNotice: Bool?
    public let kubusNoticeText: String?
    public let agenda: Agenda?

    public init(id: UUID, streamPath: String, usage: PhoneUsage? = nil, kubusNotice: Bool? = nil,
                kubusNoticeText: String? = nil, agenda: Agenda? = nil) {
        self.id = id; self.streamPath = streamPath; self.usage = usage
        self.kubusNotice = kubusNotice; self.kubusNoticeText = kubusNoticeText; self.agenda = agenda
    }
}

public struct PhoneOption: Equatable, Sendable, Identifiable, Decodable {
    /// „A“, „B“, …
    public let letter: String
    public let label: String
    public var id: String { letter }
    private enum CodingKeys: String, CodingKey { case letter = "key", label }
}

/// The current question or review, as the server announces it.
public struct PhoneItem: Equatable, Sendable, Decodable {
    public let kind: String
    public let id: UUID
    public let project: String?
    public let task: String?
    public let text: String
    public let options: [PhoneOption]
    /// Letter of the recommended option.
    public let recommended: String?
    public let position: Int
    public let total: Int

    /// The entry blocks the work of an agent.
    public let blocking: Bool
}

public enum PhoneServerEvent: Equatable, Sendable {
    case state(String)
    case audio(Data)
    /// Barge-in: throw away what is still being played.
    case stop
    case item(PhoneItem)
    case proposed(String)
    case saved(id: UUID, answer: String?)
    case later(id: UUID)
    case usage(PhoneUsage)
    case summary(String)
    /// Text of the answer to a free question (concept Z5).
    case answer(String, question: String? = nil)
    case ended(String?)
    case error(String)

    /// `nil` for unknown or broken messages; a newer server must not end the call.
    public static func decode(_ data: Data) -> PhoneServerEvent? {
        struct Body: Decodable {
            let type: String
            let state, audio, confirm, answer, text, question, reason, code: String?
            let id: UUID?
        }
        let decoder = JSONDecoder()
        guard let body = try? decoder.decode(Body.self, from: data) else { return nil }
        switch body.type {
        case "state": return body.state.map(PhoneServerEvent.state)
        case "audio": return body.audio.flatMap { Data(base64Encoded: $0) }.map(PhoneServerEvent.audio)
        case "stop": return .stop
        case "item": return (try? decoder.decode(PhoneItem.self, from: data)).map(PhoneServerEvent.item)
        case "proposed": return body.confirm.map(PhoneServerEvent.proposed)
        case "saved": return body.id.map { .saved(id: $0, answer: body.answer) }
        case "later": return body.id.map { .later(id: $0) }
        case "usage": return (try? decoder.decode(PhoneUsage.self, from: data)).map(PhoneServerEvent.usage)
        case "summary": return body.text.map(PhoneServerEvent.summary)
        case "answer": return body.text.map { .answer($0, question: body.question) }
        case "ended": return .ended(body.reason)
        case "error": return .error(body.code ?? "")
        default: return nil
        }
    }
}

public enum PhoneControl: String, Sendable { case next, later, explain }

public enum PhoneClientMessage: Equatable, Sendable {
    /// PCM16, 24 kHz, mono.
    case audio(Data)
    case control(PhoneControl)
    case mute(Bool)
    case end

    public var json: Data {
        let object: [String: Any] = switch self {
        case let .audio(pcm): ["type": "audio", "audio": pcm.base64EncodedString()]
        case let .control(action): ["type": "control", "action": action.rawValue]
        case let .mute(on): ["type": "mute", "on": on]
        case .end: ["type": "end"]
        }
        // Only strings and booleans: serialisation cannot fail.
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }
}

public enum PhonePhase: Equatable, Sendable { case connecting, listening, speaking, waiting, reconnecting, ended }

/// What the call screen shows; changed only by server events.
public struct PhoneCallState: Equatable, Sendable {
    public var phase: PhonePhase = .connecting
    public var item: PhoneItem?
    /// Sentence the server wants confirmed. Nothing is saved while it stands.
    public var proposal: String?
    public var muted = false
    public var usage: PhoneUsage?
    public var summary: String?
    /// Last answer to a free question, until the next entry.
    public var answer: String?
    /// What was asked for that answer, as the server heard it.
    public var question: String?
    public var endReason: String?
    private var saved: Set<UUID> = []
    private var postponed: Set<UUID> = []
    public var savedCount: Int { saved.count }
    public var laterCount: Int { postponed.count }
    /// The monthly limit for OpenAI is used up.
    public var limitReached: Bool { usage?.reached == true || endReason == "grenze" }
    /// The current entry is already answered.
    public var itemSaved: Bool { item.map { saved.contains($0.id) } ?? false }

    public init() {}

    public mutating func apply(_ event: PhoneServerEvent) {
        switch event {
        case let .state(code):
            guard phase != .ended else { return }
            switch code {
            case "Z1": phase = .connecting
            case "Z2", "Z6", "Z9": phase = .listening
            case "Z3", "Z5": phase = .speaking
            case "Z4", "Z7": phase = .waiting
            case "Z10": phase = .reconnecting
            case "Z8", "Z11": phase = .ended
            default: break
            }
        case let .item(new):
            if new.id != item?.id { proposal = nil }
            item = new; answer = nil
        case let .proposed(sentence): proposal = sentence; answer = nil
        case let .saved(id, _):
            saved.insert(id); postponed.remove(id)
            if id == item?.id { proposal = nil }
        case let .later(id):
            postponed.insert(id)
            if id == item?.id { proposal = nil }
        case let .usage(value): usage = value
        case let .summary(text): summary = text
        case let .answer(text, asked): answer = text; question = asked
        case let .ended(reason): phase = .ended; endReason = reason
        case .audio, .stop, .error: break
        }
    }
}

public enum PhoneFailure: Error, Hashable, Sendable {
    /// No right „Sprache nutzen“.
    case notAllowed
    /// Monthly limit reached or no OpenAI route configured.
    case noRoute
    /// The server does not know the endpoint yet.
    case serverTooOld
    case microphone
    /// The network does not reach the server at all (offline, DNS, TLS, timeout).
    case unreachable
    /// The server answered 401: the sign-in is gone; the person signs in again (no retry helps).
    case signedOut
    /// The server answered the start with an error that is not a decision (5xx, a proxy page, an unreadable answer).
    /// `code` is the HTTP status when there is one. Karte AB95EE20: this used to read „Server nicht erreichbar“.
    case refused(code: Int?)
    /// The server is reachable and the call began, but the call channel (WebSocket) never came up: a proxy in front of the
    /// server refuses or drops the upgrade, or the server closes it at once. `code` is the handshake status when there is one.
    case streamBlocked(code: Int?)
    /// The server ended the call with `fehler`: it could not reach OpenAI or OpenAI refused (key, outbound network, model).
    case provider
    case disconnected
    /// An answer or command did not reach the server; the call goes on.
    case actionFailed

    /// No call came about; shown as a sheet over #brain instead of an end screen.
    /// A new call can help: not without the right, against an old server or without a sign-in.
    public var canRetry: Bool { self != .notAllowed && self != .serverTooOld && self != .signedOut && self != .actionFailed }
    public var preventsStart: Bool { self != .disconnected && self != .actionFailed }

    /// Short technical addition for the sheet (never text of a server answer).
    public var detail: String? {
        switch self {
        case let .refused(code): code.map { "Code \($0)" }
        case let .streamBlocked(code): code.map { "Stimme: Code \($0)" } ?? "Stimme: keine Antwort"
        default: nil
        }
    }
}

/// A handshake that the server or a proxy answered with an HTTP status (never 101).
public enum PhoneStreamError: Error, Equatable, Sendable {
    case handshake(status: Int)
}

public protocol PhoneStream: Sendable {
    func send(_ message: PhoneClientMessage) async throws
    func receive() async throws -> PhoneServerEvent
    func close() async
}

public protocol PhoneBackend: Sendable {
    /// `callID`: the answered server call this conversation belongs to (nil: button or callback from the recents).
    func startPhoneCall(focus: PhoneFocus?, callID: UUID?) async throws -> PhoneStart
    func openPhoneStream(_ path: String) async throws -> any PhoneStream
    func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String
    func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws
    func endPhoneCall(_ id: UUID) async throws
    /// Times of the turn just answered (`POST …/turns`, concept T2 4.3).
    func reportPhoneTurn(call: UUID, timing: PhoneTurnTiming) async throws
}

@MainActor public protocol PhoneAudio: AnyObject {
    /// Asks for the microphone and delivers PCM16 24 kHz mono chunks. Throws `PhoneFailure.microphone`.
    func start(onChunk: @escaping @Sendable (Data) -> Void) async throws
    func play(_ pcm: Data)
    func flush()
    func stop()
    /// From handing over a buffer to hearing it (speaker or Bluetooth).
    var outputLatency: Duration { get }
}

public extension PhoneAudio {
    var outputLatency: Duration { .zero }
}

/// Speech detection on the microphone stream, only to stop the brain's voice at once (barge-in, concept 1.4, card 484EFAA9).
/// It does not understand anything: the server's voice detection still decides what was said. The microphone already comes
/// through the system's echo cancellation, so the brain's own voice stays below the threshold.
public struct PhoneBargeIn: Sendable {
    /// RMS of a 20 ms window as a share of full scale; 0.03 is about -30 dBFS. An assumption until a real device is heard.
    /// The minimum follows concept 1.4 / A3: speech counts from about 0.3 s, a short „mhm“ does not stop the voice.
    /// It is 0.3 s of *speech*, not 0.3 s in a row: plosives and word borders cut real speech into pieces (a pause of up to
    /// `gapMs` inside one burst is bridged and not counted), and a detector that needs an unbroken run never hears „Stopp, warte mal“.
    public let threshold: Double
    private let minimumFrames: Int
    private let gapFrames: Int
    private var pending: [Int16] = []
    private var loud = 0
    private var quiet = 0
    private var armed = true
    /// 20 ms of PCM16 24 kHz.
    private static let frame = 480

    public init(threshold: Double = 0.03, minimumMs: Int = 300, gapMs: Int = 120) {
        self.threshold = threshold
        self.minimumFrames = max(1, minimumMs / 20)
        self.gapFrames = max(0, gapMs / 20)
    }

    /// Forgets a half heard burst (the brain is silent again).
    public mutating func reset() { pending.removeAll(keepingCapacity: true); loud = 0; quiet = 0; armed = true }

    /// `true` once per burst of speech: when it has lasted long enough. PCM16 little endian, 24 kHz, mono.
    public mutating func detect(_ pcm: Data) -> Bool {
        pcm.withUnsafeBytes { raw in
            for i in 0..<(raw.count / 2) { pending.append(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) }
        }
        var fired = false
        var consumed = 0
        while pending.count - consumed >= Self.frame {
            var sum = 0.0
            for sample in pending[consumed..<(consumed + Self.frame)] { sum += Double(sample) * Double(sample) }
            consumed += Self.frame
            if (sum / Double(Self.frame)).squareRoot() / 32_768 >= threshold {
                loud += 1; quiet = 0
                if armed, loud >= minimumFrames { fired = true; armed = false }
            } else {
                quiet += 1
                if quiet > gapFrames { loud = 0; armed = true }   // the burst is over, a longer pause
            }
        }
        pending.removeFirst(consumed)
        return fired
    }
}

/// One call from start to end.
@MainActor @Observable public final class PhoneCall {
    public private(set) var state = PhoneCallState()
    public private(set) var failure: PhoneFailure?
    public private(set) var info: PhoneStart?
    /// Called once when the conversation is over: hung up, ended by the server, or never started (card 6135A4BD).
    @ObservationIgnored public var onEnd: (@MainActor () -> Void)?

    private let backend: any PhoneBackend
    private let audio: any PhoneAudio
    private let retryDelay: Duration
    private var stream: (any PhoneStream)?
    private var receiver: Task<Void, Never>?
    private var sender: Task<Void, Never>?
    private var ending = false
    private var starting: Task<Void, Never>?

    private let focus: PhoneFocus?
    private let callID: UUID?
    private var detector: PhoneBargeIn
    private let bargeGuard: Duration
    /// After a local barge-in: the voice that is still on its way is thrown away until this moment or the server's `stop`.
    private var dropPlaybackUntil: ContinuousClock.Instant?
    /// When the voice handed to the speaker is played out (24 kHz PCM16 lasts `bytes / 48000` s). The server reports Z2 when the
    /// answer is generated, not when it has been heard, so „the brain is speaking“ is decided here, not by the phase alone.
    private var playbackEnd: ContinuousClock.Instant?
    private var meter = PhoneTurnMeter()

    /// `bargeGuard`: how long the phone drops the old voice when the server does not confirm the interruption with `stop`.
    public init(backend: any PhoneBackend, audio: any PhoneAudio, retryDelay: Duration = .seconds(2), focus: PhoneFocus? = nil, callID: UUID? = nil,
                bargeIn: PhoneBargeIn = PhoneBargeIn(), bargeGuard: Duration = .milliseconds(1_500)) {
        self.backend = backend; self.audio = audio; self.retryDelay = retryDelay; self.focus = focus; self.callID = callID
        self.detector = bargeIn; self.bargeGuard = bargeGuard
    }

    /// Safe to call again: an answered call starts the conversation itself, the screen then joins it (card 6135A4BD).
    public func start() async {
        let running = starting ?? Task { await run() }
        starting = running
        await running.value
    }

    private func run() async {
        // Microphone first: without it no call is opened (and nothing is billed).
        // The time of capture travels along: the sender may be behind.
        let (chunks, feed) = AsyncStream.makeStream(of: (Data, ContinuousClock.Instant).self, bufferingPolicy: .bufferingNewest(50))
        do { try await audio.start { feed.yield(($0, .now)) } }
        catch { return fail(.microphone) }
        // Hung up while the microphone came up: nothing starts, the microphone goes off again.
        guard !ending else { return audio.stop() }
        do {
            let info = try await backend.startPhoneCall(focus: focus, callID: callID)
            self.info = info
            state.usage = info.usage
            guard !ending else { try? await backend.endPhoneCall(info.id); return }
            stream = try await backend.openPhoneStream(info.streamPath)
        } catch {
            if let id = info?.id { try? await backend.endPhoneCall(id) }
            return fail(Self.failure(for: error))
        }
        sender = Task { [weak self] in
            for await (chunk, captured) in chunks {
                guard let self, !self.state.muted, self.state.phase != .reconnecting else { continue }
                self.meter.heard(chunk, end: captured)
                self.listenForBargeIn(chunk)
                // A broken socket is noticed by the receive loop.
                try? await self.stream?.send(.audio(chunk))
            }
        }
        receiver = Task { [weak self] in await self?.receive() }
    }

    private static func failure(for error: any Error) -> PhoneFailure {
        switch error as? APIError {
        case .forbidden: .notAllowed
        case .conflict: .noRoute
        case .notFound: .serverTooOld
        case let .server(status, _): .refused(code: status)
        case .unauthorized: .signedOut
        case .decoding, .invalidResponse, .invalidInput: .refused(code: nil)
        default: .unreachable
        }
    }

    private func fail(_ reason: PhoneFailure) {
        failure = reason
        state.phase = .ended
        audio.stop()
        notifyEnd()
    }

    private func notifyEnd() {
        let end = onEnd
        onEnd = nil
        end?()
    }

    private func receive() async {
        var attempts = 0
        // Set by the first event of the server: before it, a failure is „the channel never came up“, not „the call dropped“.
        var heard = false
        var lastStatus: Int?
        while !Task.isCancelled {
            do {
                guard let stream else { throw APIError.invalidResponse }
                let event = try await stream.receive()
                attempts = 0
                heard = true
                switch event {
                case let .audio(pcm): play(pcm)
                case .stop: dropPlaybackUntil = nil; playbackEnd = nil; audio.flush(); reportTurn()
                case .error: failure = .actionFailed
                case let .ended(reason) where reason == "fehler":
                    // Only the server knows why: it could not reach OpenAI. Without this the call just looked „beendet“.
                    state.apply(event)
                    if failure == nil { failure = .provider }
                default:
                    state.apply(event)
                    // A new answer begins: whatever the interruption dropped belongs to the old one.
                    if case let .state(code) = event, ["Z2", "Z3", "Z5", "Z6"].contains(code) { dropPlaybackUntil = nil }
                    // The answer is generated (Z2, Z9) or interrupted (Z6): all of its voice has arrived.
                    if case let .state(code) = event, ["Z2", "Z6", "Z9"].contains(code) { reportTurn() }
                }
                // Only `ended` stops listening: the final state (Z8, Z11) arrives before it, with the reason after.
                if case .ended = event { break }
            } catch {
                if Task.isCancelled || ending || state.phase == .ended { break }
                if case let PhoneStreamError.handshake(status) = error { lastStatus = status }
                // A refusal that will not change (session rejected, path unknown) is final at once; a transient one is retried.
                let final = !heard && [401, 403, 404].contains(lastStatus ?? 0)
                // Konzept Z10: try again for about 10 s, then end.
                audio.flush()
                dropPlaybackUntil = nil; playbackEnd = nil
                reportTurn()
                if heard { state.apply(.state("Z10")) }
                await stream?.close()
                stream = nil
                while stream == nil, !final, attempts < 5, !Task.isCancelled, !ending {
                    attempts += 1
                    try? await Task.sleep(for: retryDelay)
                    if let path = info?.streamPath { stream = try? await backend.openPhoneStream(path) }
                }
                if stream == nil {
                    failure = heard ? .disconnected : .streamBlocked(code: lastStatus)
                    break
                }
                if state.muted { try? await stream?.send(.mute(true)) }
            }
        }
        // The server or the network ended the call: release microphone and call.
        if !ending { await finish() }
    }

    private func play(_ pcm: Data) {
        if let until = dropPlaybackUntil {
            if ContinuousClock.now < until { return }
            // The server never confirmed the interruption: it was a false alarm and the answer goes on. The screen says so,
            // and speaking over it again stops it again.
            dropPlaybackUntil = nil
            if state.phase == .listening { state.apply(.state("Z3")) }
        }
        audio.play(pcm)
        let start = max(ContinuousClock.now, playbackEnd ?? .now)
        let duration = Duration.seconds(Double(pcm.count) / 48_000)
        meter.play(from: start + audio.outputLatency, duration: duration)
        playbackEnd = start + duration
    }

    /// Tells the server the times of the turn just answered. Nothing waits for it; a measurement that gets lost is lost.
    private func reportTurn() {
        guard let timing = meter.finish(), let id = info?.id else { return }
        let backend = backend
        Task { try? await backend.reportPhoneTurn(call: id, timing: timing) }
    }

    /// Something of the brain's voice is still to be heard.
    private var voiceAudible: Bool { playbackEnd.map { ContinuousClock.now < $0 } ?? false }

    /// The person speaks while the brain does: stop the voice here and now, the server's `stop` needs a round trip (Z6).
    /// The microphone goes on to the server, whose voice detection cancels the answer and tells so.
    private func listenForBargeIn(_ chunk: Data) {
        let generating = state.phase == .speaking
        guard generating || voiceAudible else { detector.reset(); return }
        guard detector.detect(chunk) else { return }
        detector.reset()
        audio.flush()
        playbackEnd = nil
        reportTurn()
        // Only while the server still sends the old answer is there something on its way to drop; after Z2 the next sound is a new answer.
        guard generating else { return }
        dropPlaybackUntil = .now + bargeGuard
        state.apply(.state("Z6"))
    }

    /// Back from a free answer to the entry underneath.
    public func closeAnswer() { state.answer = nil }

    public func control(_ action: PhoneControl) async {
        meter.forget()
        do { try await stream?.send(.control(action)) } catch { failure = .actionFailed }
    }

    public func toggleMute() async {
        state.muted.toggle()
        do { try await stream?.send(.mute(state.muted)) } catch { failure = .actionFailed }
    }

    /// Tapped option: the server remembers it and answers with the sentence to confirm.
    public func choose(_ option: String) async { await propose(option: option, text: nil) }

    /// Typed free text.
    public func answer(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { await propose(option: nil, text: trimmed) }
    }

    private func propose(option: String?, text: String?) async {
        guard let info, let item = state.item else { return }
        failure = nil
        meter.forget()
        do {
            let sentence = try await backend.proposePhoneAnswer(call: info.id, kind: item.kind, item: item.id, option: option, text: text)
            if state.item?.id == item.id { state.apply(.proposed(sentence)) }
        } catch { failure = .actionFailed }
    }

    /// „Ja“: only now the proposal is saved.
    public func confirm() async {
        guard let info, let item = state.item, state.proposal != nil else { return }
        failure = nil
        meter.forget()
        do {
            try await backend.confirmPhoneAnswer(call: info.id, kind: item.kind, item: item.id)
            state.apply(.saved(id: item.id, answer: nil))
        } catch { failure = .actionFailed }
    }

    /// „Nein“: the server saves nothing without a confirmation, so dropping it locally is enough.
    public func reject() { state.proposal = nil }

    public func end() async {
        guard !ending else { return }
        ending = true
        audio.stop()
        sender?.cancel()
        if let stream, state.endReason == nil, (try? await stream.send(.end)) != nil {
            // Give the server a moment for the summary; closing the socket ends the wait.
            let timeout = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { await stream.close() } }
            await receiver?.value
            timeout.cancel()
        }
        receiver?.cancel()
        await finish()
    }

    private func finish() async {
        reportTurn()
        ending = true
        audio.stop()
        sender?.cancel()
        state.phase = .ended
        state.proposal = nil
        notifyEnd()
        await stream?.close()
        stream = nil
        if let info { try? await backend.endPhoneCall(info.id) }
    }
}

// MARK: Server transport

extension APIClient: PhoneBackend {
    public func phoneAccount() async throws -> PhoneAccount {
        try await send("GET", "v1/me/voice-conversation")
    }

    public func startPhoneCall(focus: PhoneFocus? = nil, callID: UUID? = nil) async throws -> PhoneStart {
        // A server from before the field (voice.yaml < 1.9.0) ignores it.
        struct Body: Encodable { let client: String; let focus: PhoneFocus?; let callID: String? }
        #if os(macOS)
        let client = "mac_app"
        #else
        let client = "iphone"
        #endif
        return try await send("POST", "v1/voice/conversations", body: Body(client: client, focus: focus, callID: callID?.uuidString.lowercased()))
    }

    private func phonePath(_ call: UUID, _ kind: String, _ item: UUID, _ action: String) -> String {
        "v1/voice/conversations/\(call.uuidString.lowercased())/agenda/\(kind)/\(item.uuidString.lowercased())/\(action)"
    }

    public func proposePhoneAnswer(call: UUID, kind: String, item: UUID, option: String?, text: String?) async throws -> String {
        struct Body: Encodable { let option, text: String? }
        struct Reply: Decodable { let confirm: String }
        let reply: Reply = try await send("POST", phonePath(call, kind, item, "propose"), body: Body(option: option, text: text))
        return reply.confirm
    }

    public func confirmPhoneAnswer(call: UUID, kind: String, item: UUID) async throws {
        try await sendNoContent("POST", phonePath(call, kind, item, "confirm"))
    }

    public func endPhoneCall(_ id: UUID) async throws {
        try await sendNoContent("POST", "v1/voice/conversations/\(id.uuidString.lowercased())/end")
    }

    /// The server numbers the turns (it counts the pauses it detects) and does not send the number over the stream; the
    /// existing table has it. `from` keeps the table to the conversations of the last day.
    public func reportPhoneTurn(call: UUID, timing: PhoneTurnTiming) async throws {
        let from = ISO8601DateFormatter().string(from: Date(timeIntervalSinceNow: -86_400))
        let table = try await performWithStatus(makeRequest("GET", "v1/voice/metrics/turns.csv",
            query: [URLQueryItem(name: "from", value: from)], body: nil, auth: true)).0
        guard let nr = Self.openPhoneTurn(csv: String(decoding: table, as: UTF8.self), call: call) else { return }
        struct Body: Encodable { let nr, answerToneMs, gaps: Int }
        try await sendNoContent("POST", "v1/voice/conversations/\(call.uuidString.lowercased())/turns",
                                body: Body(nr: nr, answerToneMs: timing.firstToneMs, gaps: timing.gaps))
    }

    /// Number of the current turn: the last row of this conversation in `turns.csv`. `nil` when it already has times, or
    /// when its number occurs twice (the server counts from 1 again after a reconnect and could only fill the older row).
    static func openPhoneTurn(csv: String, call: UUID) -> Int? {
        let lines = csv.split(whereSeparator: \.isNewline).map { $0.split(separator: ",", omittingEmptySubsequences: false) }
        guard let header = lines.first, let id = header.firstIndex(of: "gespraech_id"), let nr = header.firstIndex(of: "nr"),
              let tone = header.firstIndex(of: "erster_ton_ms") else { return nil }
        let rows = lines.dropFirst().filter { $0.count == header.count && String($0[id]).lowercased() == call.uuidString.lowercased() }
        guard let last = rows.last, last[tone].isEmpty, rows.filter({ $0[nr] == last[nr] }).count == 1 else { return nil }
        return Int(last[nr])
    }

    /// WebSocket request on this server only: the session token never goes to another host.
    func phoneStreamRequest(_ path: String) throws -> URLRequest {
        guard path.hasPrefix("/"), !path.hasPrefix("//") else { throw APIError.invalidResponse }
        var request = try makeRequest("GET", String(path.dropFirst()), query: [], body: nil, auth: true)
        guard let url = request.url, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidResponse
        }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        request.url = components.url
        return request
    }

    public func openPhoneStream(_ path: String) async throws -> any PhoneStream {
        let task = session.webSocketTask(with: try phoneStreamRequest(path))
        task.maximumMessageSize = 4 << 20
        task.resume()
        return WebSocketPhoneStream(task: task)
    }
}

private struct WebSocketPhoneStream: PhoneStream, @unchecked Sendable {
    let task: URLSessionWebSocketTask

    func send(_ message: PhoneClientMessage) async throws {
        try await task.send(.string(String(decoding: message.json, as: UTF8.self)))
    }

    func receive() async throws -> PhoneServerEvent {
        while true {
            let message: URLSessionWebSocketTask.Message
            do { message = try await task.receive() } catch {
                // A refused upgrade carries the status of whoever answered (server or proxy); an established socket carries 101.
                if let status = (task.response as? HTTPURLResponse)?.statusCode, status >= 200 { throw PhoneStreamError.handshake(status: status) }
                throw error
            }
            let data: Data = switch message {
            case let .string(text): Data(text.utf8)
            case let .data(data): data
            @unknown default: Data()
            }
            if let event = PhoneServerEvent.decode(data) { return event }
        }
    }

    func close() async { task.cancel(with: .normalClosure, reason: nil) }
}
