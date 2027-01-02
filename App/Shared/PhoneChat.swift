import SwiftUI
import TodoCore

/// Card FC0F92F0: chat, deploy and settings of the iPhone look like the phone view of the web app; iPad and Mac keep their own.
enum PhoneLook {
    @MainActor static var on: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }
}

#if os(iOS)
import UIKit

extension PWA {
    /// `--background` of the web app: the ground under cards and conversations.
    static var ground: Color { deviceBottom }
}

/// `badge.svelte`: the small mono tag.
struct PWATag: View {
    let title: String
    var warning = false
    var body: some View {
        Text(verbatim: title).font(PWA.mono(12))
            .foregroundStyle(warning ? PWA.text : PWA.muted)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(warning ? PWA.color(0x6e4400, 0xffc81f, opacity: 0.1) : PWA.dotOff.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// `NewMark.svelte`: "2 neu", light on dark and the other way round.
struct PWANewMark: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(PWA.font(12, .semibold, relativeTo: .caption)).monospacedDigit().lineLimit(1).fixedSize()
            .foregroundStyle(PWA.ground).padding(.horizontal, 8).padding(.vertical, 2)
            .background(PWA.text, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: Conversation list (`ChatThreadList.svelte` in the module of `ProjectChat.svelte`)

struct PhoneChatThreadList: View {
    @Environment(AppModel.self) private var app
    @Bindable var model: ProjectChatModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if model.loadFailed {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("chat.loadFailed").font(PWA.font(14, relativeTo: .subheadline))
                        Button("chat.retry") { Task { await model.load(app) } }
                            .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, fill: false))
                            .accessibilityIdentifier("chat.retry")
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).pwaModule()
                } else if !model.loaded && model.threads == nil {
                    SkeletonRows(count: 3).frame(maxWidth: .infinity).padding(16).pwaModule()
                        .accessibilityElement(children: .ignore).accessibilityLabel(Text("chat.loading"))
                } else {
                    list
                    prefs
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
        }
        .refreshable { await model.load(app) }
        .accessibilityIdentifier("chat.list")
        .foregroundStyle(PWA.text)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWASegmented(options: [("all", "chat.filter.all"), ("unread", "chat.filter.unread")], chosen: model.filter == .unread ? "unread" : "all") {
                model.filter = $0 == "unread" ? .unread : .all
            }
            VStack(alignment: .leading, spacing: 0) {
                if let project = model.projectThread { row(project) }
                if !model.cardThreads.isEmpty || model.filter == .unread {
                    PWALabel(text: Text("chat.cards")).padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4)
                }
                if model.cardThreads.isEmpty {
                    Text(model.filter == .unread ? "chat.noUnread" : "chat.noCards").font(PWA.font(14, relativeTo: .subheadline))
                        .foregroundStyle(PWA.muted).padding(.horizontal, 10).padding(.vertical, 4)
                }
                ForEach(model.cardThreads) { row($0) }
            }
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .pwaModule()
    }

    private func row(_ thread: ChatThread) -> some View {
        let title = thread.kind == .project ? String(localized: "chat.projectChat") : thread.title
        let last = ChatWording.lastLine(thread.lastMessage)
        let time = thread.lastMessage.map { ChatWording.webTime($0.createdAt) }
        let new = ChatWording.newLabel(thread.unread)
        let question = ChatWording.questionLabel(thread.openQuestions)
        let readOnly = thread.canWrite ? nil : String(localized: "chat.readOnly")
        return Button { model.selectedKey = thread.key } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(verbatim: title).font(PWA.font(14, .semibold, relativeTo: .subheadline)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let new { PWANewMark(text: new) }
                }
                if let last {
                    Text(verbatim: last).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted).lineLimit(2)
                } else if thread.kind == .project {
                    Text("chat.projectSub").font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
                }
                if let time { Text(verbatim: time).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted) }
                if question != nil || readOnly != nil {
                    HStack(spacing: 4) {
                        if let question { PWATag(title: question, warning: true) }
                        if let readOnly { PWATag(title: readOnly) }
                    }
                    .padding(.top, 2)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background {
                if thread.kind == .project {
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                        .background(PWA.keyRim, in: shape.offset(y: 3))
                        .shadow(color: .black.opacity(0.2), radius: 5, y: 6)
                }
            }
            .padding(.bottom, thread.kind == .project ? 3 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, last, time, new, question, readOnly].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(thread.kind == .project ? "chat.row.project" : "chat.row.card")
    }

    /// Only the app has this switch here; the web app keeps it in the settings.
    private var prefs: some View {
        Toggle(isOn: Binding(get: { model.threads?.notifyProjectChat ?? false }, set: { on in Task { await model.setNotify(on, app) } })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("chat.prefs.label").font(PWA.font(14, relativeTo: .subheadline))
                Text(model.prefsFailed ? "chat.prefs.failed" : "chat.prefs.hint").font(PWA.font(12, relativeTo: .caption))
                    .foregroundStyle(model.prefsFailed ? PWA.bad : PWA.muted)
            }
        }
        .accessibilityIdentifier("chat.prefs")
        .padding(.horizontal, 16).padding(.vertical, 12).pwaModule()
    }
}

// MARK: Conversation (`ChatConversation.svelte`)

struct PhoneChatHeader: View {
    let title: String
    let sub: String
    let back: () -> Void
    let openCard: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Text(verbatim: "‹ \(String(localized: "chat.back"))").font(PWA.font(14, .medium, relativeTo: .subheadline))
                    .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("chat.backLabel")).accessibilityIdentifier("chat.back")
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).font(PWA.font(18, .medium, relativeTo: .headline)).lineLimit(2).accessibilityAddTraits(.isHeader)
                Text(verbatim: sub).font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let openCard {
                Button("chat.openCard", action: openCard)
                    .buttonStyle(PWAKey(height: 34, radius: 9, fontSize: 12.8, horizontalPadding: 10, fill: false))
                    .accessibilityIdentifier("chat.openCard")
            }
        }
        .foregroundStyle(PWA.text)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(PWA.ground)
        .overlay(alignment: .bottom) { PWA.line.frame(height: 1) }
    }
}

/// A message: the own one pressed into the surface at the right, the others as a moulded card at the left.
struct PhoneChatBubble<Content: View>: View {
    let mine: Bool
    var sender: String?
    @ViewBuilder let content: Content

    var body: some View {
        let box = VStack(alignment: .leading, spacing: 2) {
            if let sender { Text(verbatim: sender).font(PWA.font(12, .semibold, relativeTo: .caption)).foregroundStyle(PWA.muted) }
            content.font(PWA.font(14, relativeTo: .subheadline))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        Group {
            if mine { box.pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous)) } else { box.pwaModule() }
        }
        .foregroundStyle(PWA.text)
        .padding(mine ? .leading : .trailing, 48)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }
}
#endif
