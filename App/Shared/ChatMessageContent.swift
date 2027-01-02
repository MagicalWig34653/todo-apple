import SwiftUI
import TodoCore

// MARK: Content of a message

/// What a message says, without its bubble: the text with `#` and `@` chips, or the files of an upload. The one rendering for
/// the card window (`ChatBubble`) and the chat tab (`ChatMessageBubble`, `ChatOutgoingRow`).
struct ChatMessageContent: View {
    let text: String
    /// Not nil: the entry of an upload; `text` is the file name then.
    var files: [CommentAttachment]? = nil
    /// The card window reads Markdown, the chat tab shows the text as typed.
    var markdown = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let files {
            VStack(alignment: .leading, spacing: Space.xs) {
                if files.isEmpty {
                    Label { Text(verbatim: text) } icon: { Image(systemName: "paperclip") }
                } else {
                    ForEach(files) { a in
                        Label { Text(verbatim: a.filename).lineLimit(typeSize.isAccessibilitySize ? nil : 2) } icon: {
                            Image(systemName: a.isImage ? "photo" : "doc.richtext")
                        }
                    }
                }
            }
            .font(.subheadline)
        } else {
            ChatRefText(raw: text, markdown: markdown)
        }
    }
}

/// Message text with `#` and `@` chips (outlined capsules, as in the mock-up) instead of tokens; a card chip opens the card.
struct ChatRefText: View {
    @Environment(AppModel.self) private var app
    let raw: String
    /// Assistant answers and the card window: bold, italic, code and links work too, around the chips as well.
    var markdown = false
    var font: Font = .subheadline
    /// Gap between two words of a line with chips: the width of a space, which the system's text is smaller on the Mac.
    @ScaledMetric(relativeTo: .subheadline) private var wordGap = ChatRefText.space
    #if os(macOS)
    private static let space: CGFloat = 3
    #else
    private static let space: CGFloat = 4
    #endif

    private enum Piece: Identifiable {
        case word(Int, AttributedString), lineBreak(Int), card(Int, title: String, id: UUID), person(Int, name: String)
        var id: Int {
            switch self { case .word(let i, _), .lineBreak(let i), .card(let i, _, _), .person(let i, _): i }
        }
    }

    private var pieces: [Piece] {
        var out: [Piece] = []
        func add(_ make: (Int) -> Piece) { out.append(make(out.count)) }
        func card(_ title: String, _ id: String) {
            if let uuid = UUID(uuidString: id) { add { .card($0, title: title, id: uuid) } } else { add { .word($0, AttributedString("# \(title)")) } }
        }
        if markdown {
            for piece in MarkdownFormat.pieces(raw) {
                switch piece {
                case .word(let w): add { .word($0, w) }
                case .lineBreak: add { .lineBreak($0) }
                case .card(let title, let id): card(title, id)
                case .person(let name): add { .person($0, name: name) }
                }
            }
            return out
        }
        for seg in ChatRefs.parse(raw) {
            switch seg {
            case .text(let t):
                let lines = t.components(separatedBy: "\n")
                for (n, line) in lines.enumerated() {
                    if n > 0 { add { .lineBreak($0) } }
                    for w in line.split(separator: " ", omittingEmptySubsequences: true) { add { .word($0, AttributedString(String(w))) } }
                }
            case .card(let title, let id): card(title, id)
            case .user(let name, _): add { .person($0, name: name) }
            }
        }
        return out
    }

    var body: some View {
        if ChatRefs.hasReferences(raw) { flow }
        else if markdown { MarkdownText(raw).font(font) }
        else { Text(verbatim: raw).font(font).textSelection(.enabled) }
    }

    private var cardIDs: [UUID] {
        pieces.compactMap { if case .card(_, _, let id) = $0 { id } else { nil } }
    }

    private var flow: some View {
        ChatFlowLayout(spacing: wordGap, lineSpacing: 4, centered: markdown) {
            ForEach(pieces) { piece in
                switch piece {
                case .word(_, let w):
                    // Punctuation sticks to what stands before it ("… Chip." without a gap).
                    Text(w).font(font).layoutValue(key: ChatGlue.self, value: w.characters.first.map { ".,;:!?)".contains($0) } ?? false)
                case .lineBreak: Color.clear.frame(width: 0, height: 0).layoutValue(key: ChatLineBreak.self, value: true)
                case .card(_, _, let id) where app.deniedCards.contains(id):
                    // Like the PWA: no title somebody else typed, and no link.
                    Text("chat.ref.denied").font(.footnote.weight(.semibold)).foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, Space.s).padding(.vertical, 3).frame(minHeight: 26)
                        .background(Color.textSecondary.opacity(0.12), in: Capsule())
                        .accessibilityIdentifier("chat.ref.denied")
                case .card(_, let title, let id):
                    Button { app.open(.task(taskID: id, projectID: app.tasks.first { $0.id == id }?.projectID)) } label: { chip("#", title) }
                        .buttonStyle(.plain).focusEffectDisabled().accessibilityLabel(Text(verbatim: title)).accessibilityHint(Text("chat.ref.hint"))
                        .accessibilityAddTraits(.isLink).accessibilityIdentifier("chat.ref.card")
                case .person(_, let name):
                    chip("@", name).accessibilityLabel(Text(verbatim: "@\(name)")).accessibilityIdentifier("chat.ref.person")
                }
            }
        }
        .task(id: cardIDs) { for id in cardIDs { await app.checkCardAccess(id) } }
    }

    @ViewBuilder private func chip(_ mark: String, _ title: String) -> some View {
        #if os(iOS)
        // The iPhone shows a card link as the web app does: grey, the mark right at the title.
        if PhoneLook.on, mark == "#" {
            Text(verbatim: "#\(title)").font(PWA.font(13, .semibold, relativeTo: .footnote)).foregroundStyle(PWA.text)
                .padding(.horizontal, 6).padding(.vertical, 3).frame(minHeight: 26)
                .background(PWA.muted.opacity(0.18), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            markedChip(mark, title)
        }
        #else
        markedChip(mark, title)
        #endif
    }

    private func markedChip(_ mark: String, _ title: String) -> some View {
        Text(verbatim: "\(mark) \(title)").font(.footnote.weight(.semibold)).foregroundStyle(Color.brandText)
            .padding(.horizontal, Space.s).padding(.vertical, 3).frame(minHeight: 26)
            .background(Color.brand.opacity(0.10), in: Capsule())
            .overlay(Capsule().inset(by: 0.5).stroke(Color.brand.opacity(0.55), lineWidth: 1))
    }
}

private struct ChatLineBreak: LayoutValueKey { static let defaultValue = false }
private struct ChatGlue: LayoutValueKey { static let defaultValue = false }

/// Words and chips left to right, wrapping at the proposed width; a `ChatLineBreak` view starts a new line.
struct ChatFlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    /// Centers every item in its line, so words sit level with the taller reference capsules.
    var centered = false

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0, lineStart = 0
        func centerLine() {
            guard centered else { return }
            for i in lineStart..<frames.count { frames[i].origin.y += (lineHeight - frames[i].height) / 2 }
        }
        for v in subviews {
            if v[ChatLineBreak.self] {
                centerLine()
                frames.append(CGRect(x: x, y: y, width: 0, height: 0))
                y += lineHeight + lineSpacing; x = 0; lineHeight = 0; lineStart = frames.count
                continue
            }
            var size = v.sizeThatFits(.unspecified)
            // A chip wider than the line (large text) wraps inside it instead of sticking out of the bubble.
            if size.width > width { size = v.sizeThatFits(ProposedViewSize(width: width, height: nil)); size.width = min(size.width, width) }
            if v[ChatGlue.self], x > 0 { x -= spacing - 1 }
            if x > 0, x + size.width > width + 0.5 { centerLine(); y += lineHeight + lineSpacing; x = 0; lineHeight = 0; lineStart = frames.count }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + spacing; lineHeight = max(lineHeight, size.height); maxX = max(maxX, x - spacing)
        }
        centerLine()
        return (frames, CGSize(width: maxX, height: y + lineHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let laidOut = arrange(bounds.width, subviews)
        for (v, f) in zip(subviews, laidOut.frames) {
            v.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading, proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }
}
