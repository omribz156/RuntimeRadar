import XCTest
@testable import RuntimeRadarCore

final class GitStateScannerTests: XCTestCase {
    func testGitStateScannerBuildsCleanState() {
        let scanner = GitStateScanner(runner: GitStubCommandRunner(outputs: [
            "rev-parse --abbrev-ref HEAD": "main\n",
            "status --porcelain": "",
            "rev-parse --short HEAD": "abc123\n"
        ]))

        let state = scanner.gitState(for: "/repo")

        XCTAssertEqual(state?.branch, "main")
        XCTAssertEqual(state?.status, .clean)
        XCTAssertEqual(state?.shortHash, "abc123")
    }

    func testGitStateScannerBuildsDirtyState() {
        let scanner = GitStateScanner(runner: GitStubCommandRunner(outputs: [
            "rev-parse --abbrev-ref HEAD": "feature\n",
            "status --porcelain": " M README.md\n",
            "rev-parse --short HEAD": "def456\n"
        ]))

        XCTAssertEqual(scanner.gitState(for: "/repo")?.status, .dirty)
    }
}

private struct GitStubCommandRunner: CommandRunning {
    let outputs: [String: String]

    func run(_ executable: String, _ arguments: [String]) throws -> String {
        let key = arguments.dropFirst(2).joined(separator: " ")
        return outputs[key] ?? ""
    }
}
