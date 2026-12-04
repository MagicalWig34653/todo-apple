import Foundation

public struct VoiceEngines: Sendable {
    public var stt: any SpeechToText
    public var tts: any TextToSpeech
    public init(stt: any SpeechToText, tts: any TextToSpeech) { self.stt = stt; self.tts = tts }

    /// Builds the engines of a configuration: primary STT (WhisperKit via `whisperKit`, or the loopback HTTP engine), optional
    /// whisper.cpp fallback; local voice = system voice, optionally behind an external voice on this Mac; optionally the capped
    /// OpenAI voice in front (only with a stored key).
    public static func make(config: VoiceConfig, directory: URL, secrets: any SecretStore,
                            localVoice: any TextToSpeech = AVSpeechTextToSpeech(), session: URLSession = .shared,
                            whisperKit: (URL) -> any SpeechToText) throws -> VoiceEngines {
        let fallback = config.whisperCpp.map {
            WhisperCppSpeechToText(binary: URL(fileURLWithPath: $0.binary), model: URL(fileURLWithPath: $0.model))
        }
        let primary: (any SpeechToText)?
        switch config.engine {
        case .whisperKit:
            primary = config.modelFolder.map { whisperKit(URL(fileURLWithPath: $0)) }
        case .http:
            guard let endpoint = config.endpoint, let key = try secrets.read(account: VoiceConfig.apiKeyAccount) else {
                throw VoiceEngineError.engineUnavailable
            }
            primary = try HTTPSpeechToText(endpoint: endpoint, apiKey: key, model: config.model, session: session)
        }
        let stt: any SpeechToText
        switch (primary, fallback) {
        case let (primary?, fallback?): stt = FallbackSpeechToText(primary: primary, fallback: fallback)
        case let (primary?, nil): stt = primary
        case let (nil, fallback?): stt = fallback
        case (nil, nil): throw VoiceEngineError.engineUnavailable
        }
        var local = localVoice
        if let external = config.externalTTS, let key = try secrets.read(account: ExternalTTSConfig.apiKeyAccount), !key.isEmpty {
            local = FallbackTextToSpeech(primary: try HTTPTextToSpeech(config: external, apiKey: key, session: session), fallback: localVoice)
        }
        var tts = local
        if let cloud = config.cloudTTS, let key = try secrets.read(account: CloudTTSConfig.apiKeyAccount), !key.isEmpty {
            tts = CappedCloudTextToSpeech(cloud: OpenAITextToSpeech(config: cloud, apiKey: key, session: session), local: local,
                                          ledger: VoiceUsageLedger(directory: directory), config: cloud)
        }
        return VoiceEngines(stt: stt, tts: tts)
    }
}

extension RunnerCLI {
    /// nil when no voice configuration exists or the build has no engines.
    func makeVoiceWorker(config: RunnerConfig) throws -> VoiceWorker? {
        guard VoiceConfig.exists(in: context.directory), let factory = context.makeVoiceEngines else { return nil }
        let voiceConfig = try VoiceConfig.load(from: context.directory)
        let engines = try factory(voiceConfig, context.directory, context.secrets)
        let log = RunnerLogFile(directory: context.directory, redactor: Redactor(secrets: [config.token]))
        var settings = VoiceWorkerSettings(workDirectory: context.directory.appendingPathComponent("voice-work", isDirectory: true))
        settings.log = { log.append($0) }
        if let seconds = context.environment["TODO_RUNNER_VOICE_POLL"].flatMap(Double.init) { settings.pollInterval = .seconds(seconds) }
        let server = URLSessionVoiceServer(baseURL: config.baseURL, token: config.token)
        return VoiceWorker(server: server, stt: engines.stt, tts: Self.logging(engines.tts, settings.log), settings: settings)
    }

    /// Hands the runner log to the voices that say which voice spoke.
    static func logging(_ tts: any TextToSpeech, _ log: @escaping @Sendable (String) -> Void) -> any TextToSpeech {
        if var capped = tts as? CappedCloudTextToSpeech { capped.log = log; capped.local = logging(capped.local, log); return capped }
        if var external = tts as? FallbackTextToSpeech { external.log = log; return external }
        return tts
    }

    func voiceSetup(_ args: [String]) async throws -> Int32 {
        try FileManager.default.createDirectory(at: context.directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let index = args.firstIndex(of: "--cloud-tts") { return try cloudTTSSetup(Array(args[(index + 1)...])) }
        if let index = args.firstIndex(of: "--http-tts") { return try externalTTSSetup(Array(args[(index + 1)...])) }
        if let index = args.firstIndex(of: "--whisper-cpp") {
            guard args.indices.contains(index + 2) else { throw RunnerError.invalidConfiguration }
            guard var config = try? VoiceConfig.load(from: context.directory) else {
                context.err("Zuerst `todo-runner voice-setup` (WhisperKit) oder `--http` ausführen."); return 1
            }
            let fallback = WhisperCppConfig(binary: args[index + 1], model: args[index + 2])
            let engine = WhisperCppSpeechToText(binary: URL(fileURLWithPath: fallback.binary), model: URL(fileURLWithPath: fallback.model))
            guard engine.isReady else { context.err("whisper-cli nicht ausführbar oder Modell fehlt."); return 1 }
            config.whisperCpp = fallback
            try config.save(to: context.directory)
            context.out("Rückfall whisper.cpp gespeichert (lokal, ohne Netz). Laufenden Runner neu starten.")
            return 0
        }
        if let index = args.firstIndex(of: "--http") {
            guard args.indices.contains(index + 1), let url = URL(string: args[index + 1]) else { throw RunnerError.invalidConfiguration }
            do { try LoopbackGuard.validate(url) } catch {
                context.err("Abgelehnt: Die Engine muss auf diesem Mac (127.0.0.1, ::1 oder localhost) lauschen. Audio verlässt den Mac nur zu deinem Todolino-Server.")
                return 1
            }
            guard let key = context.environment["TODO_RUNNER_VOICE_KEY"], !key.isEmpty else {
                context.err("TODO_RUNNER_VOICE_KEY (API-Key der Engine) fehlt. Die Engine soll nur mit Schlüssel und nur auf Loopback erreichbar sein.")
                return 1
            }
            try context.secrets.write(key, account: VoiceConfig.apiKeyAccount)
            var model = HTTPSpeechToText.defaultModel
            if let m = args.firstIndex(of: "--model"), args.indices.contains(m + 1) { model = args[m + 1] }
            try VoiceConfig(engine: .http, model: model, endpoint: url).save(to: context.directory)
            context.out("Externe Engine \(url.absoluteString) gespeichert (Modell \(model), Schlüssel im Schlüsselbund). Laufenden Runner neu starten.")
            return 0
        }
        var model = VoiceConfig.defaultModel
        if let index = args.firstIndex(of: "--model") {
            guard args.indices.contains(index + 1) else { throw RunnerError.invalidConfiguration }
            model = args[index + 1]
        }
        guard let download = context.downloadVoiceModel else { context.err("Dieser Build enthält keine lokale Sprach-Engine."); return 1 }
        context.out("Lade Modell \(model) einmalig herunter (Verbindung zu huggingface.co, danach nie wieder) ...")
        let folder = try await download(model, VoiceConfig.modelBase(in: context.directory))
        try VoiceConfig(model: model, modelFolder: folder.path).save(to: context.directory)
        context.out("Modell bereit: \(folder.path)")
        context.out("Ein laufender Runner (`todo-runner run`, LaunchAgent aus `todo-runner launchd-plist`) übernimmt das erst nach einem Neustart.")
        return await voiceStatus()
    }

    /// `--cloud-tts [--limit Zeichen] [--voice V] [--model M]` or `--cloud-tts off`. Key from OPENAI_API_KEY, kept in the keychain.
    func cloudTTSSetup(_ args: [String]) throws -> Int32 {
        guard var config = try? VoiceConfig.load(from: context.directory) else {
            context.err("Zuerst `todo-runner voice-setup` ausführen."); return 1
        }
        if args.first == "off" {
            config.cloudTTS = nil
            try config.save(to: context.directory)
            try? context.secrets.delete(account: CloudTTSConfig.apiKeyAccount)
            context.out("OpenAI-Sprachausgabe aus; es spricht nur die lokale Stimme.")
            return 0
        }
        func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
        var cloud = config.cloudTTS ?? CloudTTSConfig()
        if let limit = value("--limit") {
            guard let number = Int(limit), number >= 0 else { throw RunnerError.invalidConfiguration }
            cloud.monthlyCharacterLimit = number
        }
        if let voice = value("--voice") { cloud.voice = voice }
        if let model = value("--model") { cloud.model = model }
        if let key = context.environment["OPENAI_API_KEY"], !key.isEmpty {
            try context.secrets.write(key, account: CloudTTSConfig.apiKeyAccount)
        } else if (try? context.secrets.read(account: CloudTTSConfig.apiKeyAccount)) ?? nil == nil {
            context.err("OPENAI_API_KEY fehlt (wird einmalig im Schlüsselbund gespeichert)."); return 1
        }
        config.cloudTTS = cloud
        try config.save(to: context.directory)
        context.out("OpenAI-Sprachausgabe an: höchstens \(cloud.monthlyCharacterLimit) Zeichen je Monat, danach lokale Stimme. Laufenden Runner neu starten.")
        context.out("Nur der Antworttext geht an OpenAI, nie Audio oder Transkript; nur wenn der Server die Antwort freigibt (nie Kubus), nie bei: \(cloud.blockedTerms.joined(separator: ", ")).")
        return 0
    }

    /// `--http-tts <URL> [--model M] [--voice V]` or `--http-tts off`. Key from TODO_RUNNER_VOICE_KEY, kept in the keychain.
    func externalTTSSetup(_ args: [String]) throws -> Int32 {
        guard var config = try? VoiceConfig.load(from: context.directory) else {
            context.err("Zuerst `todo-runner voice-setup` ausführen."); return 1
        }
        if args.first == "off" {
            config.externalTTS = nil
            try config.save(to: context.directory)
            try? context.secrets.delete(account: ExternalTTSConfig.apiKeyAccount)
            context.out("Externe Sprachausgabe aus; es spricht die Systemstimme. Laufenden Runner neu starten.")
            return 0
        }
        guard let first = args.first, let url = URL(string: first) else { throw RunnerError.invalidConfiguration }
        do { try LoopbackGuard.validate(url) } catch {
            context.err("Abgelehnt: Die Sprachausgabe muss auf diesem Mac (127.0.0.1, ::1 oder localhost) lauschen. Antworttexte verlassen den Mac so nicht.")
            return 1
        }
        guard let key = context.environment["TODO_RUNNER_VOICE_KEY"], !key.isEmpty else {
            context.err("TODO_RUNNER_VOICE_KEY (API-Key der Sprachausgabe) fehlt. Die Engine soll nur mit Schlüssel und nur auf Loopback erreichbar sein. Setzen, ohne dass der Schlüssel sichtbar wird: `read -rs TODO_RUNNER_VOICE_KEY && export TODO_RUNNER_VOICE_KEY`, dann diesen Befehl wiederholen und danach `unset TODO_RUNNER_VOICE_KEY`.")
            return 1
        }
        func value(_ flag: String) -> String? { args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
        let external = ExternalTTSConfig(endpoint: url, model: value("--model") ?? ExternalTTSConfig.defaultModel,
                                         voice: value("--voice") ?? ExternalTTSConfig.defaultVoice)
        try context.secrets.write(key, account: ExternalTTSConfig.apiKeyAccount)
        config.externalTTS = external
        try config.save(to: context.directory)
        context.out("Externe Sprachausgabe \(url.absoluteString) gespeichert (Modell \(external.model), Stimme \(external.voice), Schlüssel im Schlüsselbund). Scheitert sie, spricht die Systemstimme. Laufenden Runner neu starten.")
        context.out("Stimmnamen nennt die Engine (ihre Stimmenliste); ohne --voice wird „alloy“ gesendet, der Name einer OpenAI-Stimme.")
        return 0
    }

    func voiceStatus() async -> Int32 {
        guard VoiceConfig.exists(in: context.directory) else {
            context.out("Sprache nicht eingerichtet. `todo-runner voice-setup` ausführen."); return 1
        }
        guard let config = try? VoiceConfig.load(from: context.directory), let factory = context.makeVoiceEngines,
              let engines = try? factory(config, context.directory, context.secrets) else {
            context.out("Sprachkonfiguration nicht lesbar oder Engine nicht verfügbar."); return 1
        }
        context.out("Engine: \(config.engine.rawValue), Modell: \(config.model)")
        if let fallback = config.whisperCpp { context.out("Rückfall whisper.cpp: \(fallback.binary) (\(fallback.model))") }
        if let cloud = config.cloudTTS {
            let used = VoiceUsageLedger(directory: context.directory).used()
            let active = engines.tts is CappedCloudTextToSpeech
            context.out("OpenAI-Sprachausgabe: \(active ? "an" : "eingerichtet, aber Schlüssel fehlt; es spricht die lokale Stimme (`todo-runner voice-setup --cloud-tts` mit OPENAI_API_KEY erneut ausführen)"), diesen Monat \(used) von \(cloud.monthlyCharacterLimit) Zeichen")
        } else {
            context.out("OpenAI-Sprachausgabe: aus (nur lokale Stimme)")
        }
        await engines.tts.refreshReadiness()
        // The OpenAI voice never counts for readiness; the local side is the external voice (if any) and the system voice.
        let local = (engines.tts as? CappedCloudTextToSpeech)?.local ?? engines.tts
        let external = local as? FallbackTextToSpeech
        let system = external?.fallback ?? local
        let engine = external?.primary as? HTTPTextToSpeech
        let installVoice = "Systemeinstellungen > Bedienungshilfen > Gesprochene Inhalte"
        if let setup = config.externalTTS {
            let name = "\(setup.endpoint.absoluteString) (Modell \(setup.model), Stimme \(setup.voice))"
            let fix = "(`todo-runner voice-setup --http-tts <URL>` mit TODO_RUNNER_VOICE_KEY erneut ausführen)"
            if external == nil {
                context.out("Externe Sprachausgabe: eingerichtet, aber Schlüssel fehlt; \(system.isReady ? "es spricht die Systemstimme" : "und es gibt keine deutsche Systemstimme: niemand kann sprechen") \(fix)")
            } else if external?.primary.isReady == true {
                context.out("Externe Sprachausgabe: \(name), erreichbar, \(system.isReady ? "Rückfall Systemstimme" : "ohne Rückfall (keine deutsche Systemstimme)")")
            } else if let refused = engine?.refusedKeyStatus {
                let keyFix = "(`todo-runner voice-setup --http-tts <URL>` mit dem richtigen TODO_RUNNER_VOICE_KEY erneut ausführen)"
                context.out("Externe Sprachausgabe: \(name), Schlüssel abgelehnt (HTTP \(refused))\(system.isReady ? ": es spricht die Systemstimme" : ", und es gibt keine deutsche Systemstimme: niemand kann sprechen") \(keyFix)")
            } else if engine?.answers == true {
                context.out("Externe Sprachausgabe: \(name), antwortet, liefert aber keine Sprachausgabe\(system.isReady ? ": es spricht die Systemstimme" : ", und es gibt keine deutsche Systemstimme: niemand kann sprechen") (Protokoll der Engine prüfen)")
            } else if system.isReady {
                context.out("Externe Sprachausgabe: \(name), nicht erreichbar: es spricht die Systemstimme")
            } else {
                context.out("Externe Sprachausgabe: \(name), nicht erreichbar, und es gibt keine deutsche Systemstimme: niemand kann sprechen (Engine starten oder \(installVoice))")
            }
        } else {
            context.out("Externe Sprachausgabe: aus (Systemstimme)")
        }
        context.out("Spracherkennung: \(engines.stt.isReady ? "bereit" : engines.stt.notReadyReason)")
        if external?.primary.isReady == true {
            context.out("Sprachausgabe: bereit (externe Stimme)")
        } else if system.isReady {
            context.out("Sprachausgabe: bereit (deutsche Systemstimme)")
        } else if engine?.refusedKeyStatus != nil {
            context.out("Sprachausgabe: keine Stimme bereit (externe Sprachausgabe lehnt den Schlüssel ab, keine deutsche Systemstimme)")
        } else if engine?.answers == true {
            context.out("Sprachausgabe: keine Stimme bereit (externe Sprachausgabe liefert keine Sprachausgabe, keine deutsche Systemstimme)")
        } else if config.externalTTS != nil {
            context.out("Sprachausgabe: keine Stimme bereit (externe Sprachausgabe nicht erreichbar, keine deutsche Systemstimme)")
        } else {
            context.out("Sprachausgabe: keine Stimme bereit (keine deutsche Systemstimme installiert: \(installVoice))")
        }
        let ready = engines.stt.isReady && engines.tts.isReady
        context.out("Fähigkeit sprache: \(ready ? "wird gemeldet" : "wird NICHT gemeldet")")
        return ready ? 0 : 1
    }

    func voiceOnce(_ args: [String]) async throws -> Int32 {
        var timeout: TimeInterval = 120
        if let index = args.firstIndex(of: "--timeout") {
            guard args.indices.contains(index + 1), let value = Double(args[index + 1]), value > 0 else { throw RunnerError.invalidConfiguration }
            timeout = value
        }
        let config = try loadConfig()
        guard let worker = try makeVoiceWorker(config: config) else { context.err("Sprache nicht eingerichtet."); return 1 }
        await worker.sweepWorkDirectory()
        await worker.refreshReadiness()
        guard !worker.capabilities().isEmpty else { context.err("Fähigkeit sprache nicht verfügbar (`voice-status`)."); return 1 }
        await worker.reportCapabilities()
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let outcome = await worker.pollOnce() {
                context.out("Sprachauftrag: \(outcome)")
                return outcome == .done ? 0 : 2
            }
            try? await Task.sleep(for: .seconds(1))
        }
        context.out("Kein Sprachauftrag innerhalb von \(Int(timeout)) s.")
        return 3
    }
}
