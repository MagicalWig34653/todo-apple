import XCTest
@testable import TodoCore

/// Card F5347950: the assistant's answers are shown as Markdown (headings, lists, links, code, tables). Same parser as the
/// card plan (`PlanMarkdown`) and the same inline formatting as comments (`MarkdownFormat`).
final class AssistantMarkdownTests: XCTestCase {
    // MARK: Blocks

    func testTableWithHeaderAndRows() {
        let text = "Stand:\n| Karte | Stand |\n|---|:---:|\n| Mockups | offen |\n| Farben | **fertig** |\nDanach"
        XCTAssertEqual(PlanMarkdown.blocks(text), [
            .paragraph("Stand:"),
            .table(header: ["Karte", "Stand"], rows: [["Mockups", "offen"], ["Farben", "**fertig**"]]),
            .paragraph("Danach"),
        ])
    }

    func testTableWithoutOuterPipes() {
        XCTAssertEqual(PlanMarkdown.blocks("A | B\n--- | ---\n1 | 2"), [.table(header: ["A", "B"], rows: [["1", "2"]])])
    }

    func testTableRowsAreCutOrFilledToTheHeaderAndKeepEscapedPipes() {
        XCTAssertEqual(PlanMarkdown.blocks("| A | B |\n|---|---|\n| nur eins |\n| a \\| b | c | zu viel |"),
                       [.table(header: ["A", "B"], rows: [["nur eins", ""], ["a | b", "c"]])])
    }

    func testPipesWithoutDividerLineStayText() {
        XCTAssertEqual(PlanMarkdown.blocks("a | b"), [.paragraph("a | b")])
        XCTAssertEqual(PlanMarkdown.blocks("| a | b |\n| c | d |", keepLineBreaks: true), [.paragraph("| a | b |\n| c | d |")])
    }

    func testTableInsideCodeStaysCode() {
        XCTAssertEqual(PlanMarkdown.blocks("```\n| a |\n|---|\n```"), [.code("| a |\n|---|")])
    }

    func testQuoteAndRule() {
        XCTAssertEqual(PlanMarkdown.blocks("> erste\n> zweite\n\n---\n***\nEnde"),
                       [.quote("erste\nzweite"), .rule, .rule, .paragraph("Ende")])
    }

    func testChatAnswerKeepsItsLines() {
        XCTAssertEqual(PlanMarkdown.blocks("Zwei Punkte:\nerstens\nzweitens", keepLineBreaks: true),
                       [.paragraph("Zwei Punkte:\nerstens\nzweitens")])
    }

    func testDotBulletsAndIndentedNumbers() {
        XCTAssertEqual(PlanMarkdown.blocks("• eins\n1. zwei\n   1. innen"),
                       [.bullet(text: "eins", indent: 0), .numbered(number: "1", text: "zwei"), .numbered(number: "1", text: "innen", indent: 1)])
    }

    func testIndentedLineContinuesItsListItem() {
        XCTAssertEqual(PlanMarkdown.blocks("- Karte\n  nächster Schritt\n\nSchluss"),
                       [.bullet(text: "Karte nächster Schritt", indent: 0), .paragraph("Schluss")])
    }

    // MARK: Inline

    private func links(_ text: AttributedString) -> [String] { text.runs.compactMap { $0.link?.absoluteString } }

    func testWebAndMailLinksStay() {
        let text = MarkdownFormat.attributed("[Seite](https://example.com) [alt](http://example.com) [Mail](mailto:a@example.com)")
        XCTAssertEqual(links(text), ["https://example.com", "http://example.com", "mailto:a@example.com"])
    }

    func testUnsafeLinksAreNotTappable() {
        for url in ["javascript:alert(1)", "JavaScript:alert(1)", "data:text/html;base64,PHNjcmlwdD4=", "file:///etc/passwd",
                    "todolino://task/1", "tel:+49123", "shortcuts://run-shortcut?name=x", "/relativ", "example.com"] {
            let text = MarkdownFormat.attributed("[hier](\(url))")
            XCTAssertEqual(links(text), [], url)
            XCTAssertEqual(String(text.characters), "hier", "the words stay: \(url)")
        }
    }

    func testImagesAreNeverLoaded() {
        let text = MarkdownFormat.attributed("![Zählpixel](https://example.com/p.png)")
        XCTAssertTrue(text.runs.allSatisfy { $0.imageURL == nil })
    }

    func testHTMLIsShownAsTextNeverAsLink() {
        let text = MarkdownFormat.attributed("<a href=\"https://example.com\">klick</a> <script>alert(1)</script>")
        XCTAssertEqual(links(text), [])
        XCTAssertTrue(String(text.characters).contains("<script>"))
    }

    func testBoldItalicAndCodeLoseTheirMarks() {
        XCTAssertEqual(String(MarkdownFormat.attributed("**fett** *kursiv* `sichtbar()`").characters), "fett kursiv sichtbar()")
    }

    // MARK: Words and reference chips

    func testPiecesKeepFormattingAcrossAReference() {
        let id = "11111111-2222-3333-4444-555555555555"
        let pieces = MarkdownFormat.pieces("**siehe #[Farben](task:\(id)) bald**.\nEnde")
        let shown = pieces.map { piece -> String in
            switch piece {
            case .word(let word):
                let bold = word.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
                return bold ? "b:\(String(word.characters))" : String(word.characters)
            case .lineBreak: return "↵"
            case .card(let title, let card): return "#\(title) \(card)"
            case .person(let name): return "@\(name)"
            }
        }
        XCTAssertEqual(shown, ["b:siehe", "#Farben \(id)", "b:bald.", "↵", "Ende"], "a full stop stays at its word")
    }
}
