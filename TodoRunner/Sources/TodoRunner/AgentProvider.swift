import Foundation

/// Todolino MCP access of one run. The token lives in memory only: never in `LocalRun`, logs or argv.
public struct MCPAccess: Sendable, Equatable, CustomStringConvertible {
    public var url: URL
    public var token: String
    public init(url: URL, token: String) { self.url = url; self.token = token }
    public var description: String { "MCPAccess(\(url), token: ***)" }
}

public struct AgentRequest: Sendable {
    public var sessionID: UUID
    public var folder: URL
    public var prompt: String
    public var resume: Bool
    public var allowedTools: [String]
    public var maxTurns: Int
    public var timeout: TimeInterval
    /// Pipeline step (nil for manual jobs): selects the structured output the agent must deliver.
    public var step: PipelineStep?
    public var model: String?
    public var effort: String?
    public var mcp: MCPAccess?
    public init(sessionID: UUID, folder: URL, prompt: String, resume: Bool = false,
                allowedTools: [String] = ["Read"], maxTurns: Int = 5, timeout: TimeInterval = 600,
                step: PipelineStep? = nil, model: String? = nil, effort: String? = nil, mcp: MCPAccess? = nil) {
        self.sessionID = sessionID; self.folder = folder; self.prompt = prompt; self.resume = resume
        self.allowedTools = allowedTools; self.maxTurns = maxTurns; self.timeout = timeout
        self.step = step; self.model = model; self.effort = effort; self.mcp = mcp
    }
}

/// Identifies a spawned agent process across runner restarts. The start time
/// guards against PID reuse; the output file allows collecting the result of a
/// process that finished while the runner was down.
public struct ProcessReference: Codable, Sendable, Equatable {
    public var pid: Int32
    public var startTime: Double
    public var outputPath: String
    public var sessionID: UUID
    public var deadline: Date
    public init(pid: Int32, startTime: Double = 0, outputPath: String = "", sessionID: UUID = UUID(),
                deadline: Date = .distantFuture) {
        self.pid = pid; self.startTime = startTime; self.outputPath = outputPath
        self.sessionID = sessionID; self.deadline = deadline
    }
}

public struct AgentResult: Codable, Sendable, Equatable {
    public var text: String
    public var question: String?
    public var options: [String]
    public var exitStatus: Int32
    public var isError: Bool
    /// Structured pipeline fields (planner: `plan`; tester and review: `verdict`).
    public var plan: String?
    public var verdict: String?
    public init(text: String, question: String? = nil, options: [String] = [], exitStatus: Int32 = 0, isError: Bool = false,
                plan: String? = nil, verdict: String? = nil) {
        self.text = text; self.question = question; self.options = options
        self.exitStatus = exitStatus; self.isError = isError; self.plan = plan; self.verdict = verdict
    }
}

public enum ProcessObservation: Sendable, Equatable {
    /// Identity verified (PID and start time match): the agent process is alive.
    case running
    /// Verified gone.
    case exited
    /// Cannot be verified; keep the folder reserved.
    case uncertain
}

/// Coding-agent boundary. Claude Code is the first provider (ADR 0004).
public protocol AgentProvider: Sendable {
    func start(_ request: AgentRequest) async throws -> ProcessReference
    /// Returns when the process ended (also for adopted processes after a runner restart).
    func wait(for process: ProcessReference) async throws -> AgentResult
    /// Kills the whole process group; never signals an unverified PID.
    func stop(_ process: ProcessReference) async
    func reconcile(_ process: ProcessReference) async -> ProcessObservation
    /// Tool steps observed since the last call (best effort, empty when the provider cannot stream).
    func drainProgress(_ process: ProcessReference) async -> [ProgressEvent]
}

public extension AgentProvider {
    func drainProgress(_ process: ProcessReference) async -> [ProgressEvent] { [] }
}

public enum RunnerError: Error, Equatable {
    case alreadyOpen, unapprovedFolder, invalidConfiguration, spawn(Int32)
    case unknownProcess, invalidResult, timedOut, stopped, sessionMismatch, missingToken, unknownProgram
}
