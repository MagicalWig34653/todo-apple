import Foundation

/// Requests of the person at this Mac to the (possibly running) runner. Plain files in the state folder,
/// so a second `todo-runner` process can write them while the runner holds its single-writer lock.
public struct LocalControl: Sendable {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    private var pauseFile: URL { directory.appendingPathComponent("paused") }
    private var cancelFolder: URL { directory.appendingPathComponent("cancel", isDirectory: true) }

    /// Set while the intake of new jobs is paused. Runs that already started work to their end.
    public var pausedSince: Date? {
        guard FileManager.default.fileExists(atPath: pauseFile.path) else { return nil }
        let text = (try? String(contentsOf: pauseFile, encoding: .utf8)) ?? ""
        // An unreadable date still means paused (the person asked for it).
        return TimeInterval(text).map { Date(timeIntervalSince1970: $0) } ?? Date.distantPast
    }

    public func pause(now: Date = Date()) throws {
        guard pausedSince == nil else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try LocalStateStore.write(Data(String(Int(now.timeIntervalSince1970)).utf8), to: pauseFile)
    }

    public func resume() throws {
        if FileManager.default.fileExists(atPath: pauseFile.path) { try FileManager.default.removeItem(at: pauseFile) }
    }

    public func requestCancel(_ runID: UUID) throws {
        try FileManager.default.createDirectory(at: cancelFolder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try LocalStateStore.write(Data(), to: cancelFolder.appendingPathComponent(runID.uuidString.lowercased()))
    }

    public func cancelRequests() -> [UUID] {
        ((try? FileManager.default.contentsOfDirectory(atPath: cancelFolder.path)) ?? []).compactMap(UUID.init(uuidString:))
    }

    public func clearCancel(_ runID: UUID) {
        try? FileManager.default.removeItem(at: cancelFolder.appendingPathComponent(runID.uuidString.lowercased()))
    }
}

// MARK: JSON for the apps (`status --json`, `bindings --json`, `doctor --json`)

struct StatusReport: Encodable {
    struct RunReport: Encodable {
        var runID, jobID, taskID, projectID, bindingID: String
        var phase: String
        var folder: String
        var note: String
        var leaseUntil: Date
        var steps: [RunStep]
    }
    var paired: Bool
    var server: String?
    var deviceID: String?
    var pausedSince: Date?
    var runs: [RunReport]
}

struct BindingReport: Encodable {
    var id, projectID, repositoryKey, label: String
    var folder: String?
    var validation: String?
}
