import Foundation

extension RunnerCLI {
    func assistantCapabilities() -> [String] {
        FileManager.default.isExecutableFile(atPath: context.claudeExecutable.path) ? ["assistent"] : []
    }

    func makeAssistantWorker(config: RunnerConfig) -> AssistantWorker {
        let log = RunnerLogFile(directory: context.directory, redactor: Redactor(secrets: [config.token]))
        var settings = AssistantWorkerSettings(workDirectory: context.directory.appendingPathComponent("assistant-work", isDirectory: true))
        settings.log = { log.append($0) }
        if let seconds = context.environment["TODO_RUNNER_ASSISTANT_POLL"].flatMap(Double.init) { settings.pollInterval = .seconds(seconds) }
        return AssistantWorker(server: URLSessionVoiceServer(baseURL: config.baseURL, token: config.token),
                               claude: context.claudeExecutable, settings: settings)
    }

    func assistantOnce(_ args: [String]) async throws -> Int32 {
        var timeout: TimeInterval = 120
        if let index = args.firstIndex(of: "--timeout") {
            guard args.indices.contains(index + 1), let value = Double(args[index + 1]), value > 0 else { throw RunnerError.invalidConfiguration }
            timeout = value
        }
        let config = try loadConfig()
        let worker = makeAssistantWorker(config: config)
        guard !worker.capabilities().isEmpty else { context.err("Fähigkeit assistent nicht verfügbar (claude-CLI fehlt, `todo-runner doctor`)."); return 1 }
        await worker.sweepWorkDirectory()
        await worker.reportCapabilities()
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let outcome = await worker.pollOnce() {
                context.out("Assistent-Auftrag: \(outcome)")
                return outcome == .done ? 0 : 2
            }
            try? await Task.sleep(for: .seconds(1))
        }
        context.out("Kein Assistent-Auftrag innerhalb von \(Int(timeout)) s.")
        return 3
    }
}
