import XCTest
@testable import TodoCore

/// Card 6B3F41C9: the app has to know an alarm after the notification was tapped.
final class SecurityAlarmDecodingTests: XCTestCase {
    func testQuestionBriefKeepsTheAlarmMark() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","prompt":"Was that you?","options":[],"blocking":true,"askedByType":"Integration"ALARM}"#
        let decode = { (extra: String) in try JSONDecoder().decode(QuestionBrief.self, from: Data(json.replacingOccurrences(of: "ALARM", with: extra).utf8)) }
        XCTAssertEqual(try decode(#","alarm":true"#).alarm, true)
        XCTAssertNil(try decode("").alarm, "older servers send no mark")
    }
}
