import Foundation

public enum GitWorktreeStatus: String, Codable, Equatable, Sendable {
    case clean
    case dirty
    case unknown
}

public struct GitState: Codable, Equatable, Sendable {
    public var branch: String?
    public var status: GitWorktreeStatus
    public var shortHash: String?

    public init(branch: String?, status: GitWorktreeStatus, shortHash: String?) {
        self.branch = branch
        self.status = status
        self.shortHash = shortHash
    }
}

public protocol GitStateScanning: Sendable {
    func gitState(for rootPath: String?) -> GitState?
}

public struct GitStateScanner: GitStateScanning {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func gitState(for rootPath: String?) -> GitState? {
        guard let rootPath,
              !rootPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        do {
            let branch = try trimmedGitOutput(["-C", rootPath, "rev-parse", "--abbrev-ref", "HEAD"])
            let statusOutput = try trimmedGitOutput(["-C", rootPath, "status", "--porcelain"])
            let shortHash = try trimmedGitOutput(["-C", rootPath, "rev-parse", "--short", "HEAD"])

            return GitState(
                branch: branch == "HEAD" || branch.isEmpty ? nil : branch,
                status: statusOutput.isEmpty ? .clean : .dirty,
                shortHash: shortHash.isEmpty ? nil : shortHash
            )
        } catch {
            return GitState(branch: nil, status: .unknown, shortHash: nil)
        }
    }

    private func trimmedGitOutput(_ arguments: [String]) throws -> String {
        try runner
            .run("/usr/bin/git", arguments)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct NoopGitStateScanner: GitStateScanning {
    public init() {}
    public func gitState(for rootPath: String?) -> GitState? { nil }
}
