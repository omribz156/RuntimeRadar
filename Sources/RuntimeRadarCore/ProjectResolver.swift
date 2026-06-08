import Foundation

public struct ProjectIdentity: Codable, Equatable, Sendable {
    public var name: String
    public var rootPath: String
    public var subsystem: String?

    public init(name: String, rootPath: String, subsystem: String?) {
        self.name = name
        self.rootPath = rootPath
        self.subsystem = subsystem
    }
}

public protocol ProjectResolving: Sendable {
    func project(for path: String?) -> ProjectIdentity?
}

public struct GitProjectResolver: ProjectResolving {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func project(for path: String?) -> ProjectIdentity? {
        guard let path,
              !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        do {
            let output = try runner.run("/usr/bin/git", ["-C", path, "rev-parse", "--show-toplevel"])
            let rootPath = output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rootPath.isEmpty else { return nil }

            let rootURL = URL(fileURLWithPath: rootPath)
            return ProjectIdentity(
                name: rootURL.lastPathComponent,
                rootPath: rootPath,
                subsystem: Self.subsystem(for: path, rootPath: rootPath)
            )
        } catch {
            return nil
        }
    }

    static func subsystem(for path: String, rootPath: String) -> String? {
        let standardizedPath = URL(fileURLWithPath: path).standardizedFileURL.path
        let standardizedRoot = URL(fileURLWithPath: rootPath).standardizedFileURL.path
        guard standardizedPath != standardizedRoot,
              standardizedPath.hasPrefix(standardizedRoot + "/") else {
            return nil
        }

        let remainder = standardizedPath.dropFirst(standardizedRoot.count + 1)
        return remainder.split(separator: "/").first.map(String.init)
    }
}

public struct NoopProjectResolver: ProjectResolving {
    public init() {}
    public func project(for path: String?) -> ProjectIdentity? { nil }
}
