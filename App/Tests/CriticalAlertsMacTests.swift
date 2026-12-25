import XCTest
import TodoCore
@testable import TodoApp

/// Card 6B3F41C9: the switch logic of the push coordinator. The switch itself exists on iOS only; the logic is shared.
@MainActor
final class CriticalAlertsMacTests: XCTestCase {
    private let push = PushCoordinator.shared
    private var system: SpyPushSystem!

    override func setUp() async throws {
        UserDefaults.standard.removeObject(forKey: "push.criticalAlerts")
        system = SpyPushSystem()
        system.status = .authorized
        push.system = system
    }

    override func tearDown() async throws {
        system.criticalGranted = false
        await push.refreshAuthorization()
        push.criticalAlertsApproved = false
        push.system = SystemPush()
        UserDefaults.standard.removeObject(forKey: "push.criticalAlerts")
    }

    func testBuildWithoutApprovalNeverAsks() async {
        push.criticalAlertsApproved = false
        system.criticalAnswer = true
        await push.setCriticalAlerts(true, client: nil, userID: nil)
        XCTAssertEqual(system.criticalRequests, 0)
        XCTAssertFalse(push.criticalAlertsOn)
    }

    func testGrantedSwitchStaysOnUntilIOSTakesItBack() async {
        push.criticalAlertsApproved = true
        system.criticalAnswer = true
        await push.setCriticalAlerts(true, client: nil, userID: nil)
        XCTAssertTrue(push.criticalAlertsOn)
        XCTAssertFalse(push.criticalAlertsRefused)
        system.criticalGranted = false
        await push.refreshAuthorization()
        XCTAssertFalse(push.criticalAlertsOn)
        XCTAssertTrue(push.criticalAlertsRefused)
    }

    func testRefusalSwitchesBackOff() async {
        push.criticalAlertsApproved = true
        system.criticalAnswer = false
        await push.setCriticalAlerts(true, client: nil, userID: nil)
        XCTAssertEqual(system.criticalRequests, 1)
        XCTAssertFalse(push.criticalAlertsOn)
        XCTAssertTrue(push.criticalAlertsRefused)
    }
}
