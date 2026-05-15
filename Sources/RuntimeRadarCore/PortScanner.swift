import Foundation

public protocol PortScanning: Sendable {
    func scan() throws -> [ListeningPort]
}

public struct ListeningPort: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var pid: Int
    public var processName: String

    public init(host: String, port: Int, pid: Int, processName: String) {
        self.host = host
        self.port = port
        self.pid = pid
        self.processName = processName
    }
}

public struct PortScanner: Sendable {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func scan() throws -> [ListeningPort] {
        let output = try runner.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN"])
        return Self.parseLsof(output)
    }

    public static func parseLsof(_ output: String) -> [ListeningPort] {
        output
            .split(separator: "\n")
            .compactMap { parseLine(String($0)) }
    }

    private static func parseLine(_ line: String) -> ListeningPort? {
        let columns = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard !columns.isEmpty, columns[0] != "COMMAND" else { return nil }
        guard columns.count >= 9, let pid = Int(columns[1]) else { return nil }
        guard let nameIndex = columns.firstIndex(where: { $0.contains(":") && !$0.contains("IPv") }) else { return nil }

        let endpoint = columns[nameIndex]
        guard let colon = endpoint.lastIndex(of: ":") else { return nil }
        let rawHost = String(endpoint[..<colon])
        let rawPort = String(endpoint[endpoint.index(after: colon)...])
        guard let port = Int(rawPort) else { return nil }

        let host = rawHost == "*" ? "localhost" : rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return ListeningPort(host: host, port: port, pid: pid, processName: columns[0])
    }
}

extension PortScanner: PortScanning {}
