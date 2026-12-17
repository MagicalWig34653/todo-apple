import XCTest
@testable import TodoCore

/// Card 162EDA41: builds and tests of agents never touch the login keychain of the Mac's user.
final class SessionStoreTests: XCTestCase {
    #if DEBUG && os(macOS)
    func testADebugBuildOnTheMacKeepsTheSessionInMemory() throws {
        let store = SessionStores.forServer("https://debug.invalid")
        XCTAssertTrue(store is InMemoryTokenStore, "a debug build would read the login keychain")
        try store.save("t")
        XCTAssertEqual(try SessionStores.forServer("https://debug.invalid").load(), "t", "one store per server")
        XCTAssertNil(try SessionStores.forServer("https://other.invalid").load())
    }
    #endif

    /// The app gets its store from `SessionStores` only, so the Debug rule cannot be bypassed.
    func testTheAppNeverBuildsAKeychainStoreItself() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App").standardized
        let files = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        let hits = try files.filter { try String(contentsOf: $0, encoding: .utf8).contains("KeychainTokenStore(") }
        XCTAssertEqual(hits.map(\.lastPathComponent).sorted(), [])
    }
}
