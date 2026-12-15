import Foundation
import Testing
@testable import TodoRunner

/// "Dieser Mac" (card 1A4018E5): pause intake, cancel from this Mac, steps per job and JSON for the apps.
@Suite(.serialized) struct ThisMacTests {
    private func setUp() async throws -> (Fixture, FakeServer, FakeProvider, Job) {
        let f = try Fixture()
        let server = FakeServer(), provider = FakeProvider()
        let binding = Binding(deviceID: UUID(), repositoryKey: UUID(), label: "Todolino")
        _ = try f.allowlist.approve(folder: f.repo, repositoryKey: binding.repositoryKey)
        let job = makeJob(binding: binding)
        await server.add(job: job, binding: binding)
        return (f, server, provider, job)
    }

    @Test func pauseStopsNewClaimsUntilResume() async throws {
        let (f, server, provider, _) = try await setUp(); defer { f.cleanup() }
        let control = LocalControl(directory: f.state)
        try control.pause()
        let since = try #require(control.pausedSince)
        try control.pause() // a second click keeps the original time
        #expect(control.pausedSince == since)
        let runner = try makeRunner(f, server: server, provider: provider)
        try await runner.tick()
        #expect(await server.count("claim") == 0)
        try control.resume()
        #expect(control.pausedSince == nil)
        try await runner.tick()
        #expect(await server.count("claim") == 1)
    }

    @Test func cancelRequestStopsTheProcessAndConfirmsToTheServer() async throws {
        let (f, server, provider, _) = try await setUp(); defer { f.cleanup() }
        let runner = try makeRunner(f, server: server, provider: provider)
        try await runner.tick()
        let run = try #require(await runner.snapshot().first)
        #expect(run.phase == .running)
        try LocalControl(directory: f.state).requestCancel(run.runID)
        #expect(await eventually(runner) { await runner.snapshot().first?.phase == .closed })
        #expect(await provider.stopped.count == 1)
        #expect(await server.count("stop") == 1)
        #expect(LocalControl(directory: f.state).cancelRequests().isEmpty)
        #expect(await runner.snapshot().first?.steps?.last?.text == "Abgebrochen")
    }

    @Test func cancelRequestReleasesAnUnclearRun() async throws {
        let (f, server, provider, _) = try await setUp(); defer { f.cleanup() }
        var runner: Runner? = try makeRunner(f, server: server, provider: provider)
        try await runner!.tick()
        let run = try #require(await runner!.snapshot().first)
        let pid = await provider.lastPID()
        await provider.observe(pid, .uncertain)
        runner = nil
        try await Task.sleep(for: .milliseconds(50))
        // A second state store needs the first one gone; the watcher task keeps the old runner alive otherwise.
        var stored = try LocalStateStore.readRuns(in: f.state)
        stored[0].phase = .needsReconciliation
        await provider.stop(try #require(stored[0].process))
        await provider.observe(pid, .exited)
        await provider.finish(pid, AgentResult(text: "late"))
        #expect(await eventually(timeout: 2) { (try? LocalStateStore(directory: f.state)) != nil })
        try LocalStateStore(directory: f.state).save(stored)
        let second = try makeRunner(f, server: server, provider: provider)
        try LocalControl(directory: f.state).requestCancel(run.runID)
        #expect(await eventually(second) { await second.snapshot().first?.phase == .closed })
        #expect(await server.count("reconcile stopped") == 1)
    }

    @Test func stepsRecordStartProgressAndResult() async throws {
        let (f, server, provider, _) = try await setUp(); defer { f.cleanup() }
        var settings = RunnerSettings()
        settings.progressInterval = 0
        let runner = try makeRunner(f, server: server, provider: provider, settings: settings)
        try await runner.tick()
        await provider.queue([ProgressEvent(tool: "Edit", file: "a.swift")])
        try await runner.tick()
        await provider.finish(await provider.lastPID(), AgentResult(text: "done"))
        #expect(await eventually(runner) { await runner.snapshot().first?.phase == .closed })
        let texts = try #require(await runner.snapshot().first?.steps).map(\.text)
        #expect(texts.first == "Gestartet")
        #expect(texts.contains { $0.contains("a.swift") })
        #expect(texts.last == "Ergebnis gemeldet")
        // Steps survive a restart.
        #expect(try LocalStateStore.readRuns(in: f.state).first?.steps?.count == texts.count)
    }

    @Test func revokeRemovesTheFolderAndItsCheck() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let cli = RunnerCLI(context: CLITests().context(f, CLITests.Output(), server: FakeServer(), provider: FakeProvider()))
        let key = try f.allowlist.approve(folder: f.repo)
        let commands = LocalCommands(directory: f.state)
        try commands.setValidation(LocalCommand(argv: ["/usr/bin/true"], timeout: 5), for: key)
        _ = try await cli.execute(["revoke", key.uuidString])
        #expect(try f.allowlist.entries().isEmpty)
        #expect(try commands.validation(for: key) == nil)
        // An unknown key is no error: the server binding may already be gone.
        #expect(try await cli.execute(["revoke", UUID().uuidString]) == 0)
        await #expect(throws: RunnerError.invalidConfiguration) { try await cli.execute(["revoke", "nope"]) }
    }

    @Test func unpairForgetsTheDeviceAndItsToken() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let secrets = MemorySecretStore()
        let cli = RunnerCLI(context: CLITests().context(f, CLITests.Output(), server: FakeServer(), provider: FakeProvider(), secrets: secrets))
        _ = try await cli.execute(["pair", "https://todo.example", "GOOD-CODE"])
        _ = try await cli.execute(["unpair"])
        #expect(!RunnerConfig.exists(in: f.state))
        #expect(try secrets.read(account: "device-token-11111111-1111-1111-1111-111111111111") == nil)
        #expect(try await cli.execute(["unpair"]) == 0)
    }

    @Test func cliDeliversStatusBindingsAndDoctorAsJSON() async throws {
        let (f, server, provider, job) = try await setUp(); defer { f.cleanup() }
        let output = CLITests.Output()
        let cli = RunnerCLI(context: CLITests().context(f, output, server: server, provider: provider))
        func json(_ args: [String]) async throws -> Any {
            let collected = CLITests.Output()
            let c = RunnerCLI(context: CLITests().context(f, collected, server: server, provider: provider, secrets: secrets))
            _ = try await c.execute(args)
            return try JSONSerialization.jsonObject(with: Data(collected.out.utf8))
        }
        let secrets = MemorySecretStore()
        let paired = RunnerCLI(context: CLITests().context(f, output, server: server, provider: provider, secrets: secrets))
        let empty = try #require(try await json(["status", "--json"]) as? [String: Any])
        #expect(empty["paired"] as? Bool == false)
        _ = try await paired.execute(["pair", "https://todo.example", "GOOD-CODE"])
        let runner = try makeRunner(f, server: server, provider: provider)
        try await runner.tick()

        _ = try await cli.execute(["pause"])
        let status = try #require(try await json(["status", "--json"]) as? [String: Any])
        #expect(status["paired"] as? Bool == true)
        #expect(status["server"] as? String == "https://todo.example")
        #expect(status["deviceID"] as? String == "11111111-1111-1111-1111-111111111111")
        #expect(status["pausedSince"] is String)
        let runs = try #require(status["runs"] as? [[String: Any]])
        #expect(runs.first?["jobID"] as? String == job.id.uuidString.lowercased())
        #expect(runs.first?["phase"] as? String == "running")
        #expect(runs.first?["leaseUntil"] is String)
        #expect((runs.first?["steps"] as? [[String: Any]])?.first?["text"] as? String == "Gestartet")
        #expect(!output.out.contains("device-token-secret"))

        let bindings = try #require(try await json(["bindings", "--json"]) as? [[String: Any]])
        #expect(bindings.first?["label"] as? String == "Todolino")
        #expect(bindings.first?["folder"] as? String == f.repo.path)
        let checks = try #require(try await json(["doctor", "--json"]) as? [[String: Any]])
        #expect(checks.contains { $0["title"] as? String == "Kopplung" && $0["level"] as? String == "OK" })

        _ = try await cli.execute(["resume"])
        #expect(LocalControl(directory: f.state).pausedSince == nil)
        let runID = try #require(runs.first?["runID"] as? String)
        _ = try await cli.execute(["cancel", runID])
        #expect(LocalControl(directory: f.state).cancelRequests().map { $0.uuidString.lowercased() } == [runID])
        await #expect(throws: RunnerError.invalidConfiguration) { try await cli.execute(["cancel", "nope"]) }
    }
}

@Suite struct ThisMacStepTextTests {
    private func text(_ events: [ProgressEvent]) -> String {
        var aggregate = ProgressAggregator(); aggregate.add(events); return aggregate.stepText()
    }

    @Test func stepsSayWhatHappensInsteadOfCounting() {
        #expect(text([ProgressEvent(tool: "Read"), ProgressEvent(tool: "Grep")]) == "Code gelesen")
        #expect(text([ProgressEvent(tool: "Edit", file: "LoginView.swift"), ProgressEvent(tool: "Bash")]) == "Dateien geändert: LoginView.swift")
        #expect(text([ProgressEvent(tool: "Edit", file: "a.swift"), ProgressEvent(tool: "Bash", test: true)]) == "Tests laufen")
        #expect(text([ProgressEvent(tool: "Bash")]) == "Befehl ausgeführt")
        #expect(text([ProgressEvent(tool: "Task")]) == "Agent arbeitet weiter")
    }

    @Test func aTestCommandIsRecognised() {
        let line = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"swift test --filter A"}},{"type":"tool_use","name":"Bash","input":{"command":"ls latest"}}]}}"#
        #expect(StreamTail.events(in: Data((line + "\n").utf8)).map(\.test) == [true, false])
    }
}
