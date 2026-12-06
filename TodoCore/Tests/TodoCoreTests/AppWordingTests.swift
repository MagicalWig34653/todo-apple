import XCTest

/// One destination, one name (card 1B8D2CE0, acceptance B2): the PWA says "Überblick" and "Aufgaben"; the old names
/// "Steuerzentrale" and "Planen" must not survive anywhere in the app's German texts.
final class AppWordingTests: XCTestCase {
    func testGermanTextsUseNoRetiredNames() throws {
        let url = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App/Shared/Localizable.xcstrings").standardized
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        var hits: [String] = []
        func values(_ node: Any) -> [String] {
            guard let dict = node as? [String: Any] else { return [] }
            return dict.flatMap { key, value in key == "value" ? [value as? String ?? ""] : values(value) }
        }
        for (key, entry) in strings where values(entry).contains(where: { $0.contains("Steuerzentrale") || $0.contains("in Planen") }) {
            hits.append(key)
        }
        XCTAssertFalse(strings.isEmpty)
        XCTAssertEqual(hits.sorted(), [])
    }
}
