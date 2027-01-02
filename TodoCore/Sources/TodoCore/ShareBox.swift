import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: Share menu (card 2ED1127F): every share is stored in the app group first and sent afterwards

/// What the extension needs to know about the signed-in app; written by the app, removed on sign-out.
public struct ShareContext: Codable, Sendable, Equatable {
    public struct ProjectChoice: Codable, Sendable, Equatable, Identifiable {
        public let id: UUID
        public let name: String
        public let depth: Int
        public init(id: UUID, name: String, depth: Int) { self.id = id; self.name = name; self.depth = depth }
    }
    public let server: String
    public let userID: UUID
    public let projects: [ProjectChoice]
    /// Optional so a context written by an older app still reads.
    public var labels: [TaskLabel]?
    public init(server: String, userID: UUID, projects: [ProjectChoice], labels: [TaskLabel] = []) {
        self.server = server; self.userID = userID; self.projects = projects; self.labels = labels
    }
}

/// One shared thing on its way to the server. The task and mutation ids are fixed here, so a repeated send never
/// creates a second task.
public struct SharedItem: Codable, Sendable, Equatable, Identifiable {
    public struct File: Codable, Sendable, Equatable {
        public let name: String
        public let mediaType: String
        let stored: String
    }
    /// Why the server refused; nil while the item only waits for a connection.
    public enum Problem: String, Codable, Sendable { case refused, fileRefused }

    public let id: UUID
    public let createdAt: Date
    public var server: String
    /// nil: shared while nobody was signed in; only sent after `claim`.
    public var userID: UUID?
    /// nil: the inbox of the account, looked up when sending.
    public var projectID: UUID?
    public var title: String
    public var notes: String
    public var dueAt: Date?
    public var priority: Int
    /// Still to be set on the task.
    public var labelIDs: [UUID]?
    public var files: [File] = []
    public var taskCreated = false
    public var problem: Problem?
    var createMutationID = UUID()
    var planningMutationID = UUID()

    public init(id: UUID = UUID(), server: String, userID: UUID?, projectID: UUID?, title: String, notes: String = "",
                dueAt: Date? = nil, priority: Int = 0, createdAt: Date = Date()) {
        self.id = id; self.server = server; self.userID = userID; self.projectID = projectID
        self.title = title; self.notes = notes; self.dueAt = dueAt; self.priority = priority; self.createdAt = createdAt
    }
}

public enum ShareSendResult: Sendable, Equatable {
    case sent
    /// No connection, server down or session expired: stays and is sent later.
    case waiting
    /// The server said no: stays until the user moves or discards it.
    case rejected
    /// Belongs to another account or server, is being sent right now, or is gone.
    case skipped
}

/// One folder per share: `item.json` plus the files. App and extension use the same directory (app group).
public struct ShareBox: Sendable {
    public static let maxFiles = 10
    public static let inboxName = "Eingang"
    private let directory: URL

    public init(directory: URL) { self.directory = directory }

    private var contextURL: URL { directory.appending(path: "context.json") }
    private func folder(_ id: UUID) -> URL { directory.appending(path: id.uuidString, directoryHint: .isDirectory) }

    public func context() -> ShareContext? {
        (try? Data(contentsOf: contextURL)).flatMap { try? JSONDecoder().decode(ShareContext.self, from: $0) }
    }

    public func saveContext(_ context: ShareContext?) {
        guard let context else { try? FileManager.default.removeItem(at: contextURL); return }
        guard context != self.context() else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(context).write(to: contextURL, options: .atomic)
    }

    @discardableResult
    public func add(_ item: SharedItem, files: [(name: String, mediaType: String, data: Data)]) throws -> SharedItem {
        var item = item
        let target = folder(item.id)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for (index, file) in files.prefix(Self.maxFiles).enumerated() {
            let stored = "file-\(index)"
            try file.data.write(to: target.appending(path: stored), options: .atomic)
            item.files.append(.init(name: file.name, mediaType: file.mediaType, stored: stored))
        }
        try write(item)  // last: a folder without item.json is not an item yet
        return item
    }

    public func items() -> [SharedItem] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { UUID(uuidString: $0.lastPathComponent).flatMap(item) }.sorted { $0.createdAt < $1.createdAt }
    }

    public func item(_ id: UUID) -> SharedItem? {
        (try? Data(contentsOf: folder(id).appending(path: "item.json"))).flatMap { try? JSONDecoder().decode(SharedItem.self, from: $0) }
    }

    /// Items of this account that are not on the server yet, including those shared while signed out.
    public func waiting(server: String, userID: UUID) -> [SharedItem] {
        items().filter { $0.userID == nil || ($0.userID == userID && $0.server == server) }
    }

    public func data(of file: SharedItem.File, in item: SharedItem) throws -> Data {
        try Data(contentsOf: folder(item.id).appending(path: file.stored))
    }

    public func remove(_ id: UUID) { try? FileManager.default.removeItem(at: folder(id)) }

    public func removeAll(server: String, userID: UUID) {
        for item in items() where item.userID == userID && item.server == server { remove(item.id) }
    }

    /// The user confirmed that a share made while signed out goes to this account.
    public func claim(_ id: UUID, server: String, userID: UUID) throws {
        guard var item = item(id), item.userID == nil else { return }
        item.userID = userID; item.server = server
        try write(item)
    }

    /// New chance for a refused item in another project; nil: the inbox.
    public func move(_ id: UUID, to project: UUID?) throws {
        guard var item = item(id) else { return }
        item.projectID = project; item.problem = nil
        item.createMutationID = UUID(); item.planningMutationID = UUID()
        try write(item)
    }

    /// Sends the refused files once more.
    public func retry(_ id: UUID) throws {
        guard var item = item(id), item.problem == .fileRefused else { return }
        item.problem = nil
        try write(item)
    }

    private func write(_ item: SharedItem) throws {
        try JSONEncoder().encode(item).write(to: folder(item.id).appending(path: "item.json"), options: .atomic)
    }

    // MARK: Sending

    public func flush(client: APIClient, server: String, userID: UUID) async {
        for item in items() where item.problem == nil {
            _ = await send(item.id, client: client, server: server, userID: userID)
        }
    }

    /// `progress` reports "file 2 of 3" before each file.
    public func send(_ id: UUID, client: APIClient, server: String, userID: UUID,
                     progress: (@Sendable (Int, Int) -> Void)? = nil) async -> ShareSendResult {
        // App and extension never send the same item at the same time; the lock falls with the process.
        let descriptor = open(folder(id).appending(path: "lock").path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { return .skipped }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { return .skipped }
        guard var item = item(id), item.userID == userID, item.server == server else { return .skipped }
        guard item.problem == nil else { return .rejected }
        do {
            if !item.taskCreated {
                let project: UUID
                if let chosen = item.projectID {
                    project = chosen
                } else {
                    let all = try await client.projects()
                    guard let inbox = all.first(where: { $0.name == Self.inboxName }) ?? all.first else { return .waiting }
                    project = inbox.id
                }
                _ = try await client.applyMutation(SyncMutation(
                    mutationID: item.createMutationID, type: .taskCreate, id: item.id, projectID: project, title: item.title,
                    description: item.notes.isEmpty ? nil : item.notes))
                item.taskCreated = true
                try write(item)
            }
            if item.dueAt != nil || item.priority > 0 {
                _ = try await client.applyMutation(.planning(
                    taskID: item.id, PlanningData(dueAt: item.dueAt, priority: item.priority), mutationID: item.planningMutationID))
                item.dueAt = nil; item.priority = 0
                try write(item)
            }
            while let label = item.labelIDs?.first {
                // A label deleted in the meantime must not hold the task back.
                do { try await client.addLabel(label, toTask: item.id) } catch { guard Self.isFinal(error) else { throw error } }
                item.labelIDs?.removeFirst()
                try write(item)
            }
            if !item.files.isEmpty {
                // An earlier try may have got some files through before the connection broke off.
                var there = Set(try await client.attachments(taskID: item.id).filter { $0.status == "complete" }.map(\.checksum))
                var refused: [SharedItem.File] = []
                for (index, file) in item.files.enumerated() {
                    progress?(index + 1, item.files.count)
                    let data = try data(of: file, in: item)
                    guard there.insert(AttachmentRules.sha256Hex(data)).inserted else { continue }
                    do {
                        _ = try await client.uploadAttachment(taskID: item.id, filename: file.name, mediaType: file.mediaType, data: data)
                    } catch {
                        // One refused file does not stop the others.
                        guard Self.isFinal(error) else { throw error }
                        refused.append(file)
                    }
                }
                if !refused.isEmpty {
                    item.files = refused; item.problem = .fileRefused
                    try write(item)
                    return .rejected
                }
            }
            remove(item.id)
            return .sent
        } catch {
            guard Self.isFinal(error) else { return .waiting }
            item.problem = item.taskCreated ? .fileRefused : .refused
            try? write(item)
            return .rejected
        }
    }

    /// Only a clear "no" of the server stops the retries.
    private static func isFinal(_ error: any Error) -> Bool {
        switch error as? APIError {
        case .forbidden, .notFound, .invalidInput, .conflict, .versionConflict: true
        case .server(let status, _): (400..<500).contains(status) && status != 408 && status != 429
        default: false
        }
    }
}

/// What the other app handed over, before the user edits it.
public struct ShareDraft: Sendable, Equatable {
    /// The app words the counted titles itself.
    public enum Title: Sendable, Equatable { case text(String), photos(Int), files(Int) }

    public let title: Title
    public let notes: String
    public let isEmpty: Bool

    public init(pageTitle: String? = nil, url: URL? = nil, selection: String? = nil, text: String? = nil,
                files: [(name: String, mediaType: String)] = []) {
        func clean(_ value: String?) -> String? {
            value.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        let page = clean(pageTitle), selected = clean(selection), plain = clean(text)
        var body: [String] = []
        if let url { body.append(url.absoluteString) }
        for part in [selected, plain] { if let part, !body.contains(part) { body.append(part) } }
        notes = body.joined(separator: "\n\n")
        isEmpty = body.isEmpty && files.isEmpty && page == nil
        let firstLine = (plain ?? selected).flatMap { $0.split(whereSeparator: \.isNewline).first.map(String.init) }
        let photos = files.count { $0.mediaType.hasPrefix("image/") }
        if let page {
            title = .text(String(page.prefix(200)))
        } else if url == nil, let firstLine {
            title = .text(String(firstLine.prefix(200)))
        } else if let host = url?.host() {
            title = .text(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
        } else if photos == files.count, photos > 0 {
            title = .photos(photos)
        } else if files.count == 1 {
            title = .text((files[0].name as NSString).deletingPathExtension)
        } else if files.count > 1 {
            title = .files(files.count)
        } else {
            title = .text("")
        }
    }
}

/// Brings a shared file into a form the server takes.
public enum ShareFiles {
    public enum Result: Sendable, Equatable {
        case ready(name: String, mediaType: String, data: Data)
        case tooLarge(name: String)
        case unsupported(name: String)
    }

    public static func prepare(name: String, data: Data) -> Result {
        guard !data.isEmpty else { return .unsupported(name: name) }
        let type = AttachmentRules.sniffMediaType(data)
        if let type, data.count <= AttachmentRules.maxSize { return .ready(name: name, mediaType: type, data: data) }
        // Photos the server does not take as they are (HEIC, TIFF) and pictures that are too large: a smaller JPEG.
        if type.map({ $0.hasPrefix("image/") }) ?? isCameraPicture(data), let jpeg = jpeg(data) {
            return .ready(name: (name as NSString).deletingPathExtension + ".jpg", mediaType: "image/jpeg", data: jpeg)
        }
        guard data.count <= AttachmentRules.maxSize else { return .tooLarge(name: name) }
        return .ready(name: name, mediaType: AttachmentRules.anyFileType, data: data)
    }

    private static func isCameraPicture(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let id = CGImageSourceGetType(source),
              let type = UTType(id as String) else { return false }
        return [UTType.heic, .heif, .tiff].contains { type.conforms(to: $0) }
    }

    private static func jpeg(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        // Extensions have little memory: ImageIO scales while decoding.
        for side in [4096, 3072, 2048, 1536] {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
            let out = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            if CGImageDestinationFinalize(destination), out.length <= AttachmentRules.maxSize { return out as Data }
        }
        return nil
    }
}

extension ShareBox {
    /// The mailbox both the app and the extension see; nil without an app group (macOS, tests).
    public static func appGroup(bundle: Bundle = .main) -> ShareBox? {
        guard let group = bundle.object(forInfoDictionaryKey: "TodoAppGroup") as? String,
              let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return ShareBox(directory: url.appending(path: "Share", directoryHint: .isDirectory))
    }
}
