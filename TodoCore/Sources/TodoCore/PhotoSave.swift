import Foundation
import Observation

public protocol PhotoLibraryAdding: Sendable {
    func requestAddAccess() async -> Bool
    func add(_ image: Data) async throws
}

public enum PhotoSaveState: Equatable, Sendable { case idle, saving, saved, denied, failed, cancelled }

/// Placeholder.
@MainActor @Observable
public final class PhotoSaveModel {
    public private(set) var state: PhotoSaveState = .idle

    public init(library: any PhotoLibraryAdding, linger: @escaping @Sendable (PhotoSaveState) -> Duration = { PhotoSaveModel.standardLinger($0) }) {}

    public nonisolated static func standardLinger(_ state: PhotoSaveState) -> Duration { .zero }
    public func save(_ image: Data) {}
    public func cancel() {}
    public func close() {}
}
