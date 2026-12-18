import Foundation

/// What one lease heartbeat returned.
struct LeaseBeat: Sendable {
    var leaseUntil: Date?
    var cancelled: Bool
}

/// The one lease rule of the voice and the assistant worker: renew the lease while the job runs; the job is lost when the
/// server fences us (or does not know it) or when no beat got through before the local deadline.
enum LeaseKeeper {
    /// Returns `lost` (or `cancelled` when the server cancelled), nil when this task was cancelled.
    static func keep<Outcome: Sendable>(
        deadline initial: Date, interval: Duration, now: @Sendable () -> Date, lost: Outcome, cancelled: Outcome?,
        beat: @Sendable () async throws -> LeaseBeat
    ) async -> Outcome? {
        var deadline = initial
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
            if Task.isCancelled { return nil }
            do {
                let result = try await beat()
                if result.cancelled, let cancelled { return cancelled }
                if let until = result.leaseUntil { deadline = until }
            } catch let error as RunnerServerError where error.isOwnershipLoss || error == .notFound {
                return lost
            } catch {
                if now() >= deadline { return lost }
            }
        }
        return nil
    }

    /// Runs `work` next to the lease; the first outcome wins and stops the other. The folder of the job may only go away
    /// after both have ended (the cancelled sibling may still hold a file open).
    static func supervise<Outcome: Sendable>(
        undelivered: Outcome, work: @escaping @Sendable () async -> Outcome?, lease: @escaping @Sendable () async -> Outcome?
    ) async -> Outcome {
        await withTaskGroup(of: Outcome?.self) { group in
            group.addTask { await work() }
            group.addTask { await lease() }
            var outcome = undelivered
            while let next = await group.next() {
                if let next { outcome = next; group.cancelAll(); break }
            }
            for await _ in group {}
            return outcome
        }
    }
}
