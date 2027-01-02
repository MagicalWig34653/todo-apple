import Foundation

// MARK: Folders, filter and comparing by size of the sync view (card EABB035C), like "Diff Between" in PhpStorm.

public struct DeployFolder: Equatable, Sendable {
    /// Server path of the folder, without a trailing slash.
    public let path: String
    public let name: String
    /// All shown files below, also in subfolders.
    public let files: [DeployCompareFile]
    public let isOpen: Bool

    /// One action for every file below that offers it; held and equal files offer none.
    public func choice(_ action: DeployFileAction) -> [String: DeployFileAction] {
        Dictionary(files.filter { $0.actions.contains(action) }.map { ($0.serverPath, action) }, uniquingKeysWith: { first, _ in first })
    }

    /// The folder actions that change at least one file.
    public var actions: [DeployFileAction] { DeployFileAction.allCases.filter { !choice($0).isEmpty } }
}

public enum DeployRow: Equatable, Sendable, Identifiable {
    case folder(DeployFolder, depth: Int)
    case file(DeployCompareFile, depth: Int)

    public var id: String {
        switch self {
        case .folder(let folder, _): "dir:\(folder.path)"
        case .file(let file, _): "file:\(file.serverPath)"
        }
    }

    public var depth: Int {
        switch self {
        case .folder(_, let depth), .file(_, let depth): depth
        }
    }
}

public enum DeployTree {
    /// Folders with more files than this start closed (a vendor/ folder would otherwise fill the view).
    public static let openLimit = 50

    /// The visible rows, folders before files; `toggled` holds the folders the person opened or closed.
    public static func rows(_ files: [DeployCompareFile], toggled: Set<String>) -> [DeployRow] {
        rows(files, below: "", depth: 0, toggled: toggled)
    }

    private static func rows(_ files: [DeployCompareFile], below prefix: String, depth: Int, toggled: Set<String>) -> [DeployRow] {
        var folders: [String: [DeployCompareFile]] = [:], here: [DeployCompareFile] = [], seen: Set<String> = []
        for file in files {
            let rest = file.serverPath.dropFirst(prefix.count)
            if let slash = rest.firstIndex(of: "/") { folders[String(rest[..<slash]), default: []].append(file) }
            // One row per server path (two repository files may be mapped onto the same one).
            else if seen.insert(file.serverPath).inserted { here.append(file) }
        }
        var out: [DeployRow] = []
        for name in folders.keys.sorted(by: before) {
            let inside = folders[name] ?? [], path = prefix + name
            let open = (inside.count <= openLimit) != toggled.contains(path)
            out.append(.folder(DeployFolder(path: path, name: name, files: inside, isOpen: open), depth: depth))
            if open { out += rows(inside, below: path + "/", depth: depth + 1, toggled: toggled) }
        }
        return out + here.sorted { before($0.serverPath, $1.serverPath) }.map { .file($0, depth: depth) }
    }

    private static func before(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .numeric], locale: Locale(identifier: "de_DE")) == .orderedAscending
    }
}

/// The kinds the switches above the files show or hide.
public enum DeployShownKind: String, CaseIterable, Sendable {
    case new, changed, same, serverOnly
}

public struct DeployFilter: Equatable, Sendable {
    /// Equal files are hidden at first.
    public var kinds: Set<DeployShownKind> = [.new, .changed, .serverOnly]
    /// A part of the path, case ignored.
    public var text = ""

    public init() {}

    public func shows(_ file: DeployCompareFile) -> Bool {
        // A file that could not be checked counts as different.
        let kind = DeployShownKind(rawValue: file.kind.rawValue) ?? .changed
        let needle = text.trimmingCharacters(in: .whitespaces)
        return kinds.contains(kind) && (needle.isEmpty || file.serverPath.range(of: needle, options: .caseInsensitive) != nil)
    }
}

/// The server compares contents; by size, files of equal size on both sides count as equal.
public enum DeployCompareMode: String, CaseIterable, Sendable {
    case content, size
}

extension [DeployCompareFile] {
    public func compared(by mode: DeployCompareMode) -> Self {
        guard mode == .size else { return self }
        return map { file in
            guard let repo = file.repoSize, let server = file.serverSize else { return file }
            return file.with(status: repo == server ? .same : .changed)
        }
    }
}

extension DeployCompareFile {
    func with(status: DeployFileStatus) -> DeployCompareFile {
        DeployCompareFile(path: path, serverPath: serverPath, status: status.rawValue, repoSize: repoSize, serverSize: serverSize,
                          serverModified: serverModified, held: held, uploadState: uploadState)
    }
}
