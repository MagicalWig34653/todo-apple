import SwiftUI
import TodoCore

/// Audit time line ("erstellt vor 3 Min."): relative text from the system, the exact Berlin moment as tooltip (Mac), as
/// accessibility value and in the long-press menu (iPhone/iPad), like the PWA tooltip. Draws nothing without a date.
struct AuditTimeText: View {
    let date: Date?
    var label: LocalizedStringKey?
    var identifier: String?
    /// Off inside a button (board card): a nested long-press menu would swallow the tap; the exact moment stays as the Mac tooltip.
    var menu = true

    var body: some View {
        if let date {
            let exact = AuditTime.exact(date)
            // One text, not two in a row: at large sizes it wraps instead of cutting the label off ("zuletzt geä…").
            Group {
                if let label { Text(label) + Text(verbatim: " " + CommandFormat.relative(date)) }
                else { Text(verbatim: CommandFormat.relative(date)) }
            }
            // The task detail header proposes a single-line height; take the wrapped height instead of "vor 9…".
            .fixedSize(horizontal: false, vertical: true)
            .help(exact)
            .modifier(ExactTimeMenu(exact: menu ? exact : nil))
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text(verbatim: exact))
            .accessibilityIdentifier(identifier ?? "audit.time")
        }
    }
}

private struct ExactTimeMenu: ViewModifier {
    let exact: String?
    func body(content: Content) -> some View {
        if let exact { content.contextMenu { Label { Text(verbatim: exact) } icon: { Image(systemName: "clock") } } } else { content }
    }
}

/// Quiet line on a board card like the PWA: "erstellt vor 3 Tagen · geändert vor 2 Std.". The change part shows only when the
/// card changed at least a second after its creation; it wraps instead of being cut off in a narrow column.
struct TaskTimesLine: View {
    let created: Date?
    let updated: Date?

    /// Spoken form for the card's accessibility value (the card hides its children from VoiceOver).
    static func spoken(created: Date?, updated: Date?) -> String? {
        guard let created else { return nil }
        var text = "\(String(localized: "time.created")) \(CommandFormat.relative(created))"
        if AuditTime.showsChange(created: created, updated: updated), let updated {
            text += ", \(String(localized: "time.changed")) \(CommandFormat.relative(updated))"
        }
        return text
    }

    var body: some View {
        if created != nil {
            FlowLayout(spacing: Space.xs) {
                AuditTimeText(date: created, label: "time.created", identifier: "audit.board.created", menu: false)
                if AuditTime.showsChange(created: created, updated: updated) {
                    Text(verbatim: "·")
                    AuditTimeText(date: updated, label: "time.changed", identifier: "audit.board.changed", menu: false)
                }
            }
            .font(.caption).foregroundStyle(Color.textSecondary)
        }
    }
}

#Preview("Audit time") {
    VStack(alignment: .leading, spacing: Space.s) {
        AuditTimeText(date: Date().addingTimeInterval(-180), label: "time.created")
        AuditTimeText(date: Date().addingTimeInterval(-7200), label: "time.requested")
        AuditTimeText(date: nil, label: "time.decided")
    }
    .font(.caption).padding()
}
