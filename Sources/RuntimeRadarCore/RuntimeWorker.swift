import Foundation

public enum WorkerKind: String, Codable, Equatable, Sendable {
    case codex
    case claude
    case gemini
    case unknown
}

public struct RuntimeWorker: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var kind: WorkerKind
    public var pid: Int
    public var project: String?
    public var projectRoot: String?
    public var subsystem: String?
    public var session: String
    public var window: String
    public var pane: String
    public var attached: Bool
    public var currentPath: String?
    public var currentCommand: String?

    public init(
        id: String,
        name: String,
        kind: WorkerKind,
        pid: Int,
        project: String?,
        projectRoot: String?,
        subsystem: String?,
        session: String,
        window: String,
        pane: String,
        attached: Bool,
        currentPath: String?,
        currentCommand: String?
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.pid = pid
        self.project = project
        self.projectRoot = projectRoot
        self.subsystem = subsystem
        self.session = session
        self.window = window
        self.pane = pane
        self.attached = attached
        self.currentPath = currentPath
        self.currentCommand = currentCommand
    }
}

public enum WorkerDetector {
    public static func workers(from panes: [TmuxPane], projectResolver: ProjectResolving) -> [RuntimeWorker] {
        panes.compactMap { pane in
            let kind = inferKind(from: pane)
            guard kind != .unknown else { return nil }

            let project = projectResolver.project(for: pane.currentPath)
            return RuntimeWorker(
                id: pane.pane,
                name: pane.session,
                kind: kind,
                pid: pane.panePID,
                project: project?.name,
                projectRoot: project?.rootPath,
                subsystem: project?.subsystem,
                session: pane.session,
                window: pane.window,
                pane: pane.pane,
                attached: pane.attached,
                currentPath: pane.currentPath,
                currentCommand: pane.currentCommand
            )
        }
        .sorted { lhs, rhs in
            if (lhs.project ?? "") != (rhs.project ?? "") {
                return (lhs.project ?? "").localizedCaseInsensitiveCompare(rhs.project ?? "") == .orderedAscending
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func inferKind(from pane: TmuxPane) -> WorkerKind {
        let haystack = [
            pane.session,
            pane.window,
            pane.currentCommand ?? ""
        ]
        .joined(separator: " ")
        .lowercased()

        if haystack.contains("codex") { return .codex }
        if haystack.contains("claude") { return .claude }
        if haystack.contains("gemini") { return .gemini }
        return .unknown
    }
}
