import Foundation

public struct ServiceLabel: Codable, Equatable, Sendable {
    public var project: String?
    public var name: String
    public var kind: ServiceKind

    public init(project: String?, name: String, kind: ServiceKind) {
        self.project = project
        self.name = name
        self.kind = kind
    }
}

public struct LabelStore: Sendable {
    private let labels: [String: ServiceLabel]
    private static let fallbackHosts: Set<String> = [
        "localhost",
        "127.0.0.1",
        "::1",
        "[::1]",
        "0.0.0.0",
        "*"
    ]

    public init(labels: [String: ServiceLabel] = [:]) {
        self.labels = labels
    }

    public static func loadDefault(fileManager: FileManager = .default) -> LabelStore {
        guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return LabelStore()
        }
        let url = support.appendingPathComponent("Runtime Radar/labels.json")
        guard let data = try? Data(contentsOf: url),
              let labels = try? JSONDecoder().decode([String: ServiceLabel].self, from: data) else {
            return LabelStore()
        }
        return LabelStore(labels: labels)
    }

    public func label(for host: String, port: Int) -> ServiceLabel? {
        labels["\(host):\(port)"]
        ?? (Self.fallbackHosts.contains(host) ? labels["localhost:\(port)"] : nil)
    }
}
