#if os(iOS)
import SwiftUI
import TodoCore
import UIKit

/// Pieces of the iPhone pages "Aufgaben", "Suche" and "Neue Aufgabe", rebuilt from the phone view of the web app
/// (card 90421CDE). Shared looks come from `PWALook.swift`.
enum PhonePage {
    @MainActor static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    static var warning: Color { PWA.color(0x6b4700, 0xffc94d) }
}

/// Device head (logo and keys) like on "Für dich", then the page title in the display face.
struct PhonePageHead: View {
    let title: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PhoneHeader()
            Text(title)
                .font(DisplayFont.font(size: 32, relativeTo: .largeTitle)).tracking(-1.92)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("screenTitle")
        }
    }
}

/// The scrolling page on the device surface; a `List`, so rows keep their swipe actions.
struct PhonePageList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        List { content }
            .listStyle(.plain)
            .listRowSpacing(0)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .foregroundStyle(PWA.text)
            .font(PWA.font(15))
            .modifier(PhonePageGround())
    }
}

/// The device surface of the web app without a navigation bar; "Für dich", "Aufgaben" and "Suche" stand on it.
struct PhonePageGround: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(LinearGradient(colors: [PWA.deviceTop, PWA.deviceBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            // Card text must not show through the talk bar and the tabs: the ground below the page is opaque there.
            .overlay {
                GeometryReader { page in
                    PWA.deviceBottom.frame(height: page.safeAreaInsets.bottom)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .ignoresSafeArea(edges: .bottom)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            // The head scrolls away with the page like in the web app; the status bar keeps its own ground.
            .overlay(alignment: .top) { PWA.deviceTop.frame(height: 0).ignoresSafeArea(edges: .top) }
    }
}

extension View {
    /// A list row without list chrome; the shadow of a module needs the room around it.
    func phoneRow(top: CGFloat = 4, bottom: CGFloat = 8) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// `surface-well` text field.
struct PhoneInput: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    let identifier: String
    var submit: () -> Void = {}

    var body: some View {
        TextField(text: $text, prompt: Text(placeholder).foregroundStyle(PWA.muted)) { Text(placeholder) }
            .font(PWA.font(16))
            .submitLabel(.search)
            .onSubmit(submit)
            .padding(.horizontal, 16)
            .frame(minHeight: 46)
            .pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityIdentifier(identifier)
    }
}

/// The closed `Select` of the web app: a key with the chosen value and a chevron; the choices are the system menu.
struct PhoneSelect<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var value: Value
    let options: [(value: Value, name: String)]
    var identifier: String

    var body: some View {
        Menu {
            Picker(title, selection: $value) {
                ForEach(options, id: \.value) { Text(verbatim: $0.name).tag($0.value) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: options.first { $0.value == value }?.name ?? "").lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.caption.weight(.medium)).accessibilityHidden(true)
            }
        }
        .menuStyle(.button)
        .buttonStyle(PWAKey(height: 44, radius: 12, fontSize: 14))
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(verbatim: options.first { $0.value == value }?.name ?? ""))
        .accessibilityIdentifier(identifier)
    }
}

/// `EmptyState` of the web app: a pressed-in field with sign, sentence and the ways on.
struct PhoneEmpty<Actions: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    var hint: LocalizedStringKey?
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.title2).foregroundStyle(PWA.muted).accessibilityHidden(true)
            Text(title).multilineTextAlignment(.center)
            if let hint { Text(hint).multilineTextAlignment(.center) }
            actions
        }
        .font(PWA.font(14, relativeTo: .subheadline))
        .foregroundStyle(PWA.text2)
        .frame(maxWidth: .infinity)
        .padding(24)
        .pwaWell(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct PhoneLoadFailed: View {
    let retry: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("pwa.loadFailed").fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("phone.loadFailed")
            Button("forMe.retry") { Task { await retry() } }.buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
    }
}

struct PhoneSkeleton: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3).fill(PWA.well).frame(width: 180, height: 14)
            .padding(16).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).pwaModule()
            .accessibilityLabel(Text("pwa.loading"))
    }
}

/// `TaskLine.svelte`: one task as a module with its check mark, state, chips and "⋯".
struct PhoneTaskLine: View {
    @Environment(AppModel.self) private var model
    @Environment(TaskMeta.self) private var meta
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dynamicTypeSize) private var typeSize
    let task: TodoTask
    /// Priority badge and date chips; "Eingang" shows none, like the web app.
    var planned = true
    @State private var pendingDelete: PendingDelete?
    @State private var scheduling = false

    private var planning: PlanningData? { meta.planning(for: task.id) }
    private var project: Project? { model.projects.first { $0.id == task.projectID } }
    private var priority: Int { planned && !task.isDone ? planning?.priority ?? 0 : 0 }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Button { toggle() } label: {
                ZStack {
                    Circle().fill(task.isDone ? PWA.text : PWA.well)
                    Circle().strokeBorder(PWA.muted, lineWidth: 1.5)
                    if task.isDone { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(PWA.raised) }
                }
                .frame(width: 22, height: 22)
                .frame(width: 44, height: 44, alignment: .top)
                .contentShape(Rectangle())
                // 44 pt to hit, 28 pt of the line: title and chips get the width they have in the web app.
                .padding(.horizontal, -8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(task.isDone ? "task.markOpen" : "task.markDone"))
            .accessibilityIdentifier("phone.task.check")

            Button { model.path = [task] } label: { content }
                .buttonStyle(.plain)
                .accessibilityIdentifier("phone.task")

            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44, alignment: .top).padding(.top, 2).contentShape(Rectangle())
                    .padding(.leading, -10).padding(.trailing, -2)
            }
            .accessibilityLabel(Text("pwa.taskMenu"))
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 12)
        .pwaModule(radius: 14)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: task.isDone ? "arrow.uturn.backward" : "checkmark") }.tint(Color.tileGreen)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { pendingDelete = .task(task) } label: { Label("task.delete", systemImage: "trash") }.tint(.red)
            Button { scheduling = true } label: { Label("task.schedule", systemImage: "calendar") }.tint(Color.tileOrange)
        }
        .contextMenu { actions }
        .deleteConfirmation($pendingDelete)
        .confirmationDialog("task.schedule", isPresented: $scheduling) {
            ForEach(DuePreset.allCases) { preset in
                Button(preset.title) { Task { await meta.schedule(task, to: preset.date, model) } }
            }
            Button("due.none", role: .destructive) { Task { await meta.schedule(task, to: nil, model) } }
            Button("cancel", role: .cancel) {}
        }
        .task(id: task.id) { await model.prefetch(task.id) }
    }

    @ViewBuilder private var actions: some View {
        Button { toggle() } label: { Label(task.isDone ? "task.markOpen" : "task.markDone", systemImage: "checkmark.circle") }
        Button { model.path = [task] } label: { Label("task.open", systemImage: "arrow.up.forward.square") }
        Menu {
            ForEach(DuePreset.allCases) { preset in
                Button { Task { await meta.schedule(task, to: preset.date, model) } } label: { Label(preset.title, systemImage: preset.icon) }
            }
            Button(role: .destructive) { Task { await meta.schedule(task, to: nil, model) } } label: { Label("due.none", systemImage: "calendar.badge.minus") }
        } label: { Label("task.schedule", systemImage: "calendar") }
        Menu {
            ForEach([3, 2, 1, 0], id: \.self) { p in
                Button { Task { await meta.setPriority(task, to: p, model) } } label: { Label(TaskRow.priorityName(p), systemImage: (planning?.priority ?? 0) == p ? "checkmark" : "flag.fill") }
            }
        } label: { Label("task.priority", systemImage: "flag") }
        ShareLink(item: task.description.isEmpty ? task.title : task.title + "\n" + task.description) { Label("task.share", systemImage: "square.and.arrow.up") }
        Button(role: .destructive) { pendingDelete = .task(task) } label: { Label("task.delete", systemImage: "trash") }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            let large = typeSize.isAccessibilitySize
            let head = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            head {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: task.title).font(PWA.font(14, .medium, relativeTo: .subheadline))
                        .strikethrough(task.isDone).foregroundStyle(task.isDone ? PWA.muted : PWA.text)
                        .multilineTextAlignment(.leading)
                    if task.status == "in_progress" { state("circle.lefthalf.filled", "pwa.status.inProgress", PWA.text) }
                    if task.status == "in_review" { state("questionmark.circle", "pwa.status.inReview", PhonePage.warning) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if priority > 0 { priorityBadge }
            }
            if hasChips {
                FlowLayout(spacing: 8) {
                    if planned, let due = planning?.dueAt {
                        let late = !task.isDone && due < AppClock.now
                        chip(late ? "exclamationmark.triangle" : "clock", Text("pwa.due \(stamp(due))"), late ? PWA.bad : PWA.text2)
                    }
                    if planned, let start = planning?.plannedAt { chip("calendar", Text("pwa.planned \(stamp(start))"), PWA.text2) }
                    if let name = task.assigneeName { chip("person", Text(verbatim: name), PWA.text2) }
                    if let project {
                        HStack(spacing: 4) {
                            Text(verbatim: "#").foregroundStyle(model.projectColor(project.id)).accessibilityHidden(true)
                            Text(verbatim: project.name)
                        }
                        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).padding(.vertical, 4)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var hasChips: Bool { project != nil || (planned && (planning?.dueAt != nil || planning?.plannedAt != nil)) || task.assigneeName != nil }

    /// "27.12.2026, 09:01" like the web app.
    private func stamp(_ date: Date) -> String {
        date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits))
    }

    private func state(_ symbol: String, _ title: LocalizedStringKey, _ ink: Color) -> some View {
        Label(title, systemImage: symbol).font(PWA.font(12, .medium, relativeTo: .caption)).foregroundStyle(ink)
    }

    private func chip(_ symbol: String, _ text: Text, _ ink: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11)).accessibilityHidden(true)
            text.font(PWA.mono(12))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(PWA.well, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private var priorityBadge: some View {
        let ink: Color = priority == 3 ? PWA.bad : priority == 2 ? PhonePage.warning : PWA.text2
        return HStack(spacing: 4) {
            Image(systemName: "flag").font(.system(size: 11)).accessibilityHidden(true)
            Text(priority == 3 ? "pwa.priority.high" : priority == 2 ? "pwa.priority.medium" : "pwa.priority.low")
                .font(PWA.font(12, .medium, relativeTo: .caption))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(priority == 1 ? PWA.well.opacity(0.7) : ink.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func toggle() {
        Haptics.check()
        model.setDone(task.id, !task.isDone, undoManager: undoManager)
    }
}
#endif
