import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// DTOs mirror the runner API of the assistant (/v1/runner/assistant/*, spec Chat 10b).

public struct AssistantJob: Codable, Sendable, Equatable {
    public var id: UUID
    public var generation: Int
    public var leaseUntil: Date?
    public var prompt: String
    public var model: String?
    public var maxChars: Int
    public init(id: UUID = UUID(), generation: Int = 1, leaseUntil: Date? = nil, prompt: String, model: String? = nil, maxChars: Int = 4000) {
        self.id = id; self.generation = generation; self.leaseUntil = leaseUntil; self.prompt = prompt; self.model = model; self.maxChars = maxChars
    }
}

public struct AssistantHeartbeat: Codable, Sendable, Equatable {
    public var leaseUntil: Date?
    public var cancelled: Bool
    public init(leaseUntil: Date? = nil, cancelled: Bool = false) { self.leaseUntil = leaseUntil; self.cancelled = cancelled }
}

/// `{generation, ok: true, text}` or `{generation, ok: false, code: "limit"|"failed", retryAt?}`.
public struct AssistantResult: Codable, Sendable, Equatable {
    public var generation: Int
    public var ok: Bool
    public var text: String?
    public var code: String?
    public var retryAt: Date?
    public init(generation: Int, ok: Bool, text: String? = nil, code: String? = nil, retryAt: Date? = nil) {
        self.generation = generation; self.ok = ok; self.text = text; self.code = code; self.retryAt = retryAt
    }
}

public protocol AssistantServer: Sendable {
    /// Capability report of the shared heartbeat (`/v1/runner/voice/heartbeat`); returns the effective capabilities.
    func reportCapabilities(_ capabilities: [String]) async throws -> [String]
    func claimAssistantJob() async throws -> AssistantJob?
    func heartbeatAssistantJob(id: UUID, generation: Int) async throws -> AssistantHeartbeat
    func submitAssistantResult(id: UUID, result: AssistantResult) async throws
}

extension URLSessionVoiceServer: AssistantServer {
    public func reportCapabilities(_ capabilities: [String]) async throws -> [String] { try await heartbeat(capabilities: capabilities) }

    public func claimAssistantJob() async throws -> AssistantJob? {
        var request = request("POST", "/v1/runner/assistant/claim")
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, status) = try await perform(request)
        return status == 204 ? nil : try decode(data)
    }

    public func heartbeatAssistantJob(id: UUID, generation: Int) async throws -> AssistantHeartbeat {
        struct Body: Encodable { var generation: Int }
        let (data, _) = try await perform(json("POST", "/v1/runner/assistant/jobs/\(id.uuidString.lowercased())/heartbeat", Body(generation: generation)))
        return try decode(data)
    }

    public func submitAssistantResult(id: UUID, result: AssistantResult) async throws {
        var request = request("POST", "/v1/runner/assistant/jobs/\(id.uuidString.lowercased())/result")
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(result)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        _ = try await perform(request)
    }
}

public struct AssistantWorkerSettings: Sendable {
    public var capabilityInterval: Duration = .seconds(30)
    /// Lease extension; the server lease is 60 s.
    public var leaseInterval: Duration = .seconds(20)
    public var pollInterval: Duration = .seconds(3)
    /// Upper bound for one `claude` call.
    public var processTimeout: Duration = .seconds(300)
    /// Parent of the per-job empty working directories. Emptied at start.
    public var workDirectory: URL
    public var now: @Sendable () -> Date = { Date() }
    /// Log lines contain job ids and codes only, never questions or answers.
    public var log: @Sendable (String) -> Void = { _ in }
    public init(workDirectory: URL) { self.workDirectory = workDirectory }
}

public enum AssistantJobOutcome: Equatable, Sendable {
    case done
    case reportedFailure(String)
    /// The person withdrew the question (job heartbeat said `cancelled`); the process was stopped, nothing was published.
    case cancelled
    case leaseLost
    case undelivered
}

/// Recognises the subscription limit message of the CLI ("usage limit ... resets ...").
public enum AssistantLimit {
    public struct Notice: Equatable, Sendable { public var retryAt: Date? }

    public static func parse(_ text: String, now: Date = Date()) -> Notice? {
        let lower = text.lowercased()
        guard lower.contains("limit"), lower.contains("reset") || text.range(of: #"\b\d{10}\b"#, options: .regularExpression) != nil else { return nil }
        if let epoch = firstMatch(#"\b(\d{10})\b"#, in: text), let seconds = Double(epoch[0]) {
            return Notice(retryAt: Date(timeIntervalSince1970: seconds))
        }
        if let clock = firstMatch(#"(?i)reset\w*\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?:\s*\(([^)]+)\))?"#, in: text),
           var hour = Int(clock[0]) {
            let minute = Int(clock[1]) ?? 0
            let meridiem = clock[2].lowercased()
            guard !clock[1].isEmpty || !meridiem.isEmpty else { return Notice(retryAt: nil) }
            if meridiem == "pm", hour < 12 { hour += 12 }
            if meridiem == "am", hour == 12 { hour = 0 }
            guard hour < 24, minute < 60 else { return Notice(retryAt: nil) }
            var calendar = Calendar(identifier: .gregorian)
            if let zone = TimeZone(identifier: clock[3]) { calendar.timeZone = zone }
            let next = calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, second: 0), matchingPolicy: .nextTime)
            return Notice(retryAt: next)
        }
        return Notice(retryAt: nil)
    }

    /// Capture groups (empty string when a group did not take part).
    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }
}

/// Answers assistant questions with `claude -p` without tools and without a project folder: the prompt (rules, card context, history,
/// question) comes from the server and goes in over a file as stdin. Texts never reach the log.
public actor AssistantWorker {
    private let server: any AssistantServer
    private let claude: URL?
    private let settings: AssistantWorkerSettings
    private var processing = false

    public init(server: any AssistantServer, claude: URL?, settings: AssistantWorkerSettings) {
        self.server = server; self.claude = claude; self.settings = settings
    }

    /// "assistent" only when the claude CLI exists.
    public nonisolated func capabilities() -> [String] {
        guard let claude, FileManager.default.isExecutableFile(atPath: claude.path) else { return [] }
        return ["assistent"]
    }

    @discardableResult
    public func reportCapabilities() async -> [String]? {
        do { return try await server.reportCapabilities(capabilities()) }
        catch { settings.log("Assistent-Heartbeat fehlgeschlagen: \(String(describing: error))"); return nil }
    }

    public func sweepWorkDirectory() {
        for item in (try? FileManager.default.contentsOfDirectory(at: settings.workDirectory, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: item)
        }
    }

    public func runLoop(reportsCapabilities: Bool = true) async {
        sweepWorkDirectory()
        await withTaskGroup(of: Void.self) { group in
            if reportsCapabilities {
                group.addTask { [self] in
                    while !Task.isCancelled {
                        await reportCapabilities()
                        try? await Task.sleep(for: settings.capabilityInterval)
                    }
                }
            }
            group.addTask { [self] in
                while !Task.isCancelled {
                    if await pollOnce() == nil { try? await Task.sleep(for: settings.pollInterval) }
                }
            }
        }
    }

    @discardableResult
    public func pollOnce() async -> AssistantJobOutcome? {
        guard !processing, !capabilities().isEmpty, let claude else { return nil }
        let job: AssistantJob?
        do { job = try await server.claimAssistantJob() }
        catch RunnerServerError.conflict, RunnerServerError.gone { return nil }
        catch { settings.log("Assistent-Auftrag holen fehlgeschlagen: \(String(describing: error))"); return nil }
        guard let job else { return nil }
        processing = true
        defer { processing = false }
        let name = job.id.uuidString.prefix(8).lowercased()
        settings.log("Assistent-Auftrag \(name) übernommen (Generation \(job.generation))")
        let outcome = await process(job, claude: claude)
        settings.log("Assistent-Auftrag \(name) beendet: \(outcome)")
        return outcome
    }

    // MARK: Job

    private func process(_ job: AssistantJob, claude: URL) async -> AssistantJobOutcome {
        let directory = settings.workDirectory.appendingPathComponent(job.id.uuidString.lowercased() + "-\(job.generation)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch { return .undelivered }
        let deadline = job.leaseUntil ?? settings.now().addingTimeInterval(60)
        return await withTaskGroup(of: AssistantJobOutcome?.self) { group in
            group.addTask { [self] in await work(job, claude: claude, in: directory) }
            group.addTask { [self] in await keepLease(job, deadline: deadline) }
            var outcome: AssistantJobOutcome = .undelivered
            while let next = await group.next() {
                if let next { outcome = next; group.cancelAll(); break }
            }
            for await _ in group {}  // the process is stopped before its folder goes away
            return outcome
        }
    }

    private func keepLease(_ job: AssistantJob, deadline initial: Date) async -> AssistantJobOutcome? {
        var deadline = initial
        while !Task.isCancelled {
            try? await Task.sleep(for: settings.leaseInterval)
            if Task.isCancelled { return nil }
            do {
                let beat = try await server.heartbeatAssistantJob(id: job.id, generation: job.generation)
                if beat.cancelled { return .cancelled }
                if let until = beat.leaseUntil { deadline = until }
            } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
                return .leaseLost
            } catch {
                if settings.now() >= deadline { return .leaseLost }
            }
        }
        return nil
    }

    private func work(_ job: AssistantJob, claude: URL, in directory: URL) async -> AssistantJobOutcome? {
        let run = await ClaudeOnce.run(executable: claude, prompt: job.prompt, in: directory, timeout: settings.processTimeout)
        if Task.isCancelled { return nil }
        let result = Self.result(for: run, generation: job.generation, maxChars: job.maxChars, now: settings.now())
        do {
            try await server.submitAssistantResult(id: job.id, result: result)
            return result.ok ? .done : .reportedFailure(result.code ?? "failed")
        } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
            return .leaseLost
        } catch {
            settings.log("Assistent-Ergebnis nicht zugestellt: \(String(describing: error))")
            return .undelivered
        }
    }

    static func result(for run: ClaudeOnce.Output, generation: Int, maxChars: Int, now: Date) -> AssistantResult {
        let failed = AssistantResult(generation: generation, ok: false, code: "failed")
        guard !run.timedOut else { return failed }
        let answer = (run.parsedResult ?? (run.parsedIsError == nil ? run.stdout : "")).trimmingCharacters(in: .whitespacesAndNewlines)
        let errored = run.parsedIsError == true || run.exitCode != 0
        // A real answer may mention limits; only errors and short notices count as the limit message.
        if errored || answer.count < 300, let limit = AssistantLimit.parse(answer + "\n" + run.stderr, now: now) {
            return AssistantResult(generation: generation, ok: false, code: "limit", retryAt: limit.retryAt)
        }
        guard !errored, !answer.isEmpty else { return failed }
        return AssistantResult(generation: generation, ok: true, text: String(answer.prefix(max(1, maxChars))))
    }
}

/// One non-interactive `claude -p` call: no tools, no session, no slash commands, no MCP, run in an empty directory; one turn.
enum ClaudeOnce {
    struct Output: Sendable {
        var exitCode: Int32
        var stdout: String
        var stderr: String
        var timedOut: Bool
        var parsedResult: String?
        var parsedIsError: Bool?
    }

    static let arguments = ["-p", "--output-format", "json", "--tools", "", "--no-session-persistence", "--disable-slash-commands",
                            "--strict-mcp-config", "--setting-sources", "user"]

    private final class Box: @unchecked Sendable {
        let process = Process()
        private let lock = NSLock()
        private var finished = false
        var timedOut = false
        func stop() {
            lock.lock(); defer { lock.unlock() }
            guard !finished, process.isRunning else { return }
            process.terminate()
            let pid = process.processIdentifier
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [self] in
                lock.lock(); defer { lock.unlock() }
                if !finished { kill(pid, SIGKILL) }
            }
        }
        func markFinished() { lock.lock(); finished = true; lock.unlock() }
    }

    static func run(executable: URL, prompt: String, in directory: URL, timeout: Duration) async -> Output {
        let failed = Output(exitCode: -1, stdout: "", stderr: "", timedOut: false)
        let stdin = directory.appendingPathComponent("stdin.txt"), out = directory.appendingPathComponent("stdout.txt")
        let err = directory.appendingPathComponent("stderr.txt")
        let work = directory.appendingPathComponent("cwd", isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil,
              (try? Data(prompt.utf8).write(to: stdin, options: .atomic)) != nil,
              FileManager.default.createFile(atPath: out.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              FileManager.default.createFile(atPath: err.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let input = try? FileHandle(forReadingFrom: stdin), let output = try? FileHandle(forWritingTo: out),
              let errors = try? FileHandle(forWritingTo: err) else { return failed }
        let box = Box()
        box.process.executableURL = executable
        box.process.arguments = arguments
        box.process.currentDirectoryURL = work
        box.process.standardInput = input
        box.process.standardOutput = output
        box.process.standardError = errors
        let code: Int32? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Int32?, Never>) in
                box.process.terminationHandler = { process in box.markFinished(); continuation.resume(returning: process.terminationStatus) }
                do { try box.process.run() } catch { continuation.resume(returning: nil); return }
                if Task.isCancelled { box.stop() }
                let limit = timeout.components.seconds
                DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(Int(limit))) { box.timedOut = true; box.stop() }
            }
        } onCancel: { box.stop() }
        try? input.close(); try? output.close(); try? errors.close()
        guard let code else { return failed }
        let stdoutText = (try? String(contentsOf: out, encoding: .utf8)) ?? ""
        let stderrText = (try? String(contentsOf: err, encoding: .utf8)) ?? ""
        struct Reply: Decodable { var result: String?; var is_error: Bool? }
        let reply = try? JSONDecoder().decode(Reply.self, from: Data(stdoutText.utf8))
        return Output(exitCode: code, stdout: stdoutText, stderr: stderrText, timedOut: box.timedOut,
                      parsedResult: reply?.result, parsedIsError: reply == nil ? nil : (reply?.is_error ?? false))
    }
}
