import Foundation
import Testing
@testable import TodoRunner

/// The one lease rule behind the voice and the assistant worker.
@Suite struct LeaseKeeperTests {
    private final class Beats: @unchecked Sendable {
        private let lock = NSLock(); private var queue: [Result<LeaseBeat, Error>]
        init(_ queue: [Result<LeaseBeat, Error>]) { self.queue = queue }
        func next() throws -> LeaseBeat {
            lock.lock(); defer { lock.unlock() }
            return try (queue.isEmpty ? .success(LeaseBeat(leaseUntil: nil, cancelled: false)) : queue.removeFirst()).get()
        }
    }
    private func run(_ beats: [Result<LeaseBeat, Error>], deadline: Date = Date().addingTimeInterval(60), cancelled: String? = "cancelled") async -> String? {
        let source = Beats(beats)
        return await LeaseKeeper.keep(deadline: deadline, interval: .milliseconds(5), now: { Date() },
                                      lost: "lost", cancelled: cancelled) { try source.next() }
    }

    @Test func ownershipLossAndUnknownJobLoseTheLease() async {
        #expect(await run([.failure(RunnerServerError.conflict("x"))]) == "lost")
        #expect(await run([.failure(RunnerServerError.notFound)]) == "lost")
    }
    @Test func cancelFlagEndsWithCancelled() async {
        #expect(await run([.success(LeaseBeat(leaseUntil: nil, cancelled: true))]) == "cancelled")
    }
    @Test func transientErrorsOnlyLoseTheLeaseAfterTheDeadline() async {
        #expect(await run([.failure(RunnerServerError.transport("x"))], deadline: Date().addingTimeInterval(-1)) == "lost")
        let source = Beats([.failure(RunnerServerError.transport("x")), .failure(RunnerServerError.transport("x"))])
        let task = Task { await LeaseKeeper.keep(deadline: Date().addingTimeInterval(60), interval: .milliseconds(5), now: { Date() }, lost: "lost", cancelled: Optional<String>.none) { try source.next() } }
        try? await Task.sleep(for: .milliseconds(80)); task.cancel()
        #expect(await task.value == nil)
    }
}
