#if os(macOS)
import AppKit
import SwiftUI
import TodoCore

/// Sheets of „Dieser Mac“ for folders (konzept.md, Seite 9): approve, change, remove.

struct ThisMacProjectChoice: Identifiable, Equatable {
    let id: UUID
    let name: String
}

/// „Ordner freigeben“ after the folder picker, and „Ändern …“ for an approved folder.
struct ThisMacFolderSheet: View {
    enum Mode: Equatable {
        case approve(projects: [ThisMacProjectChoice])
        case change(project: String)
    }

    let mode: Mode
    let path: String
    let cancel: () -> Void
    var remove: (() -> Void)?
    /// Project (only when approving) and the check command, empty for none.
    let confirm: (UUID?, [String]) -> Void
    @State private var project: UUID?
    @State private var command: String
    @State private var editsCommand: Bool

    init(mode: Mode, path: String, command: String = "", cancel: @escaping () -> Void,
         remove: (() -> Void)? = nil, confirm: @escaping (UUID?, [String]) -> Void) {
        self.mode = mode
        self.path = path
        self.cancel = cancel
        self.remove = remove
        self.confirm = confirm
        var preselected: UUID?
        if case .approve(let projects) = mode {
            // The folder is usually named like its project.
            let folder = (path as NSString).lastPathComponent
            preselected = (projects.first { $0.name.caseInsensitiveCompare(folder) == .orderedSame } ?? projects.first)?.id
        }
        _project = State(initialValue: preselected)
        _command = State(initialValue: command)
        _editsCommand = State(initialValue: !command.isEmpty)
    }

    private var argv: [String]? { ThisMacCommand.split(command) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            title.font(.sectionTitle).accessibilityAddTraits(.isHeader)
            Text(verbatim: ThisMacPath.short(path))
                .font(.subheadline).foregroundStyle(Color.textSecondary).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle)
            if case .approve(let projects) = mode {
                Picker("thismac.folder.project", selection: $project) {
                    ForEach(projects) { Text(verbatim: $0.name).tag(Optional($0.id)) }
                }
                .accessibilityIdentifier("thismac.folder.project")
            }
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("thismac.folder.command").font(.subheadline.weight(.semibold))
                if editsCommand {
                    TextField("thismac.folder.command", text: $command, prompt: Text("thismac.folder.commandExample"))
                        .textFieldStyle(.roundedBorder).labelsHidden().font(.body.monospaced())
                        .accessibilityIdentifier("thismac.folder.command")
                    if argv == nil { Text("thismac.folder.openQuote").font(.footnote).foregroundStyle(Color.dueOverdue) }
                } else {
                    HStack(spacing: Space.s) {
                        Text("thismac.folder.noCommand").foregroundStyle(Color.textSecondary)
                        Button("thismac.folder.addCommand") { editsCommand = true }.buttonStyle(.link)
                    }
                }
            }
            if let remove {
                Button("thismac.folder.remove", action: remove)
                    .buttonStyle(.plain).foregroundStyle(Color.dueOverdue)
                    .accessibilityIdentifier("thismac.folder.remove")
            }
            HStack {
                Spacer()
                Button("thismac.folder.cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(isChange ? "thismac.folder.save" : "thismac.folder.approve") {
                    if let argv { confirm(project, argv) }
                }
                .buttonStyle(ThisMacFilledButton.primary).keyboardShortcut(.defaultAction)
                .disabled(argv == nil || (!isChange && project == nil))
                .accessibilityIdentifier("thismac.folder.confirm")
            }
        }
        .padding(Space.xl)
        .frame(width: 400)
        .background(Color.canvasRaised)
    }

    private var isChange: Bool { if case .change = mode { true } else { false } }

    private var title: Text {
        switch mode {
        case .approve: Text("thismac.folder.approveTitle")
        case .change(let project): Text(verbatim: project)
        }
    }
}

struct ThisMacRemoveConfirm: View {
    let folder: String
    let project: String
    let back: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("thismac.folder.removeTitle \(folder)").font(.sectionTitle).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            Text("thismac.folder.removeText \(project)").foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("thismac.folder.cancel", action: back).keyboardShortcut(.cancelAction)
                Button("thismac.folder.removeConfirm", action: confirm)
                    .buttonStyle(ThisMacFilledButton.destructive)
                    .accessibilityIdentifier("thismac.folder.removeConfirm")
            }
        }
        .padding(Space.xl)
        .frame(width: 400)
        .background(Color.canvasRaised)
    }
}

/// Folder paths as the person knows them: the sandbox has its own home, so „~“ comes from the user record.
enum ThisMacPath {
    static let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()

    static func short(_ path: String, home: String = home) -> String {
        path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// The system folder dialog; nil when cancelled.
    @MainActor static func choose() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "thismac.folder.panel")
        panel.prompt = String(localized: "thismac.folder.approve")
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}
#endif
