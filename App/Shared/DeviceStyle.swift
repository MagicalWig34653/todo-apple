import SwiftUI
import TodoCore

/// The "device" look (card 622FE789): moulded keys, the check key and the pieces above the tab bar.
/// Colours live in the asset catalog; the values follow the web app's `tokens.css`.

/// Which of the two light tones is on. Observable, so every view that reads a surface colour follows the choice.
@Observable final class Tone: @unchecked Sendable {
    static let shared = Tone()
    var cream = UserDefaults.standard.string(forKey: "appearance.colorScheme") == ColorSchemeChoice.cream.rawValue
}

extension Color {
    /// Text and links in the accent's place: orange is never small text on a light ground.
    static let brandText = Color.primary
    static let statusDone = Color("StatusDone")
    /// Green writing: the dark green of the web app in the light designs; dots and marks keep `statusDone`.
    static let doneText = Color("DoneText")
    /// A status colour as writing.
    var asText: Color { self == .statusDone ? .doneText : self }
    static let statusWaiting = Color("StatusWaiting")
    /// Alarm red for filled surfaces and dots; red text uses `dueOverdue`.
    static let statusAlarm = Color("StatusAlarm")
    static let onStatus = Color("OnStatus")
    /// A status colour as a filled dot: red text colour becomes alarm red.
    var asDot: Color { self == .dueOverdue ? .statusAlarm : self }
    static let checkRim = Color("CheckRim")
    static let signal = Color("Signal")
    static let signalInk = Color("SignalInk")
    static let meterOff = Color("MeterOff")
}

// MARK: Keys

/// A raised key that sinks under the finger, with a click down and a lighter one on release.
struct DeviceKeyStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }
    var kind: Kind = .secondary
    func makeBody(configuration: Configuration) -> some View { Key(kind: kind, configuration: configuration) }

    private struct Key: View {
        let kind: Kind
        let configuration: ButtonStyle.Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private var face: LinearGradient {
            let colors: [Color] = switch kind {
            case .primary: [Color("PrimaryKeyTop"), Color("PrimaryKeyBottom")]
            case .secondary: [Color("KeyTop"), Color("KeyBottom")]
            case .destructive: [Color.statusAlarm, Color.statusAlarm]
            }
            return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
        }

        private var ink: Color {
            switch kind {
            case .primary: Color("PrimaryKeyText")
            case .secondary: .primary
            case .destructive: .onStatus
            }
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
            let down = configuration.isPressed
            configuration.label
                .fontWeight(.semibold)
                .foregroundStyle(ink)
                .padding(.horizontal, Space.l).padding(.vertical, Space.s)
                .frame(minHeight: TapTarget.minimum)
                .background(face, in: shape)
                .background(Color(kind == .primary ? "PrimaryKeyRim" : "KeyRim"), in: shape.offset(y: down ? 1 : 3))
                .contentShape(shape)
                .offset(y: down && !reduceMotion ? 2 : 0)
                .opacity(isEnabled ? 1 : 0.45)
                .padding(.bottom, 3)
                .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.4), value: down)
                .onChange(of: down) { _, pressed in pressed ? Haptics.keyDown() : Haptics.keyUp() }
        }
    }
}

extension ButtonStyle where Self == DeviceKeyStyle {
    /// The leading action: black in light, white in dark.
    static var primaryKey: DeviceKeyStyle { DeviceKeyStyle(kind: .primary) }
    static var deviceKey: DeviceKeyStyle { DeviceKeyStyle() }
    static var destructiveKey: DeviceKeyStyle { DeviceKeyStyle(kind: .destructive) }
}

// MARK: Check key

/// The face of a checkbox: an empty raised key, or pressed in and filled with a tick. The rim carries the priority.
struct CheckKeyFace: View {
    let checked: Bool
    let priority: Int
    let size: CGFloat

    var body: some View {
        let rim = priority > 0 ? Color.priority(priority) : Color.checkRim
        ZStack {
            Circle().fill(Color("KeyRim")).offset(y: checked ? 0 : 2)
            Circle().fill(checked
                ? AnyShapeStyle(Color("PrimaryKeyBottom"))
                : AnyShapeStyle(LinearGradient(colors: [Color("KeyTop"), Color("KeyBottom")], startPoint: .top, endPoint: .bottom)))
            if !checked { Circle().strokeBorder(rim, lineWidth: priority > 0 ? 2.5 : 1.5) }
            CheckShape()
                .trim(from: 0, to: checked ? 1 : 0)
                .stroke(Color("PrimaryKeyText"), style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .offset(y: checked ? 2 : 0)
    }
}

// MARK: Day meter

/// The pulsing glyph of a live conversation.
struct Breathing: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static func runs(active: Bool, reduceMotion: Bool) -> Bool { active && !reduceMotion }
    func body(content: Content) -> some View {
        if #available(iOS 18, macOS 15, *) {
            content.symbolEffect(.breathe.plain, isActive: Self.runs(active: active, reduceMotion: reduceMotion))
        } else { content }
    }
}

/// "Today 8 of 12" as a row of ticks; the newest done one is yellow. `note` replaces the ticks when the talk key has
/// something to say (no right, limit reached, Mac offline).
struct DayMeter: View {
    let progress: DayProgress
    var note: LocalizedStringKey?
    var ticks = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack { Text("day.today").foregroundStyle(Color.textSecondary); Spacer(); count }
                count
            }
            .font(.caption.weight(.medium).monospaced())
            .lineLimit(1)
            if let note {
                Text(note).font(.caption2).foregroundStyle(Color.textSecondary).lineLimit(2).minimumScaleFactor(0.8)
                    .accessibilityIdentifier("phone.entry.note")
            } else {
                let filled = progress.filled(of: ticks)
                HStack(spacing: 0) {
                    ForEach(0..<ticks, id: \.self) { i in
                        Capsule()
                            .fill(i >= filled ? Color.meterOff : (i == filled - 1 ? Color.signal : Color.primary))
                            .frame(width: 3, height: 12)
                        if i < ticks - 1 { Spacer(minLength: 1) }
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: note == nil ? .ignore : .contain)
        .accessibilityLabel(Text("day.today"))
        .accessibilityValue(countText)
        .accessibilityIdentifier("day.meter")
    }

    private var countText: Text { progress.total == 0 ? Text("day.nothingDue") : Text("day.progress \(progress.done) \(progress.total)") }
    private var count: some View { countText.foregroundStyle(Color.primary) }
}

#if DEBUG
private struct DeviceGallery: View {
    var body: some View {
        VStack(spacing: Space.l) {
            HStack { Button {} label: { Text(verbatim: "Ja").frame(maxWidth: .infinity) }.buttonStyle(.primaryKey)
                Button {} label: { Text(verbatim: "Nein").frame(maxWidth: .infinity) }.buttonStyle(.deviceKey) }
            HStack { CheckKeyFace(checked: false, priority: 0, size: 28); CheckKeyFace(checked: false, priority: 3, size: 28); CheckKeyFace(checked: true, priority: 0, size: 28) }
            DayMeter(progress: DayProgress(done: 8, total: 12))
        }
        .padding(Space.l).background(Color.canvas)
    }
}

#Preview("Device light") { DeviceGallery().preferredColorScheme(.light) }
#Preview("Device dark") { DeviceGallery().preferredColorScheme(.dark) }
#Preview("Device accessibility5") { DeviceGallery().dynamicTypeSize(.accessibility5) }
#endif
