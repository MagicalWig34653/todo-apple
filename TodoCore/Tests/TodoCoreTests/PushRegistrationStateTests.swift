import XCTest
@testable import TodoCore

/// Device token, registration and error states of push without a real APNs key (card 9B691C3A).
final class PushRegistrationStateTests: XCTestCase {
    let user = UUID(), other = UUID()
    let tokenA = Data(repeating: 0xab, count: 32), tokenB = Data(repeating: 0xcd, count: 32)

    /// The pending key; a missing one fails the test instead of crashing the run.
    private func key(_ state: PushRegistrationState, line: UInt = #line) -> String {
        guard let key = state.pending(userID: user) else { XCTFail("nothing pending", line: line); return "" }
        return key
    }

    func testNewTokenMustReachTheServerOncePerAccount() {
        var state = PushRegistrationState()
        XCTAssertNil(state.pending(userID: user), "no token, nothing to send")
        XCTAssertTrue(state.received(token: tokenA))
        XCTAssertEqual(state.tokenHex, PushToken.hex(tokenA))
        guard let key = state.pending(userID: user) else { return XCTFail("new token to send") }
        _ = state.registered(key: key, device: UUID(), previous: nil)
        XCTAssertNil(state.pending(userID: user), "once per session and token")
        XCTAssertFalse(state.received(token: tokenA), "same token again: nothing new")
        XCTAssertNil(state.pending(userID: user))
        XCTAssertNotNil(state.pending(userID: other), "another account registers the same token for itself")
        XCTAssertTrue(state.received(token: tokenB), "a new token is new")
        XCTAssertNotNil(state.pending(userID: user), "and must reach the server again")
    }

    /// Bug: the system failed once (offline), the next foreground brings the same token again, but the hint
    /// "Das Gerät konnte sich nicht für Push registrieren" stayed for the whole session.
    func testSystemProblemGoesAwayWhenTheSameTokenArrivesAgain() {
        var state = PushRegistrationState()
        XCTAssertTrue(state.received(token: tokenA))
        _ = state.registered(key: key(state), device: UUID(), previous: nil)
        state.systemFailed()
        XCTAssertEqual(state.problem, .system)
        XCTAssertEqual(state.problem?.localizationKey, "push.error.system")
        XCTAssertFalse(state.received(token: tokenA))
        XCTAssertNil(state.problem, "the system delivered a token, so it works again")
    }

    func testServerProblemStaysUntilTheServerAccepts() {
        var state = PushRegistrationState()
        _ = state.received(token: tokenA)
        let key = key(state)
        XCTAssertEqual(state.failed(APIError.server(status: 500, reason: nil)), .problem(.server))
        XCTAssertEqual(state.problem?.localizationKey, "push.error.server")
        XCTAssertFalse(state.received(token: tokenA), "a token does not fix a server problem")
        XCTAssertEqual(state.problem, .server)
        XCTAssertEqual(state.pending(userID: user), key, "still to send")
        _ = state.registered(key: key, device: UUID(), previous: nil)
        XCTAssertNil(state.problem)
    }

    func testFailureKinds() {
        var state = PushRegistrationState()
        XCTAssertEqual(state.failed(APIError.notFound), .unavailable, "older server")
        XCTAssertNil(state.problem)
        XCTAssertEqual(state.failed(APIError.invalidInput(reason: "invalid_token")), .problem(.rejected))
        XCTAssertEqual(state.problem?.localizationKey, "push.error.rejected")
        XCTAssertEqual(state.failed(CancellationError()), .ignored)
        XCTAssertEqual(state.problem, .rejected, "a cancelled request changes nothing")
        XCTAssertEqual(state.failed(APIError.unauthorized(reason: nil)), .ignored, "the session ends anyway")
        XCTAssertEqual(state.failed(APIError.transport("offline")), .problem(.server))
    }

    /// Bug: a new token (reinstall of the backup, APNs rotation) registered a new device, the old one stayed on the server
    /// until APNs answered 410 for it.
    func testANewDeviceReplacesTheOldOneOfThisInstallation() {
        var state = PushRegistrationState()
        let old = UUID(), new = UUID()
        _ = state.received(token: tokenB)
        XCTAssertEqual(state.registered(key: key(state), device: new, previous: old), old, "revoke the old one")
        _ = state.received(token: tokenA)
        XCTAssertNil(state.registered(key: key(state), device: new, previous: new), "same device: keep it")
        _ = state.received(token: tokenB)
        XCTAssertNil(state.registered(key: key(state), device: new, previous: nil), "nothing stored")
    }

    func testSignOutForgetsTheRegistrationButKeepsTheToken() {
        var state = PushRegistrationState()
        _ = state.received(token: tokenA)
        _ = state.registered(key: key(state), device: UUID(), previous: nil)
        _ = state.failed(APIError.invalidInput(reason: nil))
        state.reset()
        XCTAssertNil(state.problem)
        XCTAssertEqual(state.tokenHex, PushToken.hex(tokenA), "the token belongs to the installation")
        XCTAssertNotNil(state.pending(userID: user), "the next sign-in registers again")
    }

    // MARK: Loading the preferences

    func testPrefsLoadFailureKinds() {
        XCTAssertEqual(PushPrefsLoadFailure(APIError.notFound), .unavailable)
        XCTAssertEqual(PushPrefsLoadFailure(APIError.transport("offline")), .retryable)
        XCTAssertEqual(PushPrefsLoadFailure(APIError.server(status: 503, reason: nil)), .retryable)
        XCTAssertEqual(PushPrefsLoadFailure(APIError.decoding("x")), .retryable)
        XCTAssertEqual(PushPrefsLoadFailure(CancellationError()), .ignored)
        XCTAssertEqual(PushPrefsLoadFailure(APIError.unauthorized(reason: nil)), .ignored)
    }

    /// Bug: the first load of the preferences failed (offline, server error) and the settings showed only the status,
    /// without a word and without a way to try again until the app came back to the foreground.
    func testRetryIsOfferedOnlyWhileNothingIsShown() {
        var load = PushPrefsLoadState()
        XCTAssertFalse(load.offersRetry)
        load.failed(APIError.transport("offline"), hasPrefs: false)
        XCTAssertTrue(load.offersRetry, "nothing to show: say so and offer to try again")
        load.loaded()
        XCTAssertFalse(load.offersRetry)
        load.failed(APIError.transport("offline"), hasPrefs: true)
        XCTAssertFalse(load.offersRetry, "earlier values stay on screen, push never blocks the app")
        load.failed(APIError.notFound, hasPrefs: false)
        XCTAssertFalse(load.offersRetry, "older server: push stays hidden")
        load.failed(APIError.server(status: 500, reason: nil), hasPrefs: false)
        XCTAssertTrue(load.offersRetry)
        load.failed(CancellationError(), hasPrefs: false)
        XCTAssertTrue(load.offersRetry, "a cancelled retry keeps the hint")
        load.reset()
        XCTAssertFalse(load.offersRetry, "sign-out")
    }
}
