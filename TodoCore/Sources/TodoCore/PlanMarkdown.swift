import Foundation

/// Splits Markdown (the plan of a card, contract pipeline 1.0.0; the assistant's answers) into the few block kinds the app
/// shows: headings, bullet and numbered lists, fenced code, tables, quotes, rules and paragraphs. Inline formatting (bold,
/// code, links) stays in the text for `MarkdownFormat`. Nothing is dropped: whatever is not recognised becomes a paragraph.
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
        var quote: [String] = []
        var code: [String]?
        // True right after a list item: an indented line then continues it.
        var inList = false

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: keepLineBreaks ? "\n" : " "))); paragraph = [] }
            if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))); quote = [] }
        }
        func add(_ block: PlanBlock, list: Bool = false) { flush(); blocks.append(block); inList = list }

        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var next = 0
        while next < lines.count {
            let raw = lines[next]
            next += 1
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let open = code { blocks.append(.code(open.joined(separator: "\n"))); code = nil }
                else { flush(); code = []; inList = false }
                continue
            }
            if code != nil { code?.append(raw); continue }
            if line.isEmpty { flush(); inList = false; continue }
            if line.hasPrefix(">") {
                if !paragraph.isEmpty { flush() }
                quote.append(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                inList = false
                continue
            }
            if line.contains("|"), next < lines.count, let columns = dividerColumns(lines[next]), cells(line).count == columns {
                var rows: [[String]] = []
                next += 1
                while next < lines.count, lines[next].contains("|") {
                    let row = cells(lines[next])
                    rows.append((0..<columns).map { $0 < row.count ? row[$0] : "" })
                    next += 1
                }
                add(.table(header: cells(line), rows: rows))
                continue
            }
            if let (level, text) = heading(line) { add(.heading(level: level, text: text)); continue }
            if isRule(line) { add(.rule); continue }
            if let text = bulletText(line) { add(.bullet(text: text, indent: indent(of: raw)), list: true); continue }
            if let (number, text) = numberedText(line) { add(.numbered(number: number, text: text, indent: indent(of: raw)), list: true); continue }
            if inList, indent(of: raw) > 0, let last = blocks.last {
                switch last {
                case .bullet(let text, let depth): blocks[blocks.count - 1] = .bullet(text: "\(text) \(line)", indent: depth); continue
                case .numbered(let number, let text, let depth): blocks[blocks.count - 1] = .numbered(number: number, text: "\(text) \(line)", indent: depth); continue
                default: break
                }
            }
            if !quote.isEmpty { flush() }
            inList = false
            paragraph.append(line)
        }
        flush()
        if let open = code { blocks.append(.code(open.joined(separator: "\n"))) }
        return blocks
    }

    /// `---`, `***`, `___`, also with blanks between.
    private static func isRule(_ line: String) -> Bool {
        let marks = line.filter { $0 != " " }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
        return marks.allSatisfy { $0 == first }
    }

    /// Number of columns of a table divider line (`|---|:--:|`), nil for any other line.
    private static func dividerColumns(_ raw: String) -> Int? {
        guard raw.contains("|") else { return nil }
        let parts = cells(raw)
        let valid = parts.allSatisfy { part in
            part.contains("-") && part.allSatisfy { $0 == "-" || $0 == ":" }
        }
        return valid ? parts.count : nil
    }

    /// Cells of a table line; outer pipes are optional, `\|` is a pipe inside a cell.
    private static func cells(_ raw: String) -> [String] {
        var line = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\|", with: "\u{0}")
        if line.hasPrefix("|") { line.removeFirst() }
        if line.hasSuffix("|") { line.removeLast() }
        return line.components(separatedBy: "|").map { $0.replacingOccurrences(of: "\u{0}", with: "|").trimmingCharacters(in: .whitespaces) }
    }

    private static func heading(_ line: String) -> (Int, String)? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        let text = line.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (hashes, text)
    }

    private static func bulletText(_ line: String) -> String? {
        guard let first = line.first, "-*+•".contains(first), line.dropFirst().first == " " else { return nil }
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
/// HTML stays text, images are never loaded and only web and mail links can be tapped.
public enum MarkdownFormat {
    private static let safeSchemes: Set<String> = ["http", "https", "mailto"]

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
        guard var text = try? AttributedString(markdown: lines.joined(separator: "\n"), options: options) else { return AttributedString(source) }
        for (link, range) in text.runs[\.link] {
            if let link, !safeSchemes.contains(link.scheme?.lowercased() ?? "") { text[range].link = nil }
        }
        for (image, range) in text.runs[\.imageURL] where image != nil { text[range].imageURL = nil }
        return text
    }

    /// Words, line breaks and reference chips (`#[Karte](task:…)`) of one inline text. The references are set aside before
    /// the Markdown parser runs, so bold or italic around them still works.
    public static func pieces(_ source: String) -> [MarkdownPiece] {
        let mark: Character = "\u{FFFC}"
        var references: [MarkdownPiece] = []
        let marked = ChatRefs.parse(source).map { segment -> String in
            switch segment {
            case .text(let t): return t.replacingOccurrences(of: String(mark), with: "")
            case .card(let title, let id): references.append(.card(title: title, id: id))
            case .user(let name, _): references.append(.person(name: name))
            }
            return String(mark)
        }.joined()
        let text = attributed(marked)
        var out: [MarkdownPiece] = []
        var used = 0
        var start = text.startIndex
        func word(to end: AttributedString.Index) {
            if start < end { out.append(.word(AttributedString(text[start..<end]))) }
        }
        var i = text.startIndex
        while i < text.endIndex {
            let character = text.characters[i]
            let after = text.characters.index(after: i)
            if character == " " || character == "\n" || character == mark {
                word(to: i)
                if character == "\n" { out.append(.lineBreak) }
                if character == mark, used < references.count { out.append(references[used]); used += 1 }
                start = after
            }
            i = after
        }
        word(to: text.endIndex)
        return out
    }
}
