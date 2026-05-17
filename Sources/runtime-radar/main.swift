import Foundation
import RuntimeRadarCore

private func printUsage() {
    print("""
runtime-radar

Usage:
  runtime-radar        Print detected services as a table
  runtime-radar --json  Print detected services as JSON
""")
}

@main
struct RuntimeRadarCLI {
    static func main() async {
        let args = CommandLine.arguments.dropFirst()

        do {
            let mode = try parseRuntimeRadarArguments(Array(args))
            if mode == .help {
                printUsage()
                return
            }

            let services = try await RuntimeDetector.live().detect()
            switch mode {
            case .help:
                return
            case .json:
                let data = try JSONEncoder.runtimeRadar.encode(services)
                print(String(decoding: data, as: UTF8.self))
            case .table:
                print(TableRenderer.render(services))
            }
        } catch RuntimeRadarArgumentError.usage(let message) {
            fputs("runtime-radar: \(message)\n", stderr)
            printUsage(to: stderr)
            exit(1)
        } catch {
            fputs("runtime-radar: \(error)\n", stderr)
            exit(1)
        }
    }
}

private func printUsage(to stream: UnsafeMutablePointer<FILE>) {
    fputs("""
runtime-radar

Usage:
  runtime-radar        Print detected services as a table
  runtime-radar --json  Print detected services as JSON
""", stream)
    fputs("\n", stream)
}
