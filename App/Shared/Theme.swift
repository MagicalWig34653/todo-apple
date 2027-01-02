import SwiftUI
import TodoCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Design tokens. The colors live in `Assets.xcassets` (light and dark variants); nothing else hard-codes colors.
extension Color {
    static let brand = Color("Brand")
    /// Foreground on solid `brand` surfaces (white on light, near-black on the lighter dark-mode brand; at least 4.5:1).
    static let onBrand = Color("OnBrand")
    /// Secondary text with at least 4.5:1 contrast (the system secondary label is about 3.4:1 on white).
    static let textSecondary = Color("TextSecondary")
    static var canvas: Color { Color(Tone.shared.cream ? "CanvasCream" : "Canvas") }
    static var canvasRaised: Color { Color(Tone.shared.cream ? "CanvasRaisedCream" : "CanvasRaised") }
    static let hairline = Color("Hairline")
    static let dueOverdue = Color("DueOverdue")
    static let dueToday = Color("DueToday")
    static let dueTomorrow = Color("DueTomorrow")
    /// AA-contrast text colors for tinted chips (light, dark and increased contrast variants in the asset catalog).
    static let chipPurple = Color("Purple")
    static let chipTeal = Color("Teal")
    /// The two ways of the assistant (card 152C59C9): violet = Claude API, teal = runner on the Mac. Text and tile.
    static let routeAPI = chipPurple
    static let routeRunner = chipTeal

    /// Ring color of the checkbox for the stored priority (0 none ... 3 highest): P4 gray, P3 blue, P2 orange, P1 red.
    static func priority(_ value: Int) -> Color {
        switch value {
        case 3...: Color("PriorityP1")
        case 2: Color("PriorityP2")
        case 1: Color("PriorityP3")
        default: Color("PriorityP4")
        }
    }

    /// Stable project dot color derived from the project id (the server has no project colors yet). Ten asset colors `Project0`...`Project9` with dark and high-contrast variants.
    static func project(_ id: UUID?) -> Color {
        guard let id else { return Color("PriorityP4") }
        let paletteCount = 10
        let sum = withUnsafeBytes(of: id.uuid) { $0.enumerated().reduce(0) { ($0 &* 131 &+ Int($1.element) &+ $1.offset) & 0xFFFFFF } }
        return Color("Project\(sum % paletteCount)")
    }
}

/// Central haptics: call sites say what happened, one `sensoryFeedback` host at the app root plays it (no UIKit
/// generators, the same code path on iOS and macOS trackpads).
@MainActor @Observable final class HapticCenter {
    static let shared = HapticCenter()
    private(set) var tick = 0
    private(set) var feedback: SensoryFeedback = .selection
    func fire(_ feedback: SensoryFeedback) { self.feedback = feedback; tick += 1 }
}

@MainActor enum Haptics {
    static func select() { HapticCenter.shared.fire(.selection) }
    static func warning() { HapticCenter.shared.fire(.warning) }
    static func tap() { HapticCenter.shared.fire(.impact(weight: .light)) }
    static func success() { HapticCenter.shared.fire(.success) }
    /// Device look (card 622FE789). The system setting for haptics is respected by `sensoryFeedback` itself.
    static func keyDown() { HapticCenter.shared.fire(.impact(flexibility: .rigid, intensity: 0.8)) }
    static func keyUp() { HapticCenter.shared.fire(.impact(weight: .light, intensity: 0.5)) }
    /// The detent of a dial: ticking something off.
    static func check() { HapticCenter.shared.fire(.impact(flexibility: .rigid, intensity: 1)) }
    static func talkStart() { HapticCenter.shared.fire(.impact(weight: .heavy, intensity: 1)) }
    /// Double click: the message is on its way.
    static func talkSent() {
        HapticCenter.shared.fire(.impact(weight: .medium, intensity: 1))
        Task {
            try? await Task.sleep(for: .milliseconds(110))
            HapticCenter.shared.fire(.impact(weight: .medium, intensity: 1))
        }
    }
}

private struct HapticHost: ViewModifier {
    private let center = HapticCenter.shared
    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: center.tick) { _, _ in center.feedback }
    }
}

extension View {
    /// Plays the feedback requested through `Haptics`; apply once at the root.
    func hapticHost() -> some View { modifier(HapticHost()) }
}

// MARK: Dates

enum DueStyle {
    case overdue, today, tomorrow, later

    var color: Color {
        switch self {
        case .overdue: .dueOverdue
        case .today: .dueToday
        case .tomorrow: .dueTomorrow
        case .later: Color.textSecondary
        }
    }
}

/// The app's "now" for due-date defaults. Debug builds can pin the time of day on the current calendar day with
/// `TODO_DEBUG_NOW=HH:mm`, or a whole moment with `yyyy-MM-dd HH:mm` (UI tests must not depend on the real time of day); release builds always use the system clock.
enum AppClock {
    static var now: Date {
        #if DEBUG
        if let text = ProcessInfo.processInfo.environment["TODO_DEBUG_NOW"] {
            let words = text.split(separator: " ")
            let parts = (words.last ?? "").split(separator: ":").compactMap { Int($0) }
            let date = words.count == 2 ? words[0].split(separator: "-").compactMap { Int($0) } : []
            let day = date.count == 3 ? Calendar.current.date(from: DateComponents(year: date[0], month: date[1], day: date[2])) : nil
            if parts.count == 2, let pinned = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day ?? Date()) {
                return pinned
            }
        }
        #endif
        return Date()
    }
}

enum DueFormat {
    static func style(_ date: Date, now: Date = AppClock.now, calendar: Calendar = .current) -> DueStyle {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        if day < today { return .overdue }
        if day == today { return .today }
        if calendar.date(byAdding: .day, value: 1, to: today) == day { return .tomorrow }
        return .later
    }

    static func hasTime(_ date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) != 0 || (c.minute ?? 0) != 0
    }

    /// "Heute", "Morgen", weekday within a week, otherwise "28. Okt."; the time is appended when set.
    static func text(_ date: Date, now: Date = AppClock.now, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let diff = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        var base: String
        switch diff {
        case 0: base = String(localized: "due.today")
        case 1: base = String(localized: "due.tomorrow")
        case -1: base = String(localized: "due.yesterday")
        case 2...6: base = date.formatted(.dateTime.weekday(.wide))
        default:
            base = calendar.isDate(date, equalTo: now, toGranularity: .year)
                ? date.formatted(.dateTime.day().month(.abbreviated))
                : date.formatted(.dateTime.day().month(.abbreviated).year())
        }
        if hasTime(date, calendar: calendar) { base += " " + date.formatted(.dateTime.hour().minute()) }
        return base
    }

    static func startOfToday(_ calendar: Calendar = .current) -> Date { calendar.startOfDay(for: AppClock.now) }

    /// Next Saturday at 09:00 (today if it is Saturday already and before 09:00 is not special-cased).
    static func weekend(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        var c = DateComponents(); c.weekday = 7
        let sat = calendar.nextDate(after: calendar.startOfDay(for: now).addingTimeInterval(-1), matching: c, matchingPolicy: .nextTime) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: sat) ?? sat
    }

    static func nextWeek(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        var c = DateComponents(); c.weekday = 2
        let mon = calendar.nextDate(after: now, matching: c, matchingPolicy: .nextTime) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: mon) ?? mon
    }

    static func tomorrow(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        let d = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d
    }

    /// Today at 17:00, or one hour from now if that has passed; never later than 23:59 today, so "Heute" stays today
    /// when it is late in the evening (now + 1 h would be tomorrow).
    static func today(calendar: Calendar = .current, now: Date = AppClock.now) -> Date {
        let t = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: now) ?? now
        if t > now { return t }
        let later = calendar.date(byAdding: .hour, value: 1, to: now) ?? now
        guard !calendar.isDate(later, inSameDayAs: now) else { return later }
        return calendar.date(bySettingHour: 23, minute: 59, second: 0, of: now) ?? now
    }
}

/// Due presets every "schedule" place offers, in menu order.
enum DuePreset: CaseIterable, Identifiable {
    case today, tomorrow, weekend, nextWeek

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .today: "due.today"
        case .tomorrow: "due.tomorrow"
        case .weekend: "due.weekend"
        case .nextWeek: "due.nextWeek"
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .tomorrow: "sunrise"
        case .weekend: "sofa"
        case .nextWeek: "calendar.badge.plus"
        }
    }

    var date: Date { date(now: AppClock.now) }

    func date(now: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .today: DueFormat.today(calendar: calendar, now: now)
        case .tomorrow: DueFormat.tomorrow(calendar: calendar, now: now)
        case .weekend: DueFormat.weekend(calendar: calendar, now: now)
        case .nextWeek: DueFormat.nextWeek(calendar: calendar, now: now)
        }
    }

    /// The preset shown as selected for `due`, at most one: the tapped chip (`picked`), else the first whose day matches a
    /// date without a time or with the preset's own time. An own time stays a custom date.
    static func highlighted(for due: Date?, picked: DuePreset?, now: Date = AppClock.now, calendar: Calendar = .current) -> [DuePreset] {
        guard let due else { return [] }
        if let picked { return [picked] }
        let match = allCases.first {
            let date = $0.date(now: now, calendar: calendar)
            return calendar.isDate(date, inSameDayAs: due)
                && (!DueFormat.hasTime(due, calendar: calendar)
                    || calendar.dateComponents([.hour, .minute], from: date) == calendar.dateComponents([.hour, .minute], from: due))
        }
        return match.map { [$0] } ?? []
    }
}

// MARK: Design system tokens

/// Spacing scale (points). Use these instead of literals so rhythm stays consistent.
enum Space {
    static let xxs: CGFloat = 2, xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32
    /// Horizontal page margin on compact width; use `pageMargins()` so regular width gets `pageRegular`.
    static let page: CGFloat = 16
    static let pageRegular: CGFloat = 24
    /// Upper bound of the readable content column on iPad and Mac.
    static let readableMax: CGFloat = 680
}

extension View {
    /// Call views and role requests: solid brand with `onBrand` text (at least 4.5:1 light and dark; the tinted
    /// `.bordered` style measured 3.2 to 4.3:1).
    func callButton() -> some View {
        buttonStyle(.primaryKey)
    }
}

private struct PageMargins: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    func body(content: Content) -> some View {
        content.padding(.horizontal, sizeClass == .regular ? Space.pageRegular : Space.page)
    }
}

private struct ReadableWidth: ViewModifier {
    var maxWidth: CGFloat
    func body(content: Content) -> some View {
        content.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}

extension View {
    /// The single horizontal page margin (16 pt compact, 24 pt regular width).
    func pageMargins() -> some View { modifier(PageMargins()) }
    /// Limits content to a readable column (default 680 pt), centered; a no-op on narrow screens.
    func readableWidth(_ maxWidth: CGFloat = Space.readableMax) -> some View { modifier(ReadableWidth(maxWidth: maxWidth)) }
}

/// Corner radii.
enum Radius {
    /// Skeleton bars and other small inline shapes.
    static let xs: CGFloat = 4
    static let s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 18, xl: CGFloat = 26
}

/// Type scale. Rounded design for headings gives the app its own voice; all styles scale with Dynamic Type.
#if os(iOS)
/// Doto (OFL, `App/Fonts`): only for page titles and big numbers from about 32 pt; everything else keeps the system font.
enum DisplayFont {
    static let titleSize: CGFloat = 34
    static let titleTracking: CGFloat = -1.5

    /// "Bold Text" gets the heaviest cut: a custom font is not emboldened by the system.
    static var name: String { UIAccessibility.isBoldTextEnabled ? "TodolinoDoto-Black" : "TodolinoDoto-ExtraBold" }

    static func font(size: CGFloat, relativeTo style: Font.TextStyle) -> Font { .custom(name, size: size, relativeTo: style) }

    /// The system's large navigation titles. UIKit bars built afterwards pick it up.
    @MainActor static func applyNavigationTitles() {
        guard let base = UIFont(name: name, size: titleSize) else { return }
        let font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: base, maximumPointSize: 44)
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font, .kern: titleTracking]
    }
}
#endif

extension Font {
    /// The smaller page title some screens use at accessibility text sizes (still 32 pt and more there).
    static var screenTitleCompact: Font {
        #if os(iOS)
        DisplayFont.font(size: 28, relativeTo: .title)
        #else
        .system(.title, design: .rounded).weight(.bold)
        #endif
    }
}

extension View {
    /// A page title drawn by the app itself (not by the navigation bar).
    func screenTitleStyle() -> some View {
        #if os(iOS)
        font(.screenTitle).tracking(DisplayFont.titleTracking)
        #else
        font(.screenTitle)
        #endif
    }
}

extension Font {
    /// Page titles: the dot display font on iPhone and iPad (card 622FE789); the Mac's titles stay below 32 pt and system.
    static var screenTitle: Font {
        #if os(iOS)
        DisplayFont.font(size: DisplayFont.titleSize, relativeTo: .largeTitle)
        #else
        .system(.largeTitle, design: .rounded).weight(.bold)
        #endif
    }
    static let sectionTitle = Font.system(.subheadline, design: .rounded, weight: .bold)
    static let rowTitle = Font.system(.body, design: .default).weight(.regular)
    static let rowMeta = Font.system(.caption, design: .default).weight(.medium)
    static let detailTitle = Font.system(.title2, design: .rounded).weight(.bold)
}

/// Tinted tile colors for sidebar and property icons (asset colors `Tile*`: at least 3.2:1 against the white glyph, 4.5:1 with increased contrast).
extension Color {
    static let tileBlue = Color("TileBlue")
    static let tileGreen = Color("TileGreen")
    static let tileOrange = Color("TileOrange")
    static let tilePurple = Color("TilePurple")
    static let tileTeal = Color("TileTeal")
    static let tileGray = Color("TileGray")
}

/// Raised surface with a hairline border and a soft shadow (cards, grouped property blocks).
struct CardSurface: ViewModifier {
    var radius: CGFloat = Radius.l
    /// The iPhone "Für dich" page: shared cards take the web app's moulded surface there.
    @Environment(\.pwaLook) private var pwa
    func body(content: Content) -> some View {
        #if os(iOS)
        if pwa { content.pwaModule() } else { plain(content) }
        #else
        plain(content)
        #endif
    }

    private func plain(_ content: Content) -> some View {
        content
            .background(Color.canvasRaised, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.hairline.opacity(0.6), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }
}

extension View {
    func cardSurface(radius: CGFloat = Radius.l) -> some View { modifier(CardSurface(radius: radius)) }
}

/// Button style with a subtle press scale, used for chips, FAB and tiles.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
    }
}

/// Rounded icon tile (sidebar rows, property rows).
struct IconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    var body: some View {
        let side = size * scale
        Image(systemName: symbol)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Minimum hit size: 44 pt on iOS, 28 pt on macOS.
enum TapTarget {
    #if os(iOS)
    static let minimum: CGFloat = 44
    #else
    static let minimum: CGFloat = 28
    #endif
}

private struct TapTargetModifier: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var minimum = TapTarget.minimum
    func body(content: Content) -> some View {
        content.frame(minWidth: minimum, minHeight: minimum).contentShape(Rectangle())
    }
}

private struct ScaledSide: ViewModifier {
    @ScaledMetric private var side: CGFloat
    init(_ base: CGFloat, relativeTo style: Font.TextStyle) { _side = ScaledMetric(wrappedValue: base, relativeTo: style) }
    func body(content: Content) -> some View { content.frame(width: side, height: side) }
}

extension View {
    /// Guarantees the minimum touch target (44 pt iOS, 28 pt macOS, scaled with Dynamic Type) without changing the visual size.
    /// Unlike before it also applies on macOS (28 pt).
    func tapTarget() -> some View { modifier(TapTargetModifier()) }
    /// Square frame whose side scales with Dynamic Type (icon columns, avatars).
    func scaledSquare(_ base: CGFloat, relativeTo style: Font.TextStyle = .body) -> some View { modifier(ScaledSide(base, relativeTo: style)) }
}

extension TextField where Label == Text {
    /// Text field whose placeholder uses the AA-contrast secondary text color (the system placeholder is about 2.6:1).
    init(accessible key: LocalizedStringKey, text: Binding<String>, axis: Axis = .horizontal) {
        self.init(text: text, prompt: Text(key).foregroundColor(Color.textSecondary), axis: axis) { Text(key) }
    }
}

/// Horizontal stack that becomes a leading-aligned vertical stack from the accessibility text sizes on, so chips and
/// label/value pairs never get squeezed or clipped next to each other.
struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat = Space.s
    var verticalAlignment: VerticalAlignment = .center
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: verticalAlignment, spacing: spacing))
        layout { content }
    }
}

/// Counter capsule used in the sidebar and tab badges.
struct CountBadge: View {
    let count: Int
    var tint: Color = Color.textSecondary
    /// On a selected (solid accent) sidebar row the badge turns white instead of tinted-on-tint.
    @Environment(\.backgroundProminence) private var prominence
    var body: some View {
        let selected = prominence == .increased
        Text(verbatim: String(count))
            .font(.caption.weight(.semibold)).monospacedDigit()
            .foregroundStyle(selected ? Color.white : tint.asText)
            .padding(.horizontal, Space.s).padding(.vertical, Space.xxs)
            .background(selected ? Color.white.opacity(0.22) : tint.opacity(0.10), in: Capsule())
    }
}

// MARK: Dates (text helpers live above); small views

struct ProjectDot: View {
    let id: UUID?
    var size: CGFloat = 9
    @Environment(AppModel.self) private var model
    var body: some View { Circle().fill(model.projectColor(id)).frame(width: size, height: size) }
}

/// Label as a small tinted pill.
struct LabelChip: View {
    let name: String
    var body: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: "tag.fill").font(.caption2).imageScale(.small).foregroundStyle(Color.textSecondary)
            Text(verbatim: name).lineLimit(1)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Color.textSecondary)
        .padding(.horizontal, Space.s).padding(.vertical, Space.xxs)
        .background(Color.project(name.hashValueUUID).opacity(0.10), in: Capsule())
    }
}

extension String {
    /// Stable pseudo-UUID derived from the text so equal names always get the same tint.
    var hashValueUUID: UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        for (i, b) in utf8.enumerated() { bytes[i % 16] = bytes[i % 16] &* 31 &+ b &+ UInt8(truncatingIfNeeded: i) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// Small icon + text fragment for a row's meta line.
struct MetaItem: View {
    let symbol: String
    let text: String
    var tint: Color = Color.textSecondary
    /// Text color when it differs from the symbol tint (low-contrast hues keep their color on the symbol only).
    var textTint: Color?
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: symbol).font(.caption2.weight(.semibold)).foregroundStyle(tint)
            Text(verbatim: text).lineLimit(typeSize.isAccessibilitySize ? nil : 1).foregroundStyle(textTint ?? tint)
        }
    }
}

/// Empty state on the system `ContentUnavailableView` (standard layout, Dynamic Type, VoiceOver); only the symbol is tinted.
struct EmptyState: View {
    let symbol: String
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    var tint: Color = .brand

    var body: some View {
        ContentUnavailableView {
            // The system view keeps the title on one line and cuts it ("Anrufe gibt es hier noch nic…"): it wraps instead.
            Label { Text(title).lineLimit(nil).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
        } description: {
            if let message { Text(message).foregroundStyle(Color.textSecondary) }
        }
    }
}

/// Placeholder rows shown while the first load is running.
struct SkeletonRows: View {
    var count = 6
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var still: Bool {
        #if DEBUG
        // XCUITest waits for the app to go idle, which an endless pulse only allows once the load is over.
        if ProcessInfo.processInfo.environment["TODO_DEBUG_STILL_PLACEHOLDERS"] == "1" { return true }
        #endif
        return reduceMotion
    }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                HStack(alignment: .top, spacing: Space.m) {
                    Circle().fill(Color.hairline).frame(width: Space.xl, height: Space.xl)
                    VStack(alignment: .leading, spacing: Space.s) {
                        RoundedRectangle(cornerRadius: Radius.xs).fill(Color.hairline).frame(width: CGFloat(150 + (i * 47) % 120), height: 13)
                        RoundedRectangle(cornerRadius: Radius.xs).fill(Color.hairline.opacity(0.6)).frame(width: CGFloat(80 + (i * 31) % 70), height: 9)
                    }
                    Spacer()
                }
                .padding(.horizontal, Space.l).padding(.vertical, Space.m)
            }
        }
        .opacity(pulse ? 0.45 : 1)
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("loading"))
    }
}

/// Dismissible inline banner for errors and hints.
struct NoticeBanner: View {
    let symbol: String
    let text: LocalizedStringKey
    var tint: Color = .dueOverdue
    var action: (() -> Void)?
    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol)
            Text(text).font(.footnote.weight(.medium))
            Spacer(minLength: 0)
            if let action { Button(action: action) { Image(systemName: "xmark").font(.caption.weight(.bold)) }.buttonStyle(.plain).accessibilityLabel(Text("ok")) }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, Space.m).padding(.vertical, Space.m)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .padding(.horizontal, Space.l)
    }
}

// MARK: Previews

#if DEBUG
/// Every Theme component in one scrolling gallery; previewed in light, dark and accessibility5.
private struct ThemeGallery: View {
    @State private var text = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Text(verbatim: "Space.page / readableWidth").font(.sectionTitle)
                Text(verbatim: "Readable column with page margins").font(.rowTitle)
                    .padding(Space.m).cardSurface().pageMargins().readableWidth()
                Button { } label: {
                    Text(verbatim: "On brand").font(.rowTitle).foregroundStyle(Color.onBrand).padding(Space.m)
                        .background(Color.brand, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                HStack(spacing: Space.m) {
                    IconTile(symbol: "tray", tint: .tileBlue)
                    IconTile(symbol: "calendar", tint: .tileGreen)
                    Image(systemName: "plus").tapTarget().background(Color.hairline.opacity(0.4))
                    Image(systemName: "star").scaledSquare(24)
                }
                AdaptiveStack {
                    CountBadge(count: 12)
                    LabelChip(name: "Backend")
                    MetaItem(symbol: "calendar", text: "Heute", tint: .dueToday)
                    ProjectDot(id: UUID()).environment(AppModel())
                }
                TextField(accessible: "Titel", text: $text)
                EmptyState(symbol: "checkmark.circle", title: "Alles erledigt", message: "Keine offenen Aufgaben")
                    .frame(height: 220)
                SkeletonRows(count: 2)
                NoticeBanner(symbol: "exclamationmark.triangle", text: "Server nicht erreichbar", action: { })
            }
            .padding(.vertical, Space.l)
        }
        .background(Color.canvas)
    }
}

#Preview("Theme light") { ThemeGallery().preferredColorScheme(.light) }
#Preview("Theme dark") { ThemeGallery().preferredColorScheme(.dark) }
#Preview("Theme accessibility5") { ThemeGallery().dynamicTypeSize(.accessibility5) }
#endif
