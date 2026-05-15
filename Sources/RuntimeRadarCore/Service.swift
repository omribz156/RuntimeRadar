import Foundation

public enum ServiceKind: String, Codable, Equatable, Sendable {
    case web
    case database
    case unknown
}

public enum ServiceStatus: String, Codable, Equatable, Sendable {
    case local
    case live
}

public enum ServiceSource: String, Codable, Equatable, Sendable {
    case portScan = "port-scan"
    case process
    case httpProbe = "http-probe"
    case labelStore = "label-store"
    case tmux
}

public enum ServiceConfidence: String, Codable, Equatable, Sendable {
    case inferred
    case labeled
}

public struct Service: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var project: String?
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

    public init(
        id: String,
        project: String?,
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
        confidence: ServiceConfidence
    ) {
        self.id = id
        self.project = project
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
