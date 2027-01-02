#if os(iOS)
import SwiftUI
import TodoCore

// The row above the tab bar from iOS 26 (card 622FE789): today's progress and the talk key.
// Tap opens the live conversation (as "Mit dem Brain sprechen" always did); holding records a voice message for #brain,
// letting go sends it, sliding left discards it. Older iOS keeps `PhoneEntryButton(look: .bar)` above the bar.

@available(iOS 26, *)
struct TalkAccessory: View {
    @Environment(AppModel.self) private var app
    @Environment(TaskMeta.self) private var meta
    let brain: BrainModel
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    /// "Sent" or "not sent", for a few seconds after a voice message.
    @State private var outcome: LocalizedStringKey?
    /// Holding is invisible, so the row says it until the key was held once.
    @AppStorage(TalkKey.holdLearned) private var learned = false

    private var progress: DayProgress {
        DayProgress(items: app.tasks.filter { !meta.isSubtask($0.id) }.map { (due: meta.planning(for: $0.id)?.dueAt, done: $0.isDone) },
                    now: AppClock.now)
    }

    private var recordingNote: LocalizedStringKey? {
        guard brain.recorder.isRecording else { return nil }
        return brain.cancelArmed ? "talk.discard" : "talk.release"
    }

    var body: some View {
        HStack(spacing: Space.m) {
            Group {
                if let recordingNote {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text("talk.recording \(Duration.seconds(brain.recorder.elapsed).formatted(.time(pattern: .minuteSecond)))")
                            .font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Color.dueOverdue)
                        Text(recordingNote).font(.caption2).foregroundStyle(Color.textSecondary).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("talk.recording")
                } else {
                    DayMeter(progress: progress, note: outcome ?? brain.hintKey.map { LocalizedStringKey($0) } ?? app.phone.note ?? holdHint,
                             ticks: placement == .inline ? 16 : 30)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TalkKey(brain: brain) { sent in
                outcome = LocalizedStringKey(brain.reportDelivery(sent: sent, app))
                Task { try? await Task.sleep(for: .seconds(4)); outcome = nil }
            }
        }
        .padding(.leading, Space.l).padding(.trailing, Space.xs)
        // Bar chrome, capped like other bars (card 152847DF); VoiceOver and the large content viewer still read all of it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .task { if app.phone.account == nil { await app.phone.load(app) } }
        #if DEBUG
        .task { if ProcessInfo.processInfo.environment["TODO_DEBUG_TALK_RESET"] == "1" { learned = false } }
        #endif
    }

    /// Not in the shrunk bar: there is no room for a sentence.
    private var holdHint: LocalizedStringKey? { learned || placement == .inline ? nil : "talk.holdHint" }
}

/// The round orange key.
struct TalkKey: View {
    static let holdLearned = "talk.holdLearned"
    @Environment(AppModel.self) private var app
    let brain: BrainModel
    let delivered: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touch: CGSize?
    @State private var holdTask: Task<Void, Never>?
    @State private var holding = false
    @State private var lastTranslation: CGFloat = 0

    /// Shorter than this is a tap.
    private static let holdDelay: Duration = .milliseconds(300)

    var body: some View {
        let down = touch != nil || brain.recorder.isRecording
        ZStack {
            Circle().fill(LinearGradient(colors: [Color("TalkTop"), Color("TalkBottom")], startPoint: .top, endPoint: .bottom))
                .background(Circle().fill(Color("TalkRim")).offset(y: down ? 1 : 3))
            Image(brain.cancelArmed ? "tab.tasks" : "talk.mic").font(.title3).foregroundStyle(.white)
                .opacity(brain.cancelArmed ? 0 : 1)
            if brain.cancelArmed { Image(systemName: "trash").font(.title3.weight(.semibold)).foregroundStyle(.white) }
        }
        .frame(width: TapTarget.minimum, height: TapTarget.minimum)
        .offset(y: down && !reduceMotion ? 2 : 0)
        .animation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0.4), value: down)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).updating($touch) { value, state, _ in state = value.translation })
        // `updating` also resets when the system takes the touch away (a sheet comes up), where `onEnded` stays silent.
        .onChange(of: touch) { _, new in
            if let new { press(new) } else { release() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("phone.button.a11y"))
        .accessibilityHint(Text("talk.hint"))
        .accessibilityAddTraits([.isButton, .startsMediaSession])
        .accessibilityAction { app.phone.open(app) }
        .accessibilityAction(named: Text(brain.recorder.isRecording ? "talk.send" : "talk.record")) {
            Task { brain.recorder.isRecording ? await finish(cancelled: false) : await begin() }
        }
        .accessibilityShowsLargeContentViewer { Label("phone.button.a11y", image: "talk.mic") }
        .accessibilityIdentifier("phone.entry")
    }

    private func press(_ translation: CGSize) {
        lastTranslation = translation.width
        brain.moveHold(translationX: translation.width)
        guard holdTask == nil else { return }
        Haptics.keyDown()
        holdTask = Task {
            try? await Task.sleep(for: Self.holdDelay)
            guard !Task.isCancelled else { return }
            holding = true
            await begin()
        }
    }

    private func release() {
        guard let task = holdTask else { return }
        holdTask = nil
        if holding {
            holding = false
            let cancelled = lastTranslation < -BrainMetrics.cancelDistance
            Task { await task.value; await finish(cancelled: cancelled) }
        } else {
            task.cancel()
            Haptics.keyUp()
            app.phone.open(app)
        }
    }

    private func begin() async {
        UserDefaults.standard.set(true, forKey: Self.holdLearned)
        brain.consent.load(app)
        await brain.beginHold(app)
    }

    private func finish(cancelled: Bool) async {
        let recording = brain.recorder.isRecording
        // Older unsent recordings first, or they would count as this one (after a restart they load only when needed).
        brain.restorePending(app)
        let before = Set(brain.outgoing.map(\.id))
        await brain.endHold(cancelled: cancelled, app)
        guard recording, !cancelled, brain.hintKey == nil else { return }
        delivered(!brain.outgoing.contains { !before.contains($0.id) })
    }
}

/// Sheets and alerts of a voice message started from the bar; on the tab view, not inside the accessory.
struct TalkSheets: ViewModifier {
    @Environment(AppModel.self) private var app
    @Bindable var brain: BrainModel

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $brain.showConsent, onDismiss: { Task { await brain.endHold(cancelled: true, app) } }) {
                VoiceConsentSheet(onAccept: { brain.consent.grant(app); brain.showConsent = false },
                                  onDecline: { brain.showConsent = false })
                    .tint(.brandText)
            }
            .alert("brain.permission.title", isPresented: $brain.showPermissionDenied) {
                Button("brain.permission.open") { PlatformSettings.openMicrophoneSettings() }
                Button("cancel", role: .cancel) {}
            } message: { Text("brain.permission.message") }
            .alert(LocalizedStringKey(brain.errorKey ?? ""), isPresented: Binding(get: { brain.errorKey != nil }, set: { if !$0 { brain.errorKey = nil } })) {
                Button("ok") {}
            }
            // The hint is short-lived: it would otherwise hide the day's progress for good.
            .task(id: brain.hintKey) {
                guard brain.hintKey != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { brain.hintKey = nil }
            }
    }
}
#endif
