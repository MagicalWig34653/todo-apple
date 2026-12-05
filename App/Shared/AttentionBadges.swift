import SwiftUI
import TodoCore

/// Sidebar mark for open questions and reviews (card 652BCAD4): a filled red part with a warning octagon only for the
/// blocking ones, a quiet outlined part for the rest. `total` is the "Für dich" row: it counts more than questions and
/// reviews of one project, so its quiet part carries no kind symbol.
struct AttentionBadges: View {
    let mark: AttentionMark
    var total = false
    var selected = false

    private var cap: Int { total ? 99 : 9 }

    var body: some View {
        HStack(spacing: Space.xs / 2) {
            if mark.blocking > 0 {
                part(mark.blocking, symbols: ["exclamationmark.octagon.fill"])
                    .foregroundStyle(selected ? Color.brand : Color.white)
                    .background(selected ? Color.white : Color.attentionBlocking, in: Capsule())
            }
            if mark.open > 0 {
                part(mark.open, symbols: total ? [] : symbols)
                    .foregroundStyle(selected ? Color.onBrand : Color.tileBlue)
                    .overlay(Capsule().strokeBorder(selected ? Color.onBrand : Color.tileBlue, lineWidth: 1))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.words(mark, total: total)))
    }

    private var symbols: [String] {
        switch mark.openKind {
        case .question: ["questionmark.bubble"]
        case .review: ["checkmark.rectangle"]
        case .mixed: ["questionmark.bubble", "checkmark.rectangle"]
        }
    }

    private func part(_ n: Int, symbols: [String]) -> some View {
        HStack(spacing: 2) {
            ForEach(symbols, id: \.self) { Image(systemName: $0) }
            Text(verbatim: AttentionMark.capped(n, max: cap)).monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 6).padding(.vertical, 2)
    }

    /// Spoken and tooltip words, with the exact numbers.
    static func words(_ m: AttentionMark, total: Bool) -> String {
        if total {
            return m.blocking > 0 ? String(localized: "attention.allBlocking \(m.count) \(m.blocking)") : String(localized: "attention.all \(m.count)")
        }
        return m.blocking > 0 ? String(localized: "attention.blocking \(m.count) \(m.blocking)") : String(localized: "attention.open \(m.count)")
    }
}

extension Color {
    /// Dark enough for white text in both appearances.
    static let attentionBlocking = Color(red: 0.76, green: 0.13, blue: 0.11)
}

#if DEBUG
private struct AttentionPreview: View {
    var body: some View {
        List {
            AttentionBadges(mark: AttentionMark(count: 3, blocking: 1, reviews: 1))
            AttentionBadges(mark: AttentionMark(count: 2, reviews: 2))
            AttentionBadges(mark: AttentionMark(count: 120, blocking: 12), total: true)
        }
    }
}
#Preview("Markierung light") { AttentionPreview().preferredColorScheme(.light) }
#Preview("Markierung dark") { AttentionPreview().preferredColorScheme(.dark) }
#Preview("Markierung accessibility5") { AttentionPreview().dynamicTypeSize(.accessibility5) }
#endif
