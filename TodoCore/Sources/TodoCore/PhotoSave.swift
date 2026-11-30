import Foundation
import Observation

// MARK: "In Fotos sichern"

/// Add-only access to the photo library; the app's implementation uses Photos, tests steer their own.
public protocol PhotoLibraryAdding: Sendable {
    /// Asks for add-only access (the system asks once); false when the person declined or the system forbids it.
    func requestAddAccess() async -> Bool
    /// Adds the image. Throws `CancellationError` when the task was cancelled before anything was written.
    func add(_ image: Data) async throws
}

public enum PhotoSaveState: Equatable, Sendable { case idle, saving, saved, denied, failed, cancelled }

/// One viewer's save button: `saving` until the library answers, then a message that goes away by itself.
@MainActor @Observable
public final class PhotoSaveModel {
    public private(set) var state: PhotoSaveState = .idle
    @ObservationIgnored private let library: any PhotoLibraryAdding
    @ObservationIgnored private let linger: @Sendable (PhotoSaveState) -> Duration
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var fade: Task<Void, Never>?
    @ObservationIgnored private var run = 0

    public init(library: any PhotoLibraryAdding, linger: @escaping @Sendable (PhotoSaveState) -> Duration = { PhotoSaveModel.standardLinger($0) }) {
        self.library = library
        self.linger = linger
    }

    /// How long a message stays. Longer where there is something to read or to do.
    public nonisolated static func standardLinger(_ state: PhotoSaveState) -> Duration {
        switch state {
        case .denied: .seconds(8)
        case .failed: .seconds(5)
        case .saved, .cancelled: .seconds(2.5)
        case .idle, .saving: .zero
        }
    }

    public func save(_ image: Data) {
        guard state != .saving else { return }
        fade?.cancel()
        state = .saving
        run += 1
        let current = run, library = library
        work = Task { [weak self] in
            let result = await Self.write(image, to: library)
            guard let self, self.run == current else { return }
            self.show(result)
        }
    }

    /// Asks the running save to stop. The state afterwards says what really happened.
    public func cancel() {
        guard state == .saving else { return }
        work?.cancel()
    }

    /// The viewer goes away: stop what can be stopped and leave no message behind.
    public func close() {
        run += 1
        work?.cancel()
        fade?.cancel()
        state = .idle
    }

    private func show(_ result: PhotoSaveState) {
        state = result
        let duration = linger(result)
        fade = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.state = .idle
        }
    }

    private nonisolated static func write(_ image: Data, to library: any PhotoLibraryAdding) async -> PhotoSaveState {
        do {
            let allowed = await library.requestAddAccess()
            try Task.checkCancellation()
            guard allowed else { return .denied }
            try await library.add(image)
            return .saved
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed
        }
    }
}
