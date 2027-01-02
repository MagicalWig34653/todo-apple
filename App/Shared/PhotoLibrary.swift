#if os(iOS)
import Foundation
import os
import Photos
import TodoCore

enum PhotoLibrary {
    static var current: any PhotoLibraryAdding {
        #if DEBUG
        if let mode = ProcessInfo.processInfo.environment["TODO_DEBUG_PHOTO_SAVE"] { return DebugPhotoLibrary(mode: mode) }
        #endif
        return SystemPhotoLibrary()
    }

    /// `TODO_DEBUG_KEEP_SAVE_STATUS=1` (UI tests): the message stays, so a slow Mac can still measure it.
    static func linger(_ state: PhotoSaveState) -> Duration {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TODO_DEBUG_KEEP_SAVE_STATUS"] == "1" { return .seconds(600) }
        #endif
        return PhotoSaveModel.standardLinger(state)
    }
}

/// Add-only access: Todolino never reads the library.
struct SystemPhotoLibrary: PhotoLibraryAdding {
    func requestAddAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return status == .authorized || status == .limited
    }

    /// The original bytes, unchanged. A cancel that arrives before Photos runs the change block writes nothing.
    func add(_ image: Data) async throws {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let written = OSAllocatedUnfairLock(initialState: false)
        try await withTaskCancellationHandler {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                guard !cancelled.withLock({ $0 }) else { return }
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: image, options: nil)
                written.withLock { $0 = true }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        guard written.withLock({ $0 }) else { throw CancellationError() }
    }
}

#if DEBUG
/// `TODO_DEBUG_PHOTO_SAVE=fail|slow` (UI tests): the permission stays the real one; the write fails after a moment, or waits
/// before the real write, so the pending, failed and cancelled states can be seen.
private struct DebugPhotoLibrary: PhotoLibraryAdding {
    let mode: String
    private let system = SystemPhotoLibrary()

    func requestAddAccess() async -> Bool { await system.requestAddAccess() }

    func add(_ image: Data) async throws {
        if mode == "fail" {
            try await Task.sleep(for: .seconds(5))
            throw CocoaError(.fileWriteUnknown)
        }
        try await Task.sleep(for: .seconds(10))
        try await system.add(image)
    }
}
#endif
#endif
