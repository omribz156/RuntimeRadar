import Foundation

public enum ServiceKind: String, Codable, Equatable, Sendable {
    case web
    case database
    case unknown
}

public enum ServiceStatus: String, Codable, Equatable, Sendable {
    case local
    case live
    case offline
}

public enum ServiceSource: String, Codable, Equatable, Sendable {
    case portScan = "port-scan"
    case process
    case httpProbe = "http-probe"
    case labelStore = "label-store"
    case projectScan = "project-scan"
    case tmux
}

public enum ServiceConfidence: String, Codable, Equatable, Sendable {
    case inferred
    case labeled
}

public enum ServiceVisibility: String, Codable, Equatable, Sendable {
    case project
    case tool
    case system
}

public struct ServiceTmux: Codable, Equatable, Sendable {
    public var session: String
    public var window: String
    public var pane: String
    public var attached: Bool
    public var currentPath: String?
    public var currentCommand: String?

    public init(
        session: String,
        window: String,
        pane: String,
        attached: Bool,
        currentPath: String?,
        currentCommand: String?
    ) {
        self.session = session
        self.window = window
        self.pane = pane
        self.attached = attached
        self.currentPath = currentPath
        self.currentCommand = currentCommand
    }
}

public struct Service: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var project: String?
    public var projectRoot: String?
    public var subsystem: String?
    public var name: String
    public var host: String
    public var port: Int
    public var url: String?
    public var kind: ServiceKind
    public var status: ServiceStatus
    public var pid: Int?
    public var processName: String?
    public var command: String?
    public var source: [ServiceSource]
    public var confidence: ServiceConfidence
    public var tmux: ServiceTmux?
    public var visibility: ServiceVisibility

    public init(
        id: String,
        project: String?,
        projectRoot: String? = nil,
        subsystem: String? = nil,
        name: String,
        host: String,
        port: Int,
        url: String?,
        kind: ServiceKind,
        status: ServiceStatus,
        pid: Int?,
        processName: String?,
        command: String?,
        source: [ServiceSource],
        confidence: ServiceConfidence,
        tmux: ServiceTmux? = nil,
        visibility: ServiceVisibility = .tool
    ) {
        self.id = id
        self.project = project
        self.projectRoot = projectRoot
        self.subsystem = subsystem
        self.name = name
        self.host = host
        self.port = port
        self.url = url
        self.kind = kind
        self.status = status
        self.pid = pid
        self.processName = processName
        self.command = command
        self.source = source
        self.confidence = confidence
        self.tmux = tmux
        self.visibility = visibility
    }
}

public extension JSONEncoder {
    static var runtimeRadar: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

public enum TableRenderer {
    public static func render(_ services: [Service]) -> String {
        var lines = ["PROJECT\tNAME\tADDRESS\tSTATUS\tKIND"]
        for service in services {
            lines.append([
                service.project ?? "unassigned",
                service.name,
                "\(service.host):\(service.port)",
                service.status.rawValue,
                service.kind.rawValue
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }
}
