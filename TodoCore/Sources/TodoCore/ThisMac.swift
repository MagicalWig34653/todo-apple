import Foundation
import TodoDates

/// Stand, den die Menüleiste („Todolino Wächter“) für „Dieser Mac“ liefert: Ampeln, Runner und Einstellungen.
public struct ThisMacSnapshot: Decodable, Equatable, Sendable {
    public struct Step: Decodable, Equatable, Sendable { public var at: Date; public var text: String }
    public struct Run: Decodable, Equatable, Sendable {
        public var runID: UUID
        public var jobID: UUID
        public var taskID: UUID
        /// `LocalRun.phase` des Runners.
        public var phase: String
        public var folder: String
        public var leaseUntil: Date
        public var steps: [Step]
    }
    public struct Runner: Decodable, Equatable, Sendable {
        public var paired: Bool
        public var deviceID: UUID?
        public var runs: [Run]
    }
    public struct Folder: Decodable, Equatable, Sendable, Identifiable {
        public var id: UUID
        public var projectID: UUID
        public var label: String
        public var folder: String?
        public var validation: String?
        /// The runner's UUID of the folder; one key may serve several projects.
        public var repositoryKey: String?
    }
    /// Answer to „approve“: what the app connects to the project on the server.
    public struct Approval: Decodable, Equatable, Sendable { public var folder: String; public var repositoryKey: UUID }
    public struct Check: Decodable, Equatable, Sendable {
        public var level: String
        public var title: String
        public var detail: String
        public init(level: String, title: String, detail: String) { self.level = level; self.title = title; self.detail = detail }
    }
    public struct Event: Decodable, Equatable, Sendable { public var at: Date; public var kind: String; public var text: String }

    public var checkedAt: Date?
    public var accounts: Int?
    public var accountsLevel: String
    public var diskFreeGB: Int?
    public var diskLevel: String
    public var loadPct: Int?
    public var watts: Int?
    public var loadLevel: String
    public var statusProblem: String?
    public var pausedSince: Date?
    public var events: [Event]
    public var plannedStarts: Bool
    public var plannedStartsNote: String?
    public var pCores: Int
    public var powerLimit: Bool
    public var autostart: Bool
    public var signedIn: Bool
    public var signInState: String
    public var runner: Runner?
    public var bindings: [Folder]?
    public var checks: [Check]?
    public var runnerError: String?
    /// No runner on this Mac; `runnerInstallable`: the menu bar brings one along.
    public var runnerMissing: Bool?
    public var runnerInstallable: Bool?
    public var error: String?
    public var approved: Approval?

    public static func decode(_ data: Data) throws -> ThisMacSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .serverDate
        return try decoder.decode(ThisMacSnapshot.self, from: data)
    }
}

/// Kopfzeile und höchstens ein Band („eine Ursache, ein Knopf“).
public struct ThisMacStatus: Equatable, Sendable {
    public enum Headline: Equatable, Sendable { case allRunning, attention, needsYou, offline, stale, notSetUp, paused(Date) }
    public enum Banner: Equatable, Sendable {
        case offline, paused
        case diskFull(Int), diskLow(Int)
        case accounts
        case stale
        case check(String)
        case installRunner
        case runner(String)
    }
    public var headline: Headline
    public var banner: Banner?

    public init(snapshot s: ThisMacSnapshot?, offline: Bool) {
        // Unpaired, the runner's own "not paired" check is not a fault: the page offers „Mac koppeln“.
        let failed = s?.checks?.first { $0.level == "FEHLER" && !($0.title == "Kopplung" && s?.runner?.paired == false) }
        if offline { banner = .offline }
        else if s?.diskLevel == "rot" { banner = .diskFull(s?.diskFreeGB ?? 0) }
        else if let failed { banner = .check(failed.detail) }
        else if s?.runnerMissing == true && s?.runnerInstallable == true { banner = .installRunner }
        else if let problem = s?.runnerError { banner = .runner(problem) }
        else if s?.accountsLevel == "rot" { banner = .accounts }
        else if s?.pausedSince != nil { banner = .paused }
        else if s?.statusProblem != nil { banner = .stale }
        else if s?.diskLevel == "gelb" { banner = .diskLow(s?.diskFreeGB ?? 0) }
        else { banner = nil }

        if s?.runner?.paired == false { headline = .notSetUp }
        else if offline { headline = .offline }
        else if s?.diskLevel == "rot" || s?.accountsLevel == "rot" || failed != nil || s?.runnerError != nil { headline = .needsYou }
        else if let since = s?.pausedSince { headline = .paused(since) }
        else if s?.statusProblem != nil { headline = .stale }
        else if s?.diskLevel == "gelb" || s?.accountsLevel == "gelb" { headline = .attention }
        else { headline = .allRunning }
    }
}

/// Die Aufträge dieses Macs, nach dem, was die Person wissen will: läuft, wartet auf sie, wartet, fertig.
public struct ThisMacBoard: Equatable, Sendable {
    public enum Line: Equatable, Sendable {
        case running(since: Date?, step: String?)
        case worksUntil(Date)
        case unclear(last: Date?)
        case waitingForAnswer
        case queued
        case planned(Date)
        case finished(at: Date?, minutes: Int?, review: Bool)
        case failed(at: Date?)
        case cancelled(at: Date?)
    }
    public enum Cancel: Equatable, Sendable { case none, cancelling, confirmed }
    public struct Row: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let taskID: UUID
        public let projectID: UUID
        public let title: String
        public let project: String
        public let state: String
        public var line: Line
        public var cancel: Cancel
        public var canCancel: Bool
        /// Lauf auf diesem Mac, falls es einen offenen gibt.
        public var runID: UUID?
        public var steps: [ThisMacSnapshot.Step]
    }

    public var running: [Row] = []
    public var waiting: [Row] = []
    public var queued: [Row] = []
    public var finished: [Row] = []
    /// Abgebrochen oder fehlgeschlagen: nie unter „Fertig“.
    public var stopped: [Row] = []

    public var isEmpty: Bool { (running + waiting + queued + finished + stopped).isEmpty }
    public func row(_ id: UUID) -> Row? { (running + waiting + queued + finished + stopped).first { $0.id == id } }

    /// `deviceBindings` nil: unbekannt, welcher Mac das ist; dann bleiben alle Aufträge sichtbar.
    public init(jobs: [AgentJobListItem], snapshot: ThisMacSnapshot?, deviceBindings: Set<UUID>?,
                cancelRequested: Set<UUID>, offline: Bool = false, planned: [UUID: Date] = [:]) {
        let runs = Dictionary((snapshot?.runner?.runs ?? []).map { ($0.jobID, $0) }, uniquingKeysWith: { a, b in
            a.phase == "closed" ? b : a
        })
        for item in jobs {
            let job = item.job
            let run = runs[job.id]
            if let deviceBindings, run == nil, let binding = job.bindingID, !deviceBindings.contains(binding) { continue }
            let open = run.flatMap { $0.phase == "closed" ? nil : $0 }
            let unclear = open?.phase == "needsReconciliation"
            let active = ["claimed", "running", "waiting_for_answer"].contains(job.state)
            var cancel = Cancel.none
            if cancelRequested.contains(job.id) || job.state == "cancelled" {
                if job.state == "cancelled" && open == nil { cancel = cancelRequested.contains(job.id) ? .confirmed : .none }
                else { cancel = .cancelling }
            }
            let first = run?.steps.first?.at, last = run?.steps.last?.at
            let line: Line
            if unclear { line = .unclear(last: last) }
            else if cancel == .cancelling || job.state == "running" || job.state == "claimed" {
                if offline, let open { line = .worksUntil(open.leaseUntil) }
                else {
                    let step = run?.steps.last?.text
                    line = .running(since: first ?? item.createdAt, step: step == "Gestartet" ? nil : step ?? job.progress)
                }
            }
            else if job.state == "waiting_for_answer" { line = .waitingForAnswer }
            else if job.state == "queued" { line = planned[job.taskID].map(Line.planned) ?? .queued }
            else if job.state == "failed" { line = .failed(at: last) }
            else if job.state == "cancelled" { line = .cancelled(at: last) }
            else {
                line = .finished(at: last, minutes: first.flatMap { f in last.map { max(1, Int($0.timeIntervalSince(f) / 60)) } },
                                 review: job.state == "awaiting_review")
            }
            let row = Row(id: job.id, taskID: job.taskID, projectID: job.projectID, title: item.taskTitle,
                          project: item.projectName, state: job.state, line: line, cancel: cancel,
                          canCancel: cancel == .none && (active || job.state == "queued" || unclear),
                          runID: open?.runID, steps: run?.steps ?? [])
            if cancel == .cancelling || unclear || job.state == "running" || job.state == "claimed" { running.append(row) }
            else if job.state == "waiting_for_answer" { waiting.append(row) }
            else if job.state == "queued" { queued.append(row) }
            else if job.state == "failed" || job.state == "cancelled" { stopped.append(row) }
            else { finished.append(row) }
        }
    }
}

/// „Prüfbefehl“ as typed: split into program and arguments without ever starting a shell.
public enum ThisMacCommand {
    /// Nil for an open quote or a line that starts with an option.
    public static func split(_ line: String) -> [String]? {
        var words: [String] = [], word = "", started = false
        var quote: Character?, escaped = false
        for c in line {
            if escaped { word.append(c); escaped = false }
            else if c == "\\", quote != "'" { escaped = true; started = true }
            else if let open = quote { if c == open { quote = nil } else { word.append(c) } }
            else if c == "'" || c == "\"" { quote = c; started = true }
            else if c.isWhitespace { if started { words.append(word); word = ""; started = false } }
            else { word.append(c); started = true }
        }
        guard quote == nil, !escaped else { return nil }
        if started { words.append(word) }
        return words.first?.hasPrefix("-") == true ? nil : words
    }

    public static func join(_ argv: [String]) -> String {
        argv.map { word in
            if !word.isEmpty, !word.contains(where: { $0.isWhitespace || "\"'\\".contains($0) }) { return word }
            if !word.contains("'") { return "'\(word)'" }
            return "\"" + word.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }.joined(separator: " ")
    }
}
