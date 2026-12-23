import CryptoKit
import Foundation

/// The last server answers of one account, so a screen shows what it showed before while it asks again (card C5E985D4).
/// One cache per server and account; its folder is removed when that account signs out. It also keeps what the person has
/// dealt with (`settled`), so a remembered answer from before never brings an answered question back.
public final class ResponseCache: @unchecked Sendable {
    private let lock = NSLock()
    private let directory: URL?
    private var memory: [String: Data] = [:]
    private var settledKeys: Set<String> = []
    private var removed = false

    /// `directory` nil: memory only.
    public init(directory: URL? = nil) {
        self.directory = directory
        guard let directory else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: directory.appending(path: "settled.json")),
           let keys = try? JSONDecoder().decode(Set<String>.self, from: data) { settledKeys = keys }
    }

    private func file(_ key: String) -> URL? {
        directory?.appending(path: SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
    }

    public func data(for key: String) -> Data? {
        lock.withLock {
            if let hit = memory[key] { return hit }
            guard !removed, let file = file(key), let data = try? Data(contentsOf: file) else { return nil }
            memory[key] = data
            return data
        }
    }

    // ponytail: one file per request, never trimmed before sign-out; add a size limit if an account's folder grows large.
    public func store(_ data: Data, for key: String) {
        lock.withLock {
            guard !removed, memory[key] != data else { return }
            memory[key] = data
            if let file = file(key) { try? data.write(to: file, options: .atomic) }
        }
    }

    public var settled: Set<String> { lock.withLock { settledKeys } }

    public func setSettled(_ keys: Set<String>) {
        lock.withLock {
            guard !removed else { return }
            settledKeys = keys
            guard let directory, let data = try? JSONEncoder().encode(keys) else { return }
            try? data.write(to: directory.appending(path: "settled.json"), options: .atomic)
        }
    }

    /// Sign-out: nothing stays, and answers still on their way are not written back.
    public func remove() {
        lock.withLock {
            removed = true
            memory = [:]; settledKeys = []
            if let directory { try? FileManager.default.removeItem(at: directory) }
        }
    }
}
