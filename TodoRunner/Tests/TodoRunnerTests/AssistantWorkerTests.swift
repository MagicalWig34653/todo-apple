import Foundation
import Testing
@testable import TodoRunner

actor FakeAssistantServer: AssistantServer {
    var queue: [AssistantJob] = []
    /// Cancels as soon as this file has content: the job is cancelled only once the process really runs, however slow the machine is.
    var cancelOnceWritten: URL?
    var heartbeatError: RunnerServerError?
    var resultError: RunnerServerError?
    private(set) var heartbeats = 0
    private(set) var results: [AssistantResult] = []
    private(set) var capabilityReports: [[String]] = []

    func enqueue(_ job: AssistantJob) { queue.append(job) }
    func set(cancelOnceWritten file: URL?) { cancelOnceWritten = file }
    func set(heartbeatError e: RunnerServerError?) { heartbeatError = e }
    func set(resultError e: RunnerServerError?) { resultError = e }

    func reportCapabilities(_ capabilities: [String]) async throws -> [String] { capabilityReports.append(capabilities); return capabilities }
    func claimAssistantJob() async throws -> AssistantJob? { queue.isEmpty ? nil : queue.removeFirst() }
    func heartbeatAssistantJob(id: UUID, generation: Int) async throws -> AssistantHeartbeat {
        heartbeats += 1
        if let heartbeatError { throw heartbeatError }
        return AssistantHeartbeat(leaseUntil: Date().addingTimeInterval(60), cancelled: cancelOnceWritten.map { ((try? Data(contentsOf: $0))?.isEmpty == false) } ?? false)
    }
    func submitAssistantResult(id: UUID, result: AssistantResult) async throws {
        if let resultError { throw resultError }
        results.append(result)
    }
}

@Suite(.serialized) struct AssistantWorkerTests {
    let root: URL

    init() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("assistant-test-\(UUID().uuidString)").resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// A fake `claude` shell script; `body` runs after the arguments and the stdin prompt were written to `args.txt` / `stdin.txt`.
    func fakeClaude(_ body: String) throws -> URL {
        let script = root.appendingPathComponent("claude-\(UUID().uuidString)")
        let text = """
        #!/bin/sh
        pwd -P > "\(root.path)/cwd.txt"
        printf '%s\\n' "$@" > "\(root.path)/args.txt"
        cat > "\(root.path)/stdin.txt"
        \(body)
        """
        try text.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return script
    }

    func worker(_ server: FakeAssistantServer, claude: URL?, lease: Duration = .milliseconds(50), logs: LogBox = LogBox()) -> AssistantWorker {
        var settings = AssistantWorkerSettings(workDirectory: root.appendingPathComponent("work"))
        settings.leaseInterval = lease
        settings.log = { logs.add($0) }
        return AssistantWorker(server: server, claude: claude, settings: settings)
    }

    final class LogBox: @unchecked Sendable {
        private let lock = NSLock(); private var lines: [String] = []
        func add(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
        var all: [String] { lock.lock(); defer { lock.unlock() }; return lines }
    }

    func job(prompt: String = "Frage: Was ist offen?") -> AssistantJob {
        AssistantJob(id: UUID(), generation: 3, leaseUntil: Date().addingTimeInterval(60), prompt: prompt, maxChars: 4000)
    }

    @Test func capabilityOnlyWithClaude() async throws {
        let claude = try fakeClaude("exit 0")
        #expect(worker(FakeAssistantServer(), claude: claude).capabilities() == ["assistent"])
        #expect(worker(FakeAssistantServer(), claude: nil).capabilities().isEmpty)
        #expect(worker(FakeAssistantServer(), claude: root.appendingPathComponent("missing")).capabilities().isEmpty)
    }

    @Test func answersWithoutToolsInEmptyDirectory() async throws {
        let claude = try fakeClaude(#"echo '{"type":"result","is_error":false,"result":"Zwei Karten sind offen."}'"#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        let outcome = await worker(server, claude: claude).pollOnce()
        #expect(outcome == .done)
        let results = await server.results
        #expect(results == [AssistantResult(generation: 3, ok: true, text: "Zwei Karten sind offen.")])
        #expect(try String(contentsOf: root.appendingPathComponent("stdin.txt"), encoding: .utf8) == "Frage: Was ist offen?")
        let args = try String(contentsOf: root.appendingPathComponent("args.txt"), encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(args.contains("-p") && args.contains("--output-format") && args.contains("json"))
        let tools = try #require(args.firstIndex(of: "--tools"))
        #expect(args[tools + 1] == "", "all tools switched off")
        #expect(args.contains("--no-session-persistence") && args.contains("--disable-slash-commands") && args.contains("--strict-mcp-config"))
        // Questions of other accounts pass through this Mac (shared runner): no hooks, plugins or CLAUDE.md may see them.
        #expect(args.contains("--safe-mode") && !args.contains("--setting-sources"))
        let cwd = try String(contentsOf: root.appendingPathComponent("cwd.txt"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(cwd.contains("/work/") && cwd.hasSuffix("/cwd"), "runs in a temporary empty directory under the work folder")
        #expect(!FileManager.default.fileExists(atPath: cwd), "the directory is removed afterwards")
    }

    @Test func longAnswerIsCutToMaxChars() async throws {
        let claude = try fakeClaude(#"printf '{"is_error":false,"result":"%s"}' "$(head -c 5000 /dev/zero | tr '\0' 'a')""#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        _ = await worker(server, claude: claude).pollOnce()
        #expect(await server.results.first?.text?.count == 4000)
    }

    @Test func usageLimitReportsLimitWithRetryTime() async throws {
        let claude = try fakeClaude(#"echo '{"is_error":true,"result":"Claude usage limit reached. Your limit will reset at 1893456000"}'; exit 1"#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        let outcome = await worker(server, claude: claude).pollOnce()
        #expect(outcome == .reportedFailure("limit"))
        let result = try #require(await server.results.first)
        #expect(result.ok == false && result.code == "limit" && result.text == nil)
        #expect(result.retryAt == Date(timeIntervalSince1970: 1_893_456_000))
    }

    @Test func limitWithClockTimeAndZone() async throws {
        let claude = try fakeClaude(#"echo "You've hit your usage limit · resets 3pm (Europe/Berlin)"; exit 1"#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        _ = await worker(server, claude: claude).pollOnce()
        let result = try #require(await server.results.first)
        #expect(result.code == "limit")
        let retry = try #require(result.retryAt)
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        #expect(calendar.component(.hour, from: retry) == 15 && calendar.component(.minute, from: retry) == 0)
        #expect(retry > Date() && retry < Date().addingTimeInterval(25 * 3600))
    }

    @Test func limitWithoutReadableTimeStillReportsLimit() async throws {
        let claude = try fakeClaude(#"echo "usage limit reached, resets soon"; exit 1"#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        _ = await worker(server, claude: claude).pollOnce()
        let result = try #require(await server.results.first)
        #expect(result.code == "limit" && result.retryAt == nil)
    }

    @Test func otherErrorsReportFailedWithoutTextInLog() async throws {
        let claude = try fakeClaude(#"echo "geheime Frage kaputt" >&2; exit 2"#)
        let server = FakeAssistantServer(); await server.enqueue(job(prompt: "geheime Frage"))
        let logs = LogBox()
        let outcome = await worker(server, claude: claude, logs: logs).pollOnce()
        #expect(outcome == .reportedFailure("failed"))
        let result = try #require(await server.results.first)
        #expect(result == AssistantResult(generation: 3, ok: false, code: "failed"))
        #expect(!logs.all.joined().contains("geheime"), "no texts in the log")
    }

    @Test func emptyAnswerIsFailed() async throws {
        let claude = try fakeClaude(#"echo '{"is_error":false,"result":"  "}'"#)
        let server = FakeAssistantServer(); await server.enqueue(job())
        _ = await worker(server, claude: claude).pollOnce()
        #expect(await server.results.first?.code == "failed")
    }

    @Test func cancelledJobStopsTheProcessAndPublishesNothing() async throws {
        let pidFile = root.appendingPathComponent("pid.txt")
        let claude = try fakeClaude("echo $$ > \"\(pidFile.path)\"; exec sleep 30")
        let server = FakeAssistantServer(); await server.enqueue(job()); await server.set(cancelOnceWritten: pidFile)
        let started = Date()
        let outcome = await worker(server, claude: claude).pollOnce()
        #expect(outcome == .cancelled)
        #expect(Date().timeIntervalSince(started) < 20, "stopped long before the 30 s sleep ends")
        #expect(await server.results.isEmpty)
        let pid = try #require(Int32(try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(for: .milliseconds(200))
        #expect(kill(pid, 0) != 0, "process is gone")
    }

    @Test func expiredLeaseDeadlineWithUnreachableServerStopsTheProcess() async throws {
        let claude = try fakeClaude("exec sleep 30")
        let server = FakeAssistantServer()
        await server.enqueue(AssistantJob(id: UUID(), generation: 3, leaseUntil: Date().addingTimeInterval(-1), prompt: "Frage", maxChars: 4000))
        await server.set(heartbeatError: .transport("offline"))
        #expect(await worker(server, claude: claude).pollOnce() == .leaseLost)
        #expect(await server.results.isEmpty)
    }

    @Test func unreachableServerBeforeTheDeadlineKeepsTheJob() async throws {
        let claude = try fakeClaude("echo fertig")
        let server = FakeAssistantServer(); await server.enqueue(job()); await server.set(heartbeatError: .transport("offline"))
        #expect(await worker(server, claude: claude).pollOnce() == .done)
    }

    @Test func lostLeaseStopsTheProcess() async throws {
        let claude = try fakeClaude("exec sleep 30")
        let server = FakeAssistantServer(); await server.enqueue(job()); await server.set(heartbeatError: .gone(""))
        let outcome = await worker(server, claude: claude).pollOnce()
        #expect(outcome == .leaseLost)
        #expect(await server.results.isEmpty)
    }

    @Test func nothingClaimedWithoutClaudeOrJob() async throws {
        let server = FakeAssistantServer()
        #expect(await worker(server, claude: nil).pollOnce() == nil)
        let claude = try fakeClaude("exit 0")
        #expect(await worker(server, claude: claude).pollOnce() == nil)
    }

    @Test func parsesLimitMessages() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AssistantLimit.parse("hello", now: now) == nil)
        #expect(AssistantLimit.parse("Usage limit reached, resets soon", now: now)?.retryAt == nil)
        #expect(AssistantLimit.parse("Usage limit reached|1893456000", now: now)?.retryAt == Date(timeIntervalSince1970: 1_893_456_000))
    }
}

@Suite(.serialized) struct AssistantCLITests {
    @Test func doctorAndStatusNameTheCapability() async throws {
        let f = try Fixture(); defer { f.cleanup() }
        let output = CLITests.Output()
        func cli(claude: String) -> RunnerCLI {
            RunnerCLI(context: CLIContext(directory: f.state, secrets: MemorySecretStore(), claudeExecutable: URL(fileURLWithPath: claude),
                                          executablePath: "/usr/local/bin/todo-runner", environment: ["TODO_RUNNER_HOME": f.state.path],
                                          interval: .milliseconds(20), makeProvider: { _ in FakeProvider() },
                                          out: { output.addOut($0) }, err: { output.addErr($0) }))
        }
        let present = await cli(claude: "/bin/sh").runChecks()
        #expect(present.contains { $0.title == "Assistent" && $0.level == .ok })
        let missing = await cli(claude: "/nonexistent/claude").runChecks()
        #expect(missing.contains { $0.title == "Assistent" && $0.level == .warning })
        _ = try await cli(claude: "/bin/sh").execute(["status"])
        #expect(output.out.contains("Fähigkeit assistent: wird gemeldet"))
    }
}
