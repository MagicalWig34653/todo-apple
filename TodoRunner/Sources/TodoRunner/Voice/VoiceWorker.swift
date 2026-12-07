import AVFoundation
import Foundation
import CryptoKit

public struct VoiceWorkerSettings: Sendable {
    /// What the last request for the server's voice brought; `voice-status` shows it (acceptance f-af159cb8 B4).
    public var speechStatusFile: URL?
    public static let speechStatusName = "voice-speech-last.json"
    /// Capability report to the server (it treats a device as reachable for 90 s).
    public var capabilityInterval: Duration = .seconds(30)
    /// Lease extension; the server lease is 60 s.
    public var leaseInterval: Duration = .seconds(30)
    /// Wait between claim attempts when there is nothing to do.
    public var pollInterval: Duration = .seconds(5)
    /// Scratch directory for incoming and generated audio. Emptied at start; per-job folders are removed after every job.
    public var workDirectory: URL
    /// Capabilities of other workers sharing the heartbeat (the server keeps only the last report).
    public var extraCapabilities: @Sendable () -> [String] = { [] }
    public var now: @Sendable () -> Date = { Date() }
    /// Log lines contain job ids and codes only, never audio, transcripts or reply texts.
    public var log: @Sendable (String) -> Void = { _ in }
    public init(workDirectory: URL) { self.workDirectory = workDirectory }
}

public enum VoiceJobOutcome: Equatable, Sendable {
    /// Result accepted by the server.
    case done
    /// The runner reported an error result (job is failed on the server).
    case reportedFailure(String)
    /// 409/410/404 or local lease expiry: nothing was or will be published for this claim.
    case leaseLost
    /// Server or network error before a result could be delivered; the lease runs out and the job can be claimed again.
    case undelivered
}

/// Processes voice jobs of the Brain channel (ADR 0030): claim, lease heartbeat, download, local STT, `/transcript` (server reply),
/// speech (the server's OpenAI voice where it allows it, otherwise local), upload.
/// Audio only goes to the user's server (the `VoiceServer`); speech recognition is local. Every file lives in a per-job folder that is
/// removed after success, failure and lease loss.
public actor VoiceWorker {
    private let server: any VoiceServer
    private let stt: any SpeechToText
    private let tts: any TextToSpeech
    private let settings: VoiceWorkerSettings
    private var processing = false

    public init(server: any VoiceServer, stt: any SpeechToText, tts: any TextToSpeech, settings: VoiceWorkerSettings) {
        self.server = server; self.stt = stt; self.tts = tts; self.settings = settings
    }

    /// "sprache" only when the speech model AND the German voice are available.
    public nonisolated func capabilities() -> [String] { stt.isReady && tts.isReady ? ["sprache"] : [] }

    /// Re-checks the voice (an external engine may have started or stopped).
    public func refreshReadiness() async { await tts.refreshReadiness() }

    /// Reports capabilities once, after re-checking the voice. Returns the effective ones, nil if the server was not reachable.
    @discardableResult
    public func reportCapabilities() async -> [String]? {
        await refreshReadiness()
        do { return try await server.heartbeat(capabilities: capabilities() + settings.extraCapabilities()) }
        catch { settings.log("Sprach-Heartbeat fehlgeschlagen: \(Self.describe(error))"); return nil }
    }

    /// Removes leftovers of an earlier crash.
    public func sweepWorkDirectory() {
        let root = settings.workDirectory
        for item in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: item)
        }
    }

    /// Reports capabilities periodically and works jobs until cancelled.
    public func runLoop() async {
        sweepWorkDirectory()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [self] in
                while !Task.isCancelled {
                    await reportCapabilities()
                    try? await Task.sleep(for: settings.capabilityInterval)
                }
            }
            group.addTask { [self] in
                while !Task.isCancelled {
                    if await pollOnce() == nil { try? await Task.sleep(for: settings.pollInterval) }
                }
            }
        }
    }

    /// Claims and works at most one job. Returns nil if nothing was claimed (no capability, nothing queued, server unreachable).
    @discardableResult
    public func pollOnce() async -> VoiceJobOutcome? {
        guard !processing, !capabilities().isEmpty else { return nil }
        let job: VoiceJob?
        do { job = try await server.claimNext() }
        catch RunnerServerError.conflict, RunnerServerError.gone {
            return nil  // another runner (or a running job of this account) won
        } catch {
            settings.log("Sprachauftrag holen fehlgeschlagen: \(Self.describe(error))")
            return nil
        }
        guard let job else { return nil }
        processing = true
        defer { processing = false }
        settings.log("Sprachauftrag \(job.id.uuidString.prefix(8).lowercased()) übernommen (Generation \(job.generation))")
        let outcome = await process(job)
        settings.log("Sprachauftrag \(job.id.uuidString.prefix(8).lowercased()) beendet: \(outcome)")
        return outcome
    }

    // MARK: Job

    private func process(_ job: VoiceJob) async -> VoiceJobOutcome {
        let directory = settings.workDirectory.appendingPathComponent(job.id.uuidString.lowercased() + "-\(job.generation)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch { return .undelivered }
        let leaseDeadline = job.leaseUntil ?? settings.now().addingTimeInterval(60)

        return await withTaskGroup(of: VoiceJobOutcome?.self) { group in
            group.addTask { [self] in await work(job, in: directory) }
            group.addTask { [self] in await keepLease(job, deadline: leaseDeadline) }
            var outcome: VoiceJobOutcome = .undelivered
            while let next = await group.next() {
                if let next { outcome = next; group.cancelAll(); break }
            }
            // The cancelled sibling must finish before the folder goes away (it may still hold a file open).
            for await _ in group {}
            return outcome
        }
    }

    /// Returns `.leaseLost` once the server fences us (or the local lease ran out); nil when cancelled.
    private func keepLease(_ job: VoiceJob, deadline initial: Date) async -> VoiceJobOutcome? {
        var deadline = initial
        while !Task.isCancelled {
            try? await Task.sleep(for: settings.leaseInterval)
            if Task.isCancelled { return nil }
            do {
                let renewed = try await server.heartbeat(jobID: job.id, generation: job.generation)
                if let until = renewed.leaseUntil { deadline = until }
            } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
                return .leaseLost
            } catch {
                if settings.now() >= deadline { return .leaseLost }
            }
        }
        return nil
    }

    /// The OpenAI voice from the user's server, written to `file` as M4A. Any failure (limit, key, OpenAI away, older
    /// server, network) is no job failure: the local voice speaks instead. A lost lease shows up at the upload.
    private func serverSpeech(_ job: VoiceJob, to file: URL) async -> Bool {
        let wav = file.deletingLastPathComponent().appendingPathComponent("server.wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        do {
            try await server.speech(jobID: job.id, generation: job.generation).write(to: wav, options: [.atomic, .completeFileProtection])
            let input = try AVAudioFile(forReading: wav)
            guard input.length > 0, Double(input.length) / input.fileFormat.sampleRate <= VoiceLimits.maxSeconds else {
                throw VoiceEngineError.synthesisFailed("length")
            }
            try HTTPTextToSpeech.encodeM4A(from: input, to: file)
            let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
            guard size <= VoiceLimits.maxBytes else { throw VoiceEngineError.replyTooLong }
            settings.log("Sprachausgabe: OpenAI über den Server")
            remember(SpeechStatus.ok)
            return true
        } catch {
            try? FileManager.default.removeItem(at: file)
            if !Task.isCancelled {
                let reason = switch error as? RunnerServerError {
                case .http(_, let code) where !code.isEmpty: code
                case .transport: "transport"
                case let other?: String(describing: other)
                case nil: "Audio unbrauchbar"
                }
                settings.log("Sprachausgabe: lokale Stimme (Server: \(reason))")
                remember(reason)
            }
            return false
        }
    }

    /// Code and time only, never content.
    private func remember(_ result: String) {
        guard let file = settings.speechStatusFile else { return }
        try? JSONEncoder().encode(SpeechStatus(result: result, date: settings.now())).write(to: file, options: .atomic)
    }

    private func work(_ job: VoiceJob, in directory: URL) async -> VoiceJobOutcome? {
        func fail(_ code: String) async -> VoiceJobOutcome? {
            if Task.isCancelled { return nil }
            do {
                try await server.result(jobID: job.id, generation: job.generation, transcript: nil, replyText: nil, errorCode: code)
                return .reportedFailure(code)
            } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound { return .leaseLost }
            catch { return .undelivered }
        }

        // Durations per step (review f-034eb903 B7, Lino's target 2-3 s); logged as numbers only.
        let clock = ContinuousClock()
        let started = clock.now
        var mark = started
        var times: [(String, Duration)] = []
        func lap(_ name: String) { let now = clock.now; times.append((name, now - mark)); mark = now }

        // 1. Recording (the checksum from the claim is verified again here).
        guard let info = job.audio else { return await fail("audio_missing") }
        let audio: Data
        do { audio = try await server.downloadAudio(jobID: job.id, generation: job.generation) }
        catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound { return .leaseLost }
        catch { return .undelivered }
        guard audio.count == info.size, Self.sha256(audio) == info.checksum.lowercased() else { return await fail("audio_corrupt") }
        let input = directory.appendingPathComponent(info.mediaType == "audio/wav" ? "in.wav" : "in.m4a")
        do { try audio.write(to: input, options: [.atomic, .completeFileProtection]) } catch { return await fail("audio_unwritable") }
        if Task.isCancelled { return nil }
        lap("Laden")

        // 2. Local transcription.
        let transcript: String
        do { transcript = String(try await stt.transcribe(audioFile: input).prefix(VoiceLimits.maxTextCharacters)) }
        catch { settings.log("Transkription fehlgeschlagen (\(type(of: error)))"); return await fail("transcription_failed") }
        try? FileManager.default.removeItem(at: input)  // the recording is no longer needed locally
        if Task.isCancelled { return nil }
        lap("Erkennung")

        // 3. Reply text: the server answers (status, refused for class C, forwarded to the Brain). The runner only speaks it.
        let reply: String
        let cloudAllowed: Bool
        // Nothing recognised (silence): the server would refuse an empty transcript.
        if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return await fail("transcription_failed") }
        do {
            let brain = try await server.transcript(jobID: job.id, generation: job.generation, transcript: transcript)
            reply = String(brain.replyText.prefix(VoiceLimits.maxTextCharacters))
            cloudAllowed = brain.cloudVoice == true  // an older server without the field: local voice only
        } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
            return .leaseLost
        } catch { settings.log("Antworttext fehlgeschlagen: \(Self.describe(error))"); return await fail("reply_failed") }
        if Task.isCancelled { return nil }
        lap("Antwort")

        // 4. Reply audio; without it the text-only reply is still delivered. A long answer is spoken shortened with a hint
        // to the channel; if the voice still runs over the limit, a short hint is spoken instead.
        let replyFile = directory.appendingPathComponent("reply.m4a")
        do {
            var spoken = false
            if cloudAllowed { spoken = await serverSpeech(job, to: replyFile) }
            if Task.isCancelled { return nil }
            if !spoken {
                do {
                    try await tts.synthesize(Self.spokenText(reply), to: replyFile)
                } catch VoiceEngineError.replyTooLong where !Task.isCancelled {
                    try? FileManager.default.removeItem(at: replyFile)
                    settings.log("Antwort zu lang zum Vorlesen, kurzer Hinweis auf den Kanal")
                    try await tts.synthesize(Self.tooLongHint, to: replyFile)
                }
            }
            let data = try Data(contentsOf: replyFile)
            if data.count > VoiceLimits.maxBytes { throw VoiceEngineError.replyTooLong }
            if Task.isCancelled { return nil }
            lap("Sprachausgabe")
            try await server.uploadReplyAudio(jobID: job.id, generation: job.generation, audio: data, mediaType: "audio/mp4")
            lap("Hochladen")
        } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
            return .leaseLost
        } catch {
            settings.log("Antwortaudio nicht geliefert (\(type(of: error))), nur Text")
        }
        if Task.isCancelled { return nil }

        // 5. Result.
        do {
            try await server.result(jobID: job.id, generation: job.generation, transcript: transcript, replyText: reply, errorCode: nil)
            lap("Ergebnis")
            let parts = times.map { "\($0.0) \(Self.seconds($0.1))" } + ["gesamt \(Self.seconds(clock.now - started))"]
            settings.log("Zeiten \(job.id.uuidString.lowercased()): " + parts.joined(separator: ", "))
            return .done
        } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
            return .leaseLost
        } catch {
            settings.log("Ergebnis nicht zugestellt: \(Self.describe(error))")
            return .undelivered
        }
    }

    // MARK: Spoken text (review f-034eb903 B2)

    /// Longest text the worker speaks. The German system voice speaks 13-15.5 characters per second (measured: 1490 characters
    /// with numbers took 112 s), so 1200 stays near 90 s, inside the server's 120 s audio limit. The channel always gets the
    /// full reply text (up to 4000 characters).
    public static let maxSpokenCharacters = 1200
    public static let restInChannelHint = "Den Rest findest du im Kanal."
    /// Spoken when even the shortened answer does not fit (a slower voice): the person still hears where the answer is.
    public static let tooLongHint = "Die Antwort ist zu lang zum Vorlesen. Du findest sie im Kanal."

    /// The reply itself when it fits; otherwise its beginning up to the last sentence or line end, plus the hint.
    public static func spokenText(_ reply: String) -> String {
        guard reply.count > maxSpokenCharacters else { return reply }
        let room = maxSpokenCharacters - restInChannelHint.count - 1
        let head = String(reply.prefix(room))
        var cut = head
        if let end = head.lastIndex(where: { ".!?…\n".contains($0) }), head.distance(from: head.startIndex, to: end) >= room / 2 {
            cut = String(head[...end])
        } else if let space = head.lastIndex(of: " ") {
            cut = String(head[..<space])
        }
        return cut.trimmingCharacters(in: .whitespacesAndNewlines) + " " + restInChannelHint
    }

    private static func seconds(_ duration: Duration) -> String {
        let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        return String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",") + " s"
    }

    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private static func describe(_ error: Error) -> String {
        if let error = error as? RunnerServerError { return String(describing: error) }
        return String(describing: type(of: error))
    }
}

/// Result of the last request for the server's voice (`voice-speech-last.json` in the state folder).
struct SpeechStatus: Codable {
    static let ok = "ok"
    var result: String
    var date: Date

    /// The line of `voice-status`.
    static func line(in directory: URL) -> String {
        let head = "OpenAI-Stimme (vom Todolino-Server): "
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(VoiceWorkerSettings.speechStatusName)),
              let last = try? JSONDecoder().decode(SpeechStatus.self, from: data) else {
            return head + "noch nicht abgerufen; ohne Schlüssel auf dem Server spricht die lokale Stimme"
        }
        let meaning = switch last.result {
        case ok: "bereit"
        case "speech_not_configured": "aus, kein Schlüssel auf dem Server"
        case "speech_limit_reached": "Monatsgrenze erreicht"
        case "speech_key_invalid": "Schlüssel abgelehnt (auf dem Server prüfen)"
        case "speech_unreachable": "OpenAI nicht erreichbar"
        case "notFound": "der Server kennt die Stimme noch nicht (Update nötig)"
        case "transport": "Server nicht erreichbar"
        default: "Fehler \(last.result)"
        }
        let when = last.date.formatted(Date.FormatStyle(locale: Locale(identifier: "de_DE")).day().month(.twoDigits).hour().minute())
        return head + "\(meaning) (zuletzt \(when))" + (last.result == ok ? "" : "; es sprach die lokale Stimme")
    }
}
