import Foundation

public enum RuntimeRadarCLIArguments: String, Equatable, Sendable {
    case table
    case json
    case snapshot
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

    if nonHelpArgs.count == 1 {
        switch nonHelpArgs[0] {
        case "--json":
            return .json
        case "--snapshot":
            return .snapshot
        default:
            break
        }
    }

    let knownFlags = Set(["--json", "--snapshot"])
    let unknownFlags = nonHelpArgs.filter { !knownFlags.contains($0) }
    if unknownFlags.isEmpty {
        throw RuntimeRadarArgumentError.usage(message: "Too many arguments. Use --json, --snapshot, or --help.")
    }

    throw RuntimeRadarArgumentError.usage(message: "Unknown argument(s): \(unknownFlags.joined(separator: ", ")).")
}
