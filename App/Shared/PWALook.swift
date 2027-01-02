import SwiftUI

extension EnvironmentValues {
    /// Set on the iPhone "Für dich" page: shared cards, lines and keys then take the web app's look.
    @Entry var pwaLook = false
}

#if os(iOS)
import TodoCore
import UIKit

/// The look of the web app's phone view (card 59C7CAC4): colours from `web/src/lib/theme/tokens.css`, sizes and faces from
/// `web/src/routes/layout.css` of todo@a1181bbd. One CSS pixel is one point.
enum PWA {
    /// `light`, `dark` and the warm light tone ("cream") as 0xRRGGBB.
    static func color(_ light: UInt32, _ dark: UInt32, cream: UInt32? = nil, opacity: Double = 1) -> Color {
        let lightValue = Tone.shared.cream ? (cream ?? light) : light
        return Color(UIColor { traits in
            let v = traits.userInterfaceStyle == .dark ? dark : lightValue
            return UIColor(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: opacity)
        })
    }

    static var raised: Color { color(0xffffff, 0x26272a, cream: 0xf4f4f0) }
    static var sunken: Color { color(0xdadce0, 0x0d0e0f, cream: 0xd9d8d3) }
    static var text: Color { color(0x15161a, 0xf3f3f1, cream: 0x161617) }
    static var text2: Color { color(0x3f4248, 0xbcbdc0, cream: 0x3f4044) }
    static var muted: Color { color(0x505359, 0x9fa0a5, cream: 0x4d4e52) }
    static var bad: Color { color(0x8c0f20, 0xff7a80) }
    /// "Jemand anderem geben": text colour in light, the web app's orange in dark.
    static var handover: Color { color(0x15161a, 0xff7931, cream: 0x161617) }
    static var line: Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(red: 0.047, green: 0.051, blue: 0.063, alpha: 0.08) }) }
    static var signal: Color { Color(.displayP3, red: 0.994, green: 0.783, blue: 0.008) }
    static var signalInk: Color { color(0x1c1500, 0x1c1500) }
    static var moduleTop: Color { color(0xffffff, 0x2c2d30, cream: 0xf8f8f5) }
    static var moduleBottom: Color { color(0xf2f3f5, 0x1f2022, cream: 0xe9e8e4) }
    static var well: Color { color(0xdadce0, 0x0d0e0f, cream: 0xd3d2cd) }
    static var keyTop: Color { color(0xffffff, 0x424348) }
    static var keyBottom: Color { color(0xeff0f2, 0x2d2e31, cream: 0xecebe7) }
    static var keyRim: Color { color(0xb4b7bd, 0x0a0a0b, cream: 0xb3b2ac) }
    static var primaryTop: Color { color(0x38393c, 0xffffff, cream: 0x3d3e42) }
    static var primaryBottom: Color { color(0x1d1e20, 0xdcdcd9) }
    static var primaryText: Color { color(0xffffff, 0x111111) }
    static var primaryRim: Color { color(0x000000, 0x85858a) }
    static var deviceTop: Color { color(0xf1f2f4, 0x232428, cream: 0xefefec) }
    static var deviceBottom: Color { color(0xe4e5e8, 0x18191c, cream: 0xe6e6e3) }
    static var deviceHole: Color { color(0x7b7e85, 0x060708, cream: 0x85857e) }
    static var tickOn: Color { color(0x232325, 0xececea) }
    static var dotOff: Color { Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.13) : UIColor(white: 0, alpha: 0.13) }) }

    enum Weight: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold" }

    static func font(_ size: CGFloat, _ weight: Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("TodolinoGeist-\(weight.rawValue)", size: size, relativeTo: style)
    }

    static func mono(_ size: CGFloat, _ weight: Weight = .medium, relativeTo style: Font.TextStyle = .caption) -> Font {
        .custom("TodolinoGeistMono-\(weight == .regular ? "Regular" : "Medium")", size: size, relativeTo: style)
    }
}

// MARK: Surfaces

/// `surface-module`: the moulded card with a light top edge and a soft shadow underneath.
struct PWAModule: ViewModifier {
    var radius: CGFloat = 16
    var hatched = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(LinearGradient(colors: [PWA.moduleTop, PWA.moduleBottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.22), radius: 9, y: 9)
                    .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                if hatched { PWAHatching().clipShape(shape) }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [PWA.color(0xffffff, 0x4a4b4e), PWA.color(0xdfe0e3, 0x303134)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func pwaModule(radius: CGFloat = 16, hatched: Bool = false) -> some View { modifier(PWAModule(radius: radius, hatched: hatched)) }

    /// `surface-well`: pressed into the surface.
    func pwaWell<S: InsettableShape>(_ shape: S) -> some View {
        background {
            shape.fill(PWA.well.shadow(.inner(color: .black.opacity(0.22), radius: 2, y: 2)))
                .shadow(color: PWA.color(0xffffff, 0x2a2b2e), radius: 0, y: 1)
        }
    }
}

/// `surface-hatched`: thin diagonal stripes every 7 points.
private struct PWAHatching: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                x += 9.9
            }
            context.stroke(path, with: .color(PWA.text.opacity(0.06)), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}

/// `OptionButtons`: keys side by side, each at least 8rem wide, wrapping into further rows of equal width.
struct PWAKeyRow: Layout {
    var basis: CGFloat
    var spacing: CGFloat = 6

    private func perRow(_ width: CGFloat) -> Int { max(1, Int((width + spacing) / (basis + spacing))) }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(range: Range<Int>, width: CGFloat, height: CGFloat)] {
        let step = perRow(width)
        return stride(from: 0, to: subviews.count, by: step).map { start in
            let range = start..<min(start + step, subviews.count)
            let w = (width - spacing * CGFloat(range.count - 1)) / CGFloat(range.count)
            let h = range.map { subviews[$0].sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
            return (range, w, h)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? basis * CGFloat(subviews.count)
        let all = rows(width, subviews)
        return CGSize(width: width, height: all.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, all.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.range {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: row.width, height: row.height))
                x += row.width + spacing
            }
            y += row.height + spacing
        }
    }
}

// MARK: Keys

/// The key of `button.svelte` with the movement of `motion.css`: it stands 4 points above its rim and sinks under the finger.
struct PWAKey: ButtonStyle {
    var primary = false
    /// The red key of an irreversible action.
    var destructive = false
    var height: CGFloat = 48
    var radius: CGFloat = 12
    var fontSize: CGFloat = 14
    var horizontalPadding: CGFloat = 14
    /// Stretch across the offered width.
    var fill = true

    func makeBody(configuration: Configuration) -> some View { Face(style: self, configuration: configuration) }

    private struct Face: View {
        let style: PWAKey
        let configuration: ButtonStyle.Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: style.radius, style: .continuous)
            let down = configuration.isPressed
            let travel: CGFloat = down && !reduceMotion ? 3 : 0
            configuration.label
                .font(PWA.font(style.fontSize, .semibold, relativeTo: .subheadline))
                .foregroundStyle(style.destructive ? PWA.color(0xffffff, 0x111111) : style.primary ? PWA.primaryText : PWA.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, style.horizontalPadding).padding(.vertical, style.horizontalPadding == 0 ? 0 : 8)
                .frame(maxWidth: style.fill ? .infinity : nil, minHeight: style.height)
                .background(LinearGradient(colors: style.destructive ? [PWA.bad, PWA.bad] : style.primary ? [PWA.primaryTop, PWA.primaryBottom] : [PWA.keyTop, PWA.keyBottom],
                                           startPoint: .top, endPoint: .bottom), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(style.primary ? 0.18 : 0.35), lineWidth: 0.5))
                .background((style.destructive ? PWA.color(0x5c0a15, 0xa8474d) : style.primary ? PWA.primaryRim : PWA.keyRim), in: shape.offset(y: down ? 1 : 4))
                .background(shape.fill(Color.black.opacity(0.001)).offset(y: 4).shadow(color: .black.opacity(down ? 0.15 : 0.3), radius: 6, y: 5))
                .contentShape(shape)
                .offset(y: travel)
                .opacity(isEnabled ? 1 : 0.5)
                .padding(.bottom, 4)
                .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.4), value: down)
                .onChange(of: down) { _, pressed in pressed ? Haptics.keyDown() : Haptics.keyUp() }
        }
    }
}

// MARK: Small pieces

/// `label-mono`: the small section label.
struct PWALabel: View {
    let text: Text
    var body: some View {
        text.font(PWA.mono(12)).tracking(0.48).foregroundStyle(PWA.muted).accessibilityAddTraits(.isHeader)
    }
}

/// `status.svelte`: state as sign and word.
struct PWAStatus: View {
    enum State { case open, waiting, late }
    let state: State
    let title: Text
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let ink: Color = switch state { case .open: PWA.muted; case .waiting: PWA.signalInk; case .late: PWA.bad }
        let symbol = switch state { case .open: "circle"; case .waiting: "questionmark.circle"; case .late: "exclamationmark.triangle" }
        let label = HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
            title.font(PWA.font(12, state == .waiting ? .semibold : .medium, relativeTo: .caption))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 8).padding(.vertical, 4)
        if state == .waiting { label.background(PWA.signal, in: shape) } else { label.pwaWell(shape) }
    }
}

/// The warning badge of a confirmation request ("Projekt löschen").
struct PWABadge: View {
    let title: Text
    var body: some View {
        title.font(PWA.mono(12)).foregroundStyle(PWA.bad)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(PWA.bad.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// `ticks.svelte`: progress as twenty short bars.
struct PWATicks: View {
    let percent: Int
    private static let count = 20
    var body: some View {
        let filled = Int((Double(percent) / 100 * Double(Self.count)).rounded())
        HStack(spacing: 3) {
            ForEach(0..<Self.count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(i < filled ? PWA.tickOn : PWA.dotOff).frame(width: 4, height: i < filled ? 18 : 17)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("\(percent) %"))
    }
}

/// The pill field with its round send key (`ChatField`).
struct PWAField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    let busy: Bool
    let sendLabel: LocalizedStringKey
    var fieldID = "pwa.field"
    var sendID = "pwa.send"
    /// The key stays live with an empty field (the review says then what is missing).
    var emptyAllowed = false
    let send: () -> Void

    private var ready: Bool { !busy && (emptyAllowed || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(PWA.muted), axis: .vertical)
                .font(PWA.font(16)).foregroundStyle(PWA.text).tint(PWA.text).lineLimit(1...6)
                .frame(minHeight: 36)
                .accessibilityLabel(Text(placeholder))
                .accessibilityIdentifier(fieldID)
            Button(action: send) {
                Image(systemName: "paperplane").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ready ? PWA.primaryText : Color.white)
                    .frame(width: 36, height: 36)
                    .background(ready ? PWA.primaryBottom : PWA.color(0x7b7e85, 0x55565b), in: Circle())
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                    .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .accessibilityLabel(Text(sendLabel))
            .accessibilityIdentifier(sendID)
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 4)
        .pwaWell(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// `segmented.svelte`: equally wide segments, the chosen one is a raised thumb that slides.
struct PWASegmented: View {
    let options: [(id: String, title: LocalizedStringKey)]
    let chosen: String
    let choose: (String) -> Void
    /// Keys per row (`wrap` of the web app); nil = one row.
    var perRow: Int?
    /// Across the offered width instead of as wide as its labels.
    var stretch = false
    /// A small note behind a label (a count, "n neu"), by option id.
    var notes: [String: String] = [:]
    var identifiers: [String: String] = [:]
    @Namespace private var thumb
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder private func key(_ option: (id: String, title: LocalizedStringKey), large: Bool) -> some View {
        let on = option.id == chosen
        Button { choose(option.id) } label: {
            HStack(spacing: 6) {
                Text(option.title).font(PWA.font(13.5, on ? .semibold : .medium, relativeTo: .footnote))
                    .foregroundStyle(on ? PWA.text : PWA.text2).lineLimit(large ? nil : 1).multilineTextAlignment(.center)
                if let note = notes[option.id] {
                    Text(verbatim: note).font(PWA.mono(12)).foregroundStyle(on ? PWA.text2 : PWA.muted).lineLimit(1)
                }
            }
                .padding(.horizontal, stretch ? 6 : 14).padding(.bottom, on ? 3 : 0)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                        shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                            .background(PWA.keyRim, in: shape.offset(y: 3))
                            .shadow(color: .black.opacity(0.2), radius: 4, y: 5)
                            .padding(.bottom, 3)
                            .matchedGeometryEffect(id: "thumb", in: thumb)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityValue(Text(verbatim: notes[option.id] ?? ""))
        .accessibilityIdentifier(identifiers[option.id] ?? "")
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let step = large ? 1 : max(1, perRow ?? options.count)
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: options.count, by: step)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(options[start..<min(start + step, options.count)], id: \.id) { key($0, large: large) }
                }
            }
        }
        .fixedSize(horizontal: !large && !stretch, vertical: false)
        .padding(5)
        .pwaWell(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.25), value: chosen)
        .sensoryFeedback(.selection, trigger: chosen)
    }
}

/// The holes of the speaker between logo and keys: a 9 point grid of dots.
struct PWASpeakerHoles: View {
    var body: some View {
        Canvas { context, size in
            let columns = Int(size.width / 9), rows = Int(size.height / 9)
            guard columns > 1, rows > 1 else { return }
            let dx = (size.width - 9) / CGFloat(columns - 1), dy = (size.height - 9) / CGFloat(rows - 1)
            for x in 0..<columns {
                for y in 0..<rows {
                    context.fill(Path(ellipseIn: CGRect(x: CGFloat(x) * dx + 2.2, y: CGFloat(y) * dy + 2.2, width: 4.6, height: 4.6)),
                                 with: .color(PWA.deviceHole))
                }
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
    }
}
#endif
