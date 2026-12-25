import XCTest
@testable import TodoCore

/// Card 6B3F41C9: critical alerts for security alarms. The registration reports them only when this build has Apple's
/// approval, the person switched them on and iOS granted them.
final class CriticalAlertsTests: XCTestCase {
    func testReportedOnlyWhenApprovedSwitchedOnAndGranted() {
        for approved in [false, true] {
            for switchedOn in [false, true] {
                for granted in [false, true] {
                    XCTAssertEqual(CriticalAlerts.registrationValue(approvedBuild: approved, switchedOn: switchedOn, systemGranted: granted),
                                   approved && switchedOn && granted, "approved \(approved), on \(switchedOn), granted \(granted)")
                }
            }
        }
    }

    func testRegistrationPayloadCarriesCriticalAlerts() throws {
        func payload(_ registration: PushRegistration) throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(registration)) as? [String: Any])
        }
        let plain = PushRegistration(token: "ab", platform: .ios, environment: .sandbox, bundleId: "b")
        XCTAssertEqual(try payload(plain)["criticalAlerts"] as? Bool, false)
        let critical = PushRegistration(token: "ab", platform: .ios, environment: .sandbox, bundleId: "b", criticalAlerts: true)
        XCTAssertEqual(try payload(critical)["criticalAlerts"] as? Bool, true)
    }

    func testAChangedValueIsSentAgain() {
        var state = PushRegistrationState()
        let user = UUID()
        _ = state.received(token: Data(repeating: 1, count: 32))
        let off = state.pending(userID: user, criticalAlerts: false)!
        _ = state.registered(key: off, device: UUID(), previous: nil)
        XCTAssertNil(state.pending(userID: user, criticalAlerts: false))
        let on = state.pending(userID: user, criticalAlerts: true)
        XCTAssertNotNil(on)
        _ = state.registered(key: on!, device: UUID(), previous: nil)
        XCTAssertNotNil(state.pending(userID: user, criticalAlerts: false), "switching off registers again")
    }
}
