import SwiftUI
import TodoCore

/// Sidebar mark for open questions and reviews (card 652BCAD4): a filled red part with a warning octagon only for the
/// blocking ones, a quiet outlined part for the rest. `total` is the "Für dich" row: it counts more than questions and
/// reviews of one project, so its quiet part carries no kind symbol.
struct AttentionBadges: View {
    /// The one symbol for a waiting review, in the sidebar and on "Für dich".
    static let reviewSymbol = "checkmark.seal"

    let mark: AttentionMark
    var total = false

    private var cap: Int { total ? 99 : 9 }

    var body: some View {
        HStack(spacing: Space.xs / 2) {
            if mark.blocking > 0 {
                part(mark.blocking, symbols: ["exclamationmark.octagon.fill"])
                    .foregroundStyle(Color.white)
                    .background(Color.attentionBlocking, in: Capsule())
            }
            if mark.open > 0 {
                quiet(mark.open, symbols: total ? [] : symbols)
            }
            // Deploys have their own part; the total of "Für dich" counts them with the rest.
            if mark.deploys > 0 {
                quiet(mark.deploys, symbols: total ? [] : [WaitingDeploysSection.symbol])
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.words(mark, total: total)))
    }

    private func quiet(_ n: Int, symbols: [String]) -> some View {
        part(n, symbols: symbols)
            .foregroundStyle(Color.attentionQuiet)
            .overlay(Capsule(style: .circular).strokeBorder(Color.attentionQuiet, lineWidth: 1))
    }

    private var symbols: [String] {
        switch mark.openKind {
        case .question: ["questionmark.bubble"]
        case .review: [Self.reviewSymbol]
        case .mixed: ["questionmark.bubble", Self.reviewSymbol]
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
    static let attentionBlocking = Color(rgb: AttentionPalette.blockingFill)
    /// Text and outline of the quiet part: 4.5:1 or more in light, dark and increased contrast (`AttentionStyleTests`).
    static let attentionQuiet: Color = {
        #if os(iOS)
        Color(uiColor: UIColor { t in
            let high = t.accessibilityContrast == .high
            let dark = t.userInterfaceStyle == .dark
            return UIColor(Color(rgb: dark ? (high ? AttentionPalette.quietDarkHighContrast : AttentionPalette.quietDark)
                                           : (high ? AttentionPalette.quietLightHighContrast : AttentionPalette.quietLight)))
        })
        #else
        Color(nsColor: NSColor(name: nil) { a in
            let match = a.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
            let value: UInt32 = switch match {
            case .darkAqua?: AttentionPalette.quietDark
            case .accessibilityHighContrastAqua?: AttentionPalette.quietLightHighContrast
            case .accessibilityHighContrastDarkAqua?: AttentionPalette.quietDarkHighContrast
            default: AttentionPalette.quietLight
            }
            return NSColor(Color(rgb: value))
        })
        #endif
    }()

    /// Ground of the selected sidebar row (`SidebarSelectionStyleTests`).
    static let sidebarSelected: Color = {
        #if os(iOS)
        Color(uiColor: UIColor { UIColor(Color(rgb: $0.userInterfaceStyle == .dark ? AttentionPalette.selectedDark : AttentionPalette.selectedLight)) })
        #else
        Color(nsColor: NSColor(name: nil) { a in
            let dark = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(rgb: dark ? AttentionPalette.selectedDark : AttentionPalette.selectedLight))
        })
        #endif
    }()

    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

#if os(iOS)
/// SwiftUI draws every tab badge red; the colour per tab is only settable on the UIKit item. Text stays SwiftUI's.
struct TabBadgeColors: UIViewRepresentable {
    /// Badge colour by tab index; tabs not named keep the system's.
    let colors: [Int: Color]
    var text: Color
    /// Changes whenever SwiftUI may have rebuilt the items.
    let refresh: String

    /// Called at launch: items created later already have the colour, so no badge is red for the first frames.
    static func primeAppearance() {
        let item = UITabBarItem.appearance()
        item.badgeColor = UIColor(Color.signal)
        for state: UIControl.State in [.normal, .selected] { item.setBadgeTextAttributes([.foregroundColor: UIColor(Color.signalInk)], for: state) }
    }

    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {
        view.colors = colors.mapValues { UIColor($0) }
        view.text = UIColor(text)
        view.apply()
    }

    final class Probe: UIView {
        var colors: [Int: UIColor] = [:]
        var text = UIColor.white
        override func didMoveToWindow() { super.didMoveToWindow(); apply() }
        func apply() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let root = window?.rootViewController, let items = Self.tabs(in: root)?.tabBar.items else { return }
                for (i, color) in colors where i < items.count {
                    items[i].badgeColor = color
                    for state: UIControl.State in [.normal, .selected] { items[i].setBadgeTextAttributes([.foregroundColor: text], for: state) }
                }
            }
        }
        private static func tabs(in c: UIViewController) -> UITabBarController? {
            (c as? UITabBarController) ?? c.children.lazy.compactMap { tabs(in: $0) }.first
        }
    }
}
#endif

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
