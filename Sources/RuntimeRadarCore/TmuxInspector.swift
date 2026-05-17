import Foundation

public struct TmuxPane: Equatable, Sendable {
    public var session: String
    public var window: String
    public var pane: String
    public var panePID: Int
    public var currentPath: String?
    public var currentCommand: String?
    public var attached: Bool

    public init(
        session: String,
        window: String,
        pane: String,
        panePID: Int,
        currentPath: String?,
        currentCommand: String?,
        attached: Bool
    ) {
        self.session = session
        self.window = window
        self.pane = pane
        self.panePID = panePID
        self.currentPath = currentPath
        self.currentCommand = currentCommand
        self.attached = attached
    }
}

public protocol TmuxInspecting: Sendable {
    func scan() throws -> [TmuxPane]
}

public struct TmuxInspector: TmuxInspecting {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func scan() throws -> [TmuxPane] {
        let format = [
            "#{session_name}",
            "#{window_name}",
            "#{pane_id}",
            "#{pane_pid}",
            "#{pane_current_path}",
            "#{pane_current_command}",
            "#{session_attached}"
        ].joined(separator: "\t")

        let output = try runner.run("/usr/bin/env", ["tmux", "list-panes", "-a", "-F", format])
        return Self.parseListPanes(output)
    }

    public static func parseListPanes(_ output: String) -> [TmuxPane] {
        output
            .split(separator: "\n", omittingEmptySubsequences: true)
            .compactMap { parseLine(String($0)) }
    }

    private static func parseLine(_ line: String) -> TmuxPane? {
        let columns = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard columns.count >= 7, let panePID = Int(columns[3]) else { return nil }

        return TmuxPane(
            session: columns[0],
            window: columns[1],
            pane: columns[2],
            panePID: panePID,
            currentPath: columns[4].isEmpty ? nil : columns[4],
            currentCommand: columns[5].isEmpty ? nil : columns[5],
            attached: columns[6] != "0"
        )
    }
}

public struct NoopTmuxInspector: TmuxInspecting {
    public init() {}
    public func scan() throws -> [TmuxPane] { [] }
}

public struct ProcessTree: Equatable, Sendable {
    public var parentByPID: [Int: Int]

    public init(parentByPID: [Int: Int]) {
        self.parentByPID = parentByPID
    }

    public func hasAncestor(_ ancestor: Int, of pid: Int) -> Bool {
        var current = pid
        var seen = Set<Int>()

        while let parent = parentByPID[current], seen.insert(current).inserted {
            if parent == ancestor { return true }
            current = parent
        }

        return false
    }
}

public protocol ProcessTreeScanning: Sendable {
    func scan() throws -> ProcessTree
}

public struct ProcessTreeScanner: ProcessTreeScanning {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func scan() throws -> ProcessTree {
        let output = try runner.run("/bin/ps", ["-axo", "pid=,ppid="])
        return Self.parsePS(output)
    }

    public static func parsePS(_ output: String) -> ProcessTree {
        var parentByPID: [Int: Int] = [:]

        for line in output.split(separator: "\n") {
            let columns = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard columns.count >= 2,
                  let pid = Int(columns[0]),
                  let ppid = Int(columns[1]) else {
                continue
            }
            parentByPID[pid] = ppid
        }

        return ProcessTree(parentByPID: parentByPID)
    }
}

public struct EmptyProcessTreeScanner: ProcessTreeScanning {
    public init() {}
    public func scan() throws -> ProcessTree { ProcessTree(parentByPID: [:]) }
}
