import XCTest

/// ITMS-90626 (card C54E83FB): App Store Connect warns when an intent the app supports has no example phrase in a
/// language. Every intent in `INIntentsSupported` needs 2+ examples in `AppIntentVocabulary.plist` for de and en.
final class SiriVocabularyTests: XCTestCase {
    private let app = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../App").standardized

    private func plist(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
    }

    func testEverySupportedIntentHasExamplesInEveryLanguage() throws {
        let info = try plist(app.appendingPathComponent("Config/Todo-iOS-Info.plist"))
        let intents = try XCTUnwrap(info["INIntentsSupported"] as? [String])
        XCTAssertFalse(intents.isEmpty)
        for language in ["de", "en"] {
            let url = app.appendingPathComponent("Shared/\(language).lproj/AppIntentVocabulary.plist")
            let vocabulary = try plist(url)
            let phrases = try XCTUnwrap(vocabulary["IntentPhrases"] as? [[String: Any]], "\(language): IntentPhrases fehlt")
            for intent in intents {
                let entry = phrases.first { $0["IntentName"] as? String == intent }
                let examples = (entry?["IntentExamples"] as? [String]) ?? []
                XCTAssertGreaterThanOrEqual(examples.count, 2, "\(language): \(intent) braucht mindestens 2 IntentExamples")
            }
        }
    }
}
