import SwiftUI
import TodoCore

// The app's one way to show Markdown: `MarkdownText` for a line or a short note, `MarkdownBlocks` for a whole answer with
// headings, lists, code and tables. Parsing and the link rules are in TodoCore (`PlanMarkdown`, `MarkdownFormat`).

/// `Text` for user or agent content that may contain Markdown.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }
    var body: some View { Text(MarkdownFormat.attributed(source)) }
}

/// A whole Markdown text, block by block: the assistant's answers.
struct MarkdownBlocks: View {
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(Array(PlanMarkdown.blocks(source, keepLineBreaks: true).enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block)
            }
        }
    }
}

struct MarkdownBlockView: View {
    let block: PlanBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            MarkdownInline(text: text, font: level == 1 ? .headline : .subheadline.weight(.bold))
                .padding(.top, Space.xs)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("markdown.heading")
        case .bullet(let text, let indent):
            item(indent: indent, text: text) { Text(verbatim: indent == 0 ? "•" : "◦").accessibilityHidden(true) }
        case .numbered(let number, let text, let indent):
            item(indent: indent, text: text) { Text(verbatim: "\(number).").monospacedDigit().foregroundStyle(Color.textSecondary) }
        case .code(let text):
            Text(verbatim: text).font(.footnote.monospaced()).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Space.s).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.hairline.opacity(0.35), in: RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
                .accessibilityIdentifier("markdown.code")
        case .table(let header, let rows):
            MarkdownTable(header: header, rows: rows)
        case .quote(let text):
            MarkdownInline(text: text, font: .subheadline)
                .foregroundStyle(Color.textSecondary)
                .padding(.leading, Space.m)
                .overlay(alignment: .leading) { Capsule().fill(Color.textSecondary.opacity(0.6)).frame(width: Space.xxs + 1) }
        case .rule:
            Divider()
        case .paragraph(let text):
            MarkdownInline(text: text, font: .subheadline)
        }
    }

    private func item<Mark: View>(indent: Int, text: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            mark()
            MarkdownInline(text: text, font: .subheadline)
        }
        .font(.subheadline)
        .padding(.leading, CGFloat(indent) * Space.l)
    }
}

/// Inline text of a block. With references (`#[Karte](task:…)`) the words wrap around tappable chips.
private struct MarkdownInline: View {
    let text: String
    let font: Font

    var body: some View {
        if ChatRefs.parse(text).contains(where: { if case .text = $0 { false } else { true } }) {
            ChatRefText(raw: text, markdown: true, font: font)
        } else {
            MarkdownText(text).font(font).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A table at its natural width; when that does not fit, it scrolls sideways. Long cells wrap in a column of fixed width.
private struct MarkdownTable: View {
    let header: [String]
    let rows: [[String]]
    @ScaledMetric(relativeTo: .footnote) private var wrapWidth: CGFloat = 170
    private static let longCell = 22

    var body: some View {
        // Narrower wrapping columns first: a three-column table then still fits a phone. Only wider ones scroll.
        ViewThatFits(in: .horizontal) {
            grid(wrapWidth)
            grid(wrapWidth * 0.7)
            ScrollView(.horizontal) { grid(wrapWidth).padding(.bottom, Space.m) }
                .scrollIndicators(.visible)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("markdown.table")
    }

    private func grid(_ width: CGFloat) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { column, text in cell(text, column: column, width: width, font: .footnote.weight(.bold)) }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, text in cell(text, column: column, width: width, font: .footnote) }
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).stroke(Color.textSecondary.opacity(0.4), lineWidth: 1))
    }

    /// One width per column: as soon as one of its cells is long, all of them get the wrapping width.
    private func cell(_ text: String, column: Int, width: CGFloat, font: Font) -> some View {
        let wraps = ([header] + rows).contains { column < $0.count && $0[column].count > Self.longCell }
        return MarkdownInline(text: text, font: font)
            .frame(width: wraps ? width : nil, alignment: .leading)
            .fixedSize(horizontal: !wraps, vertical: true)
            .padding(.horizontal, Space.s).padding(.vertical, Space.xs + Space.xxs)
    }
}

#Preview("Markdown light") { MarkdownPreview().preferredColorScheme(.light) }
#Preview("Markdown dark") { MarkdownPreview().preferredColorScheme(.dark) }
#Preview("Markdown accessibility5") { MarkdownPreview().dynamicTypeSize(.accessibility5) }

private struct MarkdownPreview: View {
    var body: some View {
        ScrollView {
            MarkdownBlocks(source: """
            ## Diese Woche
            **In Arbeit** und *bald fertig*, siehe [Anleitung](https://example.com) und `sichtbar()`.
            - Mockups fürs Handy
              - Farben prüfen
            1. Freigeben

            | Karte | Stand | Nächster Schritt |
            |---|---|---|
            | Mockups | offen | Bilder hell und dunkel ansehen |

            ```
            todo-runner status
            ```
            > Zitat
            """)
            .padding(Space.m)
        }
    }
}
