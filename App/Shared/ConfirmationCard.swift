import SwiftUI
import TodoCore

/// Card of a confirmation request (backend ADR 0026), like the PWA's `ConfirmationCard.svelte`: what the agent wants
/// to do, "Bestätigen"/"Ablehnen", for irreversible actions a second step (type the project name or tick a box), and
/// the outcome once decided.
struct ConfirmationCard: View {
    let item: FeedConfirmation
    /// Set once decided; the card then shows only the outcome.
    let outcome: ActionRequest?
    let busy: Bool
    /// Brought up by a tapped push notification: a brand outline and its own accessibility identifier.
    var highlighted = false
    let decide: (Bool) -> Void
    @State private var step = Step.ask
    @State private var typed = ""
    @State private var ticked = false
    @Environment(\.pwaLook) private var pwa
    @ScaledMetric(relativeTo: .subheadline) private var basis: CGFloat = 128

    enum Step { case ask, confirm }

    private var gate: ConfirmationRules.Gate { ConfirmationRules.gate(tool: item.tool) }
    private var ready: Bool {
        ConfirmationRules.ready(destructive: item.impact.destructive, tool: item.tool, typed: typed, ticked: ticked, name: item.impact.targetName)
    }

    private var kindKey: LocalizedStringKey {
        switch item.tool {
        case "delete_project": "confirm.kind.delete_project"
        case "delete_task": "confirm.kind.delete_task"
        case "transfer_project_owner": "confirm.kind.transfer_project_owner"
        default: "confirm.kind.other"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            #if os(iOS)
            if pwa { pwaHead } else { head }
            #else
            head
            #endif
            if let outcome {
                outcomeLine(outcome)
            } else if step == .ask {
                #if os(iOS)
                if pwa { pwaAsk } else { ask }
                #else
                ask
                #endif
            } else {
                #if os(iOS)
                if pwa { pwaSecondStep } else { secondStep }
                #else
                secondStep
                #endif
            }
        }
        .padding(pwa ? 16 : Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay(alignment: .topTrailing) { if busy { ProgressView().controlSize(.small).padding(Space.s) } }
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Color.brand, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(highlighted ? "confirm.card.highlighted" : "confirm.card")
    }

    private var head: some View {
        HStack(alignment: .top, spacing: Space.s) {
            Image(systemName: "exclamationmark.shield.fill").font(.subheadline).foregroundStyle(Color.dueOverdue)
                .scaledSquare(24, relativeTo: .subheadline).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(kindKey).font(.caption.weight(.semibold)).foregroundStyle(Color.dueOverdue)
                Text("confirm.by \(item.agentLabel?.isEmpty == false ? item.agentLabel! : String(localized: "confirm.agentFallback"))")
                    .font(.caption).foregroundStyle(Color.textSecondary)
                Text(verbatim: item.summary).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("confirm.summary")
                Text("confirm.expires \(item.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var ask: some View {
        FlowLayout(spacing: Space.s) {
            Button { step = .confirm } label: { Text("confirm.confirm") }
                .buttonStyle(.primaryKey)
                .accessibilityIdentifier("confirm.confirm")
            Button { decide(false) } label: { Text("confirm.reject") }
                .buttonStyle(AnswerChipStyle())
                .accessibilityIdentifier("confirm.reject")
        }
        .disabled(busy)
    }

    #if os(iOS)
    private var pwaHead: some View {
        VStack(alignment: .leading, spacing: 4) {
            PWABadge(title: Text(kindKey))
            Text("confirm.by \(item.agentLabel?.isEmpty == false ? item.agentLabel! : String(localized: "confirm.agentFallback"))")
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            Text(verbatim: item.summary).font(PWA.font(16, .semibold)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("confirm.summary")
            Text("confirm.expires \(item.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var pwaAsk: some View {
        PWAKeyRow(basis: basis, spacing: 8) {
            Button { step = .confirm } label: { Text("confirm.confirm") }
                .buttonStyle(PWAKey())
                .accessibilityIdentifier("confirm.confirm")
            Button { decide(false) } label: { Text("confirm.reject") }
                .buttonStyle(PWAKey())
                .accessibilityIdentifier("confirm.reject")
        }
        .disabled(busy)
    }

    /// The web app's second step: a well with a red ring, the name or the tick, the red key and "Abbrechen".
    private var pwaSecondStep: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            if item.impact.destructive {
                switch gate {
                case .typeName:
                    Text("confirm.typeName \(item.impact.targetName)").font(PWA.font(14, relativeTo: .subheadline))
                        .fixedSize(horizontal: false, vertical: true)
                    TextField(accessible: "confirm.nameLabel", text: $typed)
                        .font(PWA.font(16)).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(PWA.raised, in: Capsule())
                        .accessibilityIdentifier("confirm.name")
                case .tick:
                    Toggle(isOn: $ticked) { Text("confirm.understood").font(PWA.font(14, relativeTo: .subheadline)) }
                        .accessibilityIdentifier("confirm.understood")
                }
            }
            PWAKeyRow(basis: basis, spacing: 8) {
                Button { decide(true) } label: { Text(busy ? "confirm.busy" : "confirm.run") }
                    .buttonStyle(PWAKey(destructive: true))
                    .disabled(!ready || busy)
                    .accessibilityIdentifier("confirm.run")
                Button { step = .ask; typed = ""; ticked = false } label: { Text("confirm.cancel") }
                    .buttonStyle(PWAKey()).disabled(busy)
            }
        }
        .padding(12)
        .pwaWell(shape)
        .overlay(shape.strokeBorder(PWA.bad.opacity(0.4)))
    }
    #endif

    private var secondStep: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if item.impact.destructive {
                switch gate {
                case .typeName:
                    Text("confirm.typeName \(item.impact.targetName)").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    TextField(accessible: "confirm.nameLabel", text: $typed)
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityIdentifier("confirm.name")
                case .tick:
                    Toggle(isOn: $ticked) { Text("confirm.understood").font(.subheadline) }
                        .accessibilityIdentifier("confirm.understood")
                }
            }
            FlowLayout(spacing: Space.s) {
                Button(role: .destructive) { decide(true) } label: { Text(busy ? "confirm.busy" : "confirm.run") }
                    .buttonStyle(.destructiveKey)
                    .disabled(!ready || busy)
                    .accessibilityIdentifier("confirm.run")
                Button { step = .ask; typed = ""; ticked = false } label: { Text("confirm.cancel") }
                    .buttonStyle(AnswerChipStyle()).disabled(busy)
            }
        }
        .padding(Space.s)
        .overlay(RoundedRectangle(cornerRadius: Radius.s).stroke(Color.dueOverdue.opacity(0.4)))
    }

    private func outcomeLine(_ r: ActionRequest) -> some View {
        let key = ConfirmationRules.outcomeKey(tool: r.tool, state: r.state, code: r.result?.code)
        return Group {
            if r.state == .failed {
                Text("confirm.done.failed \(String(localized: String.LocalizationValue(key)))").foregroundStyle(Color.dueOverdue)
            } else {
                Text(LocalizedStringKey(key)).foregroundStyle(Color.textSecondary)
            }
        }
        .font(.subheadline)
        .accessibilityIdentifier("confirm.outcome")
    }
}

extension BundleText {
    /// The German (or current) wording from the string catalog.
    var localized: String { resolved { String(localized: String.LocalizationValue($0)) } }
}

/// Several deletion requests of one agent for the same card (card E0BAE513), like the PWA: one card, the list on demand
/// with everything ticked, and one tap decides (the button names the number; no second step).
struct BundleCard: View {
    let bundle: ConfirmationBundle
    /// Set once decided; the card then shows only the outcome.
    let outcome: BundleOutcome?
    var stillOpen = 0
    let busy: Bool
    /// Why a decision could not be sent.
    var error: BundleText?
    var highlighted = false
    @Binding var expanded: Bool
    @Binding var deselected: Set<UUID>
    let decide: (BundleDecision) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var selection: BundleSelection { BundleSelection(bundle: bundle, deselected: deselected) }
    private var agent: String { bundle.agentLabel?.isEmpty == false ? bundle.agentLabel! : String(localized: "confirm.agentFallback") }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            header
            if let outcome {
                Text(verbatim: BundleRules.outcome(outcome).localized)
                    .font(.subheadline)
                    .foregroundStyle(BundleRules.failed(outcome) ? Color.dueOverdue : Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("bundle.outcome")
                if let left = BundleRules.leftOpen(stillOpen) {
                    Text(verbatim: left.localized)
                        .font(.subheadline).foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("bundle.left")
                }
            } else {
                listToggle
                if expanded {
                    Text("bundle.listLegend").font(.caption).foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("bundle.hint")
                    // Long lists scroll inside the card (like the PWA), so the decision stays next to them.
                    if bundle.count > 6 {
                        ScrollView { itemList }.frame(height: 320).accessibilityIdentifier("bundle.list")
                    } else {
                        itemList
                    }
                }
                decision
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Color.brand, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(highlighted ? "bundle.card.highlighted" : "bundle.card")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Space.s) {
            Image(systemName: "trash.fill").font(.subheadline).foregroundStyle(Color.dueOverdue)
                .scaledSquare(24, relativeTo: .subheadline).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("bundle.kind").font(.caption.weight(.semibold)).foregroundStyle(Color.dueOverdue)
                Text(verbatim: BundleRules.title(tool: bundle.tool, count: outcome.map { $0.done + $0.failed } ?? bundle.count, taskTitle: bundle.taskTitle).localized)
                    .font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("bundle.title")
                Text(verbatim: bundle.projectName).font(.caption).foregroundStyle(Color.textSecondary)
                Text("bundle.by \(agent)").font(.caption).foregroundStyle(Color.textSecondary).padding(.top, Space.xs)
                if let reason = bundle.reason, !reason.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text("confirm.reason").font(.caption).foregroundStyle(Color.textSecondary)
                        Text(verbatim: "„\(reason)“")
                            .font(.subheadline)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, Space.s)
                        .overlay(alignment: .leading) { Rectangle().fill(Color.hairline).frame(width: Space.xxs) }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var listToggle: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: Space.xs) {
                Text(verbatim: expanded ? String(localized: "bundle.list.hide") : BundleRules.showList(bundle.count).localized)
                    .multilineTextAlignment(.leading)
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.brandText)
            .tapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bundle.toggleList")
        .accessibilityHint(expanded ? Text("bundle.listLegend") : Text(verbatim: ""))
    }

    private var itemList: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(bundle.items) { item in
                let ticked = !deselected.contains(item.id)
                HStack(spacing: Space.s) {
                Button {
                    if ticked { deselected.insert(item.id) } else { deselected.remove(item.id) }
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: ticked ? "checkmark.square.fill" : "square")
                            .font(.body).foregroundStyle(ticked ? Color.brandText : Color.textSecondary)
                            .scaledSquare(24).accessibilityHidden(true)
                        Text(verbatim: item.name).font(.subheadline)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2).truncationMode(.middle)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: TapTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityAddTraits(ticked ? .isSelected : [])
                .accessibilityIdentifier("bundle.item")
                if item.attachmentID != nil { BundleThumb(item: item) }
                }
            }
        }
    }

    private var decision: some View {
        let selection = selection
        return VStack(alignment: .leading, spacing: Space.s) {
            Text("bundle.final \(bundle.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let error {
                Text(verbatim: error.localized)
                    .font(.subheadline).foregroundStyle(Color.dueOverdue)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("bundle.error")
            }
            FlowLayout(spacing: Space.s) {
                Button(role: .destructive) { decide(.confirm) } label: {
                    Text(verbatim: busy ? String(localized: "confirm.busy") : BundleRules.deleteButton(selection.ids.count).localized)
                }
                    .modifier(DecisionKeyStyle(destructive: true))
                    .accessibilityIdentifier("bundle.delete")
                Button { decide(.reject) } label: {
                    Text(verbatim: BundleRules.rejectButton(selected: selection.ids.count, total: selection.total).localized)
                }
                .modifier(DecisionKeyStyle(destructive: false))
                .accessibilityIdentifier("bundle.reject")
            }
            .disabled(busy || !selection.canDecide)
            if selection.remaining > 0 {
                Text(verbatim: BundleRules.remaining(selection.remaining).localized)
                    .font(.subheadline).foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("bundle.remaining")
            }
        }
    }
}

/// The keys of a bundled decision: the app's keys, on the iPhone "Für dich" page the web app's.
private struct DecisionKeyStyle: ViewModifier {
    let destructive: Bool
    @Environment(\.pwaLook) private var pwa

    func body(content: Content) -> some View {
        #if os(iOS)
        if pwa { content.buttonStyle(PWAKey(destructive: destructive, fill: false)) } else { standard(content) }
        #else
        standard(content)
        #endif
    }

    @ViewBuilder private func standard(_ content: Content) -> some View {
        if destructive { content.buttonStyle(.destructiveKey) } else { content.buttonStyle(AnswerChipStyle()) }
    }
}

/// Label colour on the prominent buttons (contrast on the light dark-mode tint). On the Mac an inactive window draws
/// these buttons grey, where `onBrand` would be unreadable, so the label then follows the system text colour.
struct ProminentLabelColor: ViewModifier {
    #if os(macOS)
    @Environment(\.controlActiveState) private var activeState
    func body(content: Content) -> some View {
        content.foregroundStyle(activeState == .inactive ? Color.primary : Color.onBrand)
    }
    #else
    func body(content: Content) -> some View { content.foregroundStyle(Color.onBrand) }
    #endif
}

/// Preview of an attachment that would be deleted; a tap shows it large.
private struct BundleThumb: View {
    let item: ConfirmationBundle.Item
    @Environment(AppModel.self) private var app: AppModel?
    @State private var data: Data?
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Group {
                if let image { image.resizable().scaledToFill() }
                else { Image(systemName: item.isImage ? "photo" : "doc").foregroundStyle(Color.textSecondary) }
            }
            .frame(width: 64, height: TapTarget.minimum)
            .clipShape(RoundedRectangle(cornerRadius: Radius.l / 2, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.l / 2, style: .continuous).strokeBorder(Color.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(image == nil)
        .accessibilityLabel(Text("bundle.preview \(item.name)"))
        .accessibilityIdentifier("bundle.preview")
        .task(id: item.id) {
            guard item.isImage, let id = item.attachmentID, let client = app?.client else { return }
            data = try? await client.previewAttachment(id, small: true)
        }
        .sheet(isPresented: $shown) {
            NavigationStack {
                Group {
                    if let id = item.attachmentID { RemoteImage(attachmentID: id, contentMode: .fit).padding(Space.page) }
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle(item.name)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("bundle.preview.close") { shown = false } } }
            }
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 360)
            #endif
        }
    }

    private var image: Image? {
        guard let data else { return nil }
        #if canImport(UIKit)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #else
        return NSImage(data: data).map { Image(nsImage: $0) }
        #endif
    }
}

#if DEBUG
private enum ConfirmationPreviewData {
    static let item = FeedConfirmation(
        id: UUID(), tool: "delete_project", summary: "Projekt „Altprojekt“ mit 1 Unterprojekt und 3 Aufgaben löschen",
        impact: ActionImpact(targetType: "project", targetID: UUID(), targetName: "Altprojekt", subprojects: 1, tasks: 3, destructive: true),
        agentLabel: "Claude Code", expiresAt: Date().addingTimeInterval(6 * 86_400))
}

private struct ConfirmationPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: Space.m) {
                ConfirmationCard(item: ConfirmationPreviewData.item, outcome: nil, busy: false) { _ in }
            }
            .padding(Space.page)
        }
        .background(Color.canvas)
    }
}

private struct BundlePreview: View {
    @State private var expanded = true
    @State private var deselected: Set<UUID> = []
    private let bundle = ConfirmationBundle(
        key: "preview", tool: "delete_attachment", projectID: UUID(), projectName: "Website Relaunch", taskID: UUID(),
        taskTitle: "Startseite", agentLabel: "Claude Code", reason: "Überholte Bildstände, die neuen hängen an der Karte.",
        expiresAt: Date().addingTimeInterval(6 * 86_400),
        items: ["startseite-entwurf-1.png", "startseite-entwurf-2.png", "startseite-barrierefreiheitspruefung-dunkel.png"]
            .map { ConfirmationBundle.Item(id: UUID(), name: $0, createdAt: nil) })

    var body: some View {
        ScrollView {
            VStack(spacing: Space.m) {
                BundleCard(bundle: bundle, outcome: nil, busy: false, expanded: $expanded, deselected: $deselected) { _ in }
                BundleCard(bundle: bundle, outcome: BundleOutcome(decision: .confirm, done: 2, failed: 1, codes: ["server_error"]),
                           stillOpen: 1, busy: false, expanded: .constant(false), deselected: .constant([])) { _ in }
            }
            .padding(Space.page)
            .readableWidth()
        }
        .background(Color.canvas)
    }
}

#Preview("Bundle light") { BundlePreview().preferredColorScheme(.light) }
#Preview("Bundle dark") { BundlePreview().preferredColorScheme(.dark) }
#Preview("Bundle accessibility5") { BundlePreview().dynamicTypeSize(.accessibility5) }

#Preview("Confirmation light") { ConfirmationPreview().preferredColorScheme(.light) }
#Preview("Confirmation dark") { ConfirmationPreview().preferredColorScheme(.dark) }
#Preview("Confirmation accessibility5") { ConfirmationPreview().dynamicTypeSize(.accessibility5) }
#endif
