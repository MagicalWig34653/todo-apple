import XCTest
@testable import TodoCore

/// "Mit mir geteilt" needs to know whose project it is (card FB8F2DDA).
final class ProjectOwnerTests: XCTestCase {
    private func decode(_ extra: String) throws -> Project {
        let json = #"{"id":"8D7100AF-0000-4000-8000-000000000001","name":"Vereinsfest","version":1\#(extra)}"#
        return try JSONDecoder().decode(Project.self, from: Data(json.utf8))
    }

    func testSharedProjectNamesItsOwner() throws {
        let shared = try decode(#","isOwner":false,"ownerName":"Bob""#)
        XCTAssertFalse(shared.isOwner)
        XCTAssertEqual(shared.ownerName, "Bob")
    }

    func testOlderServersMeanOwn() throws {
        XCTAssertTrue(try decode("").isOwner)
        XCTAssertNil(try decode("").ownerName)
    }
}
