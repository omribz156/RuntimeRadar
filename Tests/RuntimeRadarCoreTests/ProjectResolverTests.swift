import XCTest
@testable import RuntimeRadarCore

final class ProjectResolverTests: XCTestCase {
    func testGitProjectResolverBuildsProjectIdentity() {
        let resolver = GitProjectResolver(runner: StubCommandRunner(output: "/Users/dev/Projects/demo-app\n"))

        let project = resolver.project(for: "/Users/dev/Projects/demo-app/jobs")

        XCTAssertEqual(project?.name, "demo-app")
        XCTAssertEqual(project?.rootPath, "/Users/dev/Projects/demo-app")
        XCTAssertEqual(project?.subsystem, "jobs")
    }

    func testGitProjectResolverReturnsNilOutsideGitRepo() {
        let resolver = GitProjectResolver(runner: StubCommandRunner(error: StubError.notGitRepo))

        XCTAssertNil(resolver.project(for: "/tmp/random"))
    }

    func testSubsystemIsNilAtProjectRoot() {
        XCTAssertNil(GitProjectResolver.subsystem(
            for: "/Users/dev/Projects/demo-app",
            rootPath: "/Users/dev/Projects/demo-app"
        ))
    }
}

private struct StubCommandRunner: CommandRunning {
    var output: String = ""
    var error: Error?

    func run(_ executable: String, _ arguments: [String]) throws -> String {
        if let error { throw error }
        return output
    }
}

private enum StubError: Error {
    case notGitRepo
}
