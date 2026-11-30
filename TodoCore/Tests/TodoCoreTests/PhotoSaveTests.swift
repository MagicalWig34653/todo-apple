import XCTest
@testable import TodoCore

/// States of "In Fotos sichern" (card 54B1B960): success, declined permission, failure and cancel are each visible and each
/// message goes away again.
@MainActor
final class PhotoSaveTests: XCTestCase {
    private let image = Data([1, 2, 3])

    /// A library the test steers: permission and write wait until the test releases them.
    private actor Library: PhotoLibraryAdding {
        private(set) var written: [Data] = []
        private(set) var asked = 0
        private var access = true
        private var failure = false
        private var holdAccess = false
        private var holdWrite = false
        private var ignoresCancel = false

        func configure(access: Bool = true, failure: Bool = false, holdAccess: Bool = false, holdWrite: Bool = false, ignoresCancel: Bool = false) {
            self.access = access; self.failure = failure; self.holdAccess = holdAccess; self.holdWrite = holdWrite; self.ignoresCancel = ignoresCancel
        }
        func release() { holdAccess = false; holdWrite = false }

        func requestAddAccess() async -> Bool {
            asked += 1
            // The system dialog does not end because the app's task was cancelled.
            while holdAccess { await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value }
            return access
        }

        func add(_ image: Data) async throws {
            while holdWrite {
                if ignoresCancel { await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value }
                else { try await Task.sleep(for: .milliseconds(5)) }
            }
            if failure { throw CocoaError(.fileWriteUnknown) }
            written.append(image)
        }
    }

    private let library = Library()

    private func model(linger: Duration = .milliseconds(150)) -> PhotoSaveModel {
        PhotoSaveModel(library: library, linger: { _ in linger })
    }

    private func wait(_ model: PhotoSaveModel, for state: PhotoSaveState, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<400 where model.state != state { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.state, state, file: file, line: line)
    }

    private func pause() async { try? await Task.sleep(for: .milliseconds(60)) }

    func testSuccessShowsSavingThenSavedThenNothing() async {
        await library.configure(holdWrite: true)
        let model = model()
        model.save(image)
        XCTAssertEqual(model.state, .saving)
        await pause()
        await library.release()
        await wait(model, for: .saved)
        let written = await library.written
        XCTAssertEqual(written, [image])
        await wait(model, for: .idle)
    }

    func testDeclinedPermissionIsShownAndNothingIsWritten() async {
        await library.configure(access: false)
        let model = model()
        model.save(image)
        await wait(model, for: .denied)
        let written = await library.written
        XCTAssertEqual(written, [])
        await wait(model, for: .idle)
    }

    func testFailureIsShownAndGoesAway() async {
        await library.configure(failure: true)
        let model = model()
        model.save(image)
        await wait(model, for: .failed)
        await wait(model, for: .idle)
    }

    func testCancelWhileWritingSaysNothingWasSaved() async {
        await library.configure(holdWrite: true)
        let model = model()
        model.save(image)
        await pause()
        model.cancel()
        await wait(model, for: .cancelled)
        await library.release()
        await pause()
        let written = await library.written
        XCTAssertEqual(written, [])
        await wait(model, for: .idle)
    }

    func testCancelWhileTheSystemAsksWritesNothing() async {
        await library.configure(holdAccess: true)
        let model = model()
        model.save(image)
        await pause()
        model.cancel()
        await library.release()
        await wait(model, for: .cancelled)
        let written = await library.written
        XCTAssertEqual(written, [])
    }

    /// Photos took the picture already: the message must say so, not "cancelled".
    func testCancelAfterTheWriteCannotBeStoppedReportsSaved() async {
        await library.configure(holdWrite: true, ignoresCancel: true)
        let model = model()
        model.save(image)
        await pause()
        model.cancel()
        await pause()
        await library.release()
        await wait(model, for: .saved)
    }

    func testASecondTapWhileSavingDoesNotSaveTwice() async {
        await library.configure(holdWrite: true)
        let model = model()
        model.save(image)
        model.save(image)
        await pause()
        await library.release()
        await wait(model, for: .saved)
        let written = await library.written
        let asked = await library.asked
        XCTAssertEqual(written.count, 1)
        XCTAssertEqual(asked, 1)
    }

    func testTheTimerOfAnOldMessageDoesNotRemoveTheNextOne() async {
        let model = model(linger: .milliseconds(300))
        model.save(image)
        await wait(model, for: .saved)
        try? await Task.sleep(for: .milliseconds(150))
        await library.configure(holdWrite: true)
        model.save(image)
        try? await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(model.state, .saving, "the first message's timer has passed")
        await library.release()
        await wait(model, for: .saved)
    }

    func testClosingTheViewerCancelsAndLeavesNoMessage() async {
        await library.configure(holdWrite: true)
        let model = model()
        model.save(image)
        await pause()
        model.close()
        XCTAssertEqual(model.state, .idle)
        await pause()
        await library.release()
        await pause()
        XCTAssertEqual(model.state, .idle)
        let written = await library.written
        XCTAssertEqual(written, [])
    }

    func testCancelWithoutARunningSaveDoesNothing() async {
        let model = model()
        model.cancel()
        XCTAssertEqual(model.state, .idle)
        model.save(image)
        await wait(model, for: .saved)
        model.cancel()
        XCTAssertEqual(model.state, .saved)
    }

    func testEveryMessageStaysLongEnoughToReadAndTheOnesToActOnLonger() {
        for state in [PhotoSaveState.saved, .cancelled, .failed, .denied] {
            XCTAssertGreaterThanOrEqual(PhotoSaveModel.standardLinger(state), .seconds(2), "\(state)")
        }
        XCTAssertGreaterThan(PhotoSaveModel.standardLinger(.failed), PhotoSaveModel.standardLinger(.saved))
        XCTAssertGreaterThan(PhotoSaveModel.standardLinger(.denied), PhotoSaveModel.standardLinger(.failed))
    }
}
