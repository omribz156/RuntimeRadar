import Foundation

public enum CommandRunnerError: Error {
    case nonZeroExit(status: Int32, stderr: String)
}

public protocol CommandRunning: Sendable {
    func run(_ executable: String, _ arguments: [String]) throws -> String
}

public struct ProcessCommandRunner: CommandRunning {
    public init() {}

    public func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        let errorPipe = Pipe()
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(decoding: data, as: UTF8.self)
        let stderr = String(decoding: errorData, as: UTF8.self)

        guard process.terminationStatus == 0 else {
            throw CommandRunnerError.nonZeroExit(status: process.terminationStatus, stderr: stderr)
        }

        return stdout
    }
}
