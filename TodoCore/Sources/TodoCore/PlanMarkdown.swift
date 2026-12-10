import Foundation

/// Splits the Markdown plan of a card (contract pipeline 1.0.0) into the few block kinds the detail shows: headings, bullet and
/// numbered lists, fenced code and paragraphs. Inline formatting (bold, code, links) stays in the text for the view's Markdown
/// parser. Nothing is dropped: whatever is not recognised becomes a paragraph.
public enum PlanBlock: Sendable, Equatable {
    case heading(level: Int, text: String)
    case bullet(text: String, indent: Int)
    case numbered(number: String, text: String, indent: Int = 0)
    case code(String)
    case table(header: [String], rows: [[String]])
    case quote(String)
    case rule
    case paragraph(String)
}

public enum PlanMarkdown {
    /// `keepLineBreaks`: chat answers put every line on its own, a plan body joins them to flowing text.
    public static func blocks(_ markdown: String, keepLineBreaks: Bool = false) -> [PlanBlock] {
        var blocks: [PlanBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))); paragraph = [] }
        }

        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let open = code { blocks.append(.code(open.joined(separator: "\n"))); code = nil }
                else { flushParagraph(); code = [] }
                continue
            }
            if code != nil { code?.append(raw); continue }
            if line.isEmpty { flushParagraph(); continue }
            if let (level, text) = heading(line) { flushParagraph(); blocks.append(.heading(level: level, text: text)); continue }
            if let text = bulletText(line) { flushParagraph(); blocks.append(.bullet(text: text, indent: indent(of: raw))); continue }
            if let (number, text) = numberedText(line) { flushParagraph(); blocks.append(.numbered(number: number, text: text)); continue }
            paragraph.append(line)
        }
        flushParagraph()
        if let open = code { blocks.append(.code(open.joined(separator: "\n"))) }
        return blocks
    }

    private static func heading(_ line: String) -> (Int, String)? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        let text = line.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (hashes, text)
    }

    private static func bulletText(_ line: String) -> String? {
        guard let first = line.first, "-*+".contains(first), line.dropFirst().first == " " else { return nil }
        let text = line.dropFirst().trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    private static func numberedText(_ line: String) -> (String, String)? {
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let mark = rest.first, ".)".contains(mark), rest.dropFirst().first == " " else { return nil }
        let text = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (String(digits), text)
    }

    /// Two spaces or one tab per level.
    private static func indent(of raw: String) -> Int {
        var width = 0
        for ch in raw { if ch == " " { width += 1 } else if ch == "\t" { width += 2 } else { break } }
        return width / 2
    }
}

// MARK: Inline

/// One word or reference of an inline text, for the view that wraps words around reference chips.
public enum MarkdownPiece: Sendable, Equatable {
    case word(AttributedString)
    case lineBreak
    case card(title: String, id: String)
    case person(name: String)
}

/// Agents write questions, reviews, progress notes, comments and assistant answers in Markdown. SwiftUI's `Text` only renders
/// inline Markdown from a literal, so dynamic strings were shown raw ("**fett**", "# Ziele"). This renders inline Markdown
/// (bold, italic, code, links), keeps line breaks and turns `#` headings into bold lines; list markers stay as text.
public enum MarkdownFormat {
    public static func attributed(_ source: String) -> AttributedString {
        let lines = source.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.drop { $0 == " " }
            guard trimmed.hasPrefix("#") else { return line }
            let hashes = trimmed.prefix { $0 == "#" }
            let rest = trimmed.dropFirst(hashes.count)
            guard hashes.count <= 6, rest.hasPrefix(" ") else { return line }
            let heading = rest.trimmingCharacters(in: .whitespaces)
            return heading.isEmpty ? line : "**\(heading)**"
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        return (try? AttributedString(markdown: lines.joined(separator: "\n"), options: options)) ?? AttributedString(source)
    }

    public static func pieces(_ source: String) -> [MarkdownPiece] { [] }
}
