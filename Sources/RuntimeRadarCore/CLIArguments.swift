import Foundation

public enum RuntimeRadarCLIArguments: String, Equatable, Sendable {
    case table
    case json
    case help
}

public enum RuntimeRadarArgumentError: Error, Equatable, CustomStringConvertible {
    case usage(message: String)
    
    public var description: String {
        switch self {
        case .usage(let message):
            return message
        }
    }
}

public func parseRuntimeRadarArguments(_ args: [String]) throws -> RuntimeRadarCLIArguments {
    let hasHelp = args.contains("--help") || args.contains("-h")
    let nonHelpArgs = args.filter { $0 != "--help" && $0 != "-h" }

    if hasHelp {
        return .help
    }

    guard !nonHelpArgs.isEmpty else {
        return .table
    }

    if nonHelpArgs.count == 1, nonHelpArgs[0] == "--json" {
        return .json
    }

    let unknownFlags = nonHelpArgs.filter { $0 != "--json" }
    if unknownFlags.isEmpty {
        throw RuntimeRadarArgumentError.usage(message: "Too many arguments. Use --json or --help.")
    }

    throw RuntimeRadarArgumentError.usage(message: "Unknown argument(s): \(unknownFlags.joined(separator: ", ")).")
}
