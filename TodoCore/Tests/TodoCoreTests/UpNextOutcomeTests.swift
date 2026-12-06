import Foundation
import Testing
@testable import TodoCore

/// Nachforderung Build 40: the error state of "Als Nächstes" goes away when the answer comes (also an empty one), stays
/// when the request fails or breaks off, and a cancelled load (view left, pull given up) is no failure at all.
@Suite struct UpNextOutcomeTests {
    @Test func answerClearsTheErrorEvenWhenNothingIsNew() {
        // "Nichts Neues": the server answers with an empty list; that is an answer, not an error.
        #expect(UpNextOutcome.loaded.failed(previous: true) == false)
        #expect(UpNextOutcome.loaded.failed(previous: false) == false)
    }

    @Test func aFailedLoadShowsTheError() {
        #expect(UpNextOutcome.failed.failed(previous: false) == true)
        #expect(UpNextOutcome.failed.failed(previous: true) == true)
    }

    @Test func aBrokenOffRequestIsAFailureNotAnEmptyList() {
        for code in [URLError.networkConnectionLost, .timedOut, .notConnectedToInternet, .cannotConnectToHost] {
            #expect(UpNextOutcome(error: URLError(code)) == .failed, "\(code)")
        }
    }

    @Test func aCancelledLoadChangesNothing() {
        #expect(UpNextOutcome(error: CancellationError()) == .cancelled)
        #expect(UpNextOutcome(error: URLError(.cancelled)) == .cancelled)
        #expect(UpNextOutcome.cancelled.failed(previous: false) == false, "no error appears out of a cancel")
        #expect(UpNextOutcome.cancelled.failed(previous: true) == true, "an error that stands is not wiped by a cancel")
    }
}
