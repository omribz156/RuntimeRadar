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

public struct ServiceLabelEntry: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var label: ServiceLabel

    public init(host: String, port: Int, label: ServiceLabel) {
        self.host = host
        self.port = port
        self.label = label
    }
}

public struct LabelStore: Sendable {
    public let labels: [String: ServiceLabel]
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
        guard let url = defaultURL(fileManager: fileManager) else {
            return LabelStore()
        }
        return load(from: url)
    }

    public static func defaultURL(fileManager: FileManager = .default) -> URL? {
        guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return support.appendingPathComponent("Runtime Radar/labels.json")
    }

    public static func load(from url: URL) -> LabelStore {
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

    public var entries: [ServiceLabelEntry] {
        labels.compactMap { key, label in
            guard let separator = key.lastIndex(of: ":"),
                  let port = Int(key[key.index(after: separator)...]) else {
                return nil
            }

            return ServiceLabelEntry(
                host: String(key[..<separator]),
                port: port,
                label: label
            )
        }
        .sorted { lhs, rhs in
            if lhs.port != rhs.port { return lhs.port < rhs.port }
            return lhs.host.localizedCaseInsensitiveCompare(rhs.host) == .orderedAscending
        }
    }

    public func setting(_ label: ServiceLabel, for host: String, port: Int) -> LabelStore {
        var next = labels
        next[Self.storageKey(for: host, port: port)] = label
        return LabelStore(labels: next)
    }

    public func removingLabel(for host: String, port: Int) -> LabelStore {
        var next = labels
        next.removeValue(forKey: Self.storageKey(for: host, port: port))
        next.removeValue(forKey: "\(host):\(port)")
        return LabelStore(labels: next)
    }

    public func saveDefault(fileManager: FileManager = .default) throws {
        guard let url = Self.defaultURL(fileManager: fileManager) else {
            return
        }
        try save(to: url, fileManager: fileManager)
    }

    public func save(to url: URL, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(labels)
        try data.write(to: url, options: [.atomic])
    }

    public static func storageKey(for host: String, port: Int) -> String {
        "\(storageHost(for: host)):\(port)"
    }

    private static func storageHost(for host: String) -> String {
        fallbackHosts.contains(host) ? "localhost" : host
    }
}
