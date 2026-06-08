import XCTest
@testable import RuntimeRadarCore

final class WorkerDetectorTests: XCTestCase {
    func testDetectsCodexWorkerFromTmuxPane() {
        let workers = WorkerDetector.workers(
            from: [
                TmuxPane(
                    session: "codex-jobs-worker",
                    window: "worker",
                    pane: "%1",
                    panePID: 49312,
                    currentPath: "/Users/dev/Projects/demo-app/jobs",
                    currentCommand: "codex",
                    attached: true
                )
            ],
            projectResolver: WorkerProjectResolver()
        )

        XCTAssertEqual(workers.count, 1)
        XCTAssertEqual(workers[0].kind, .codex)
        XCTAssertEqual(workers[0].pid, 49312)
        XCTAssertEqual(workers[0].project, "demo-app")
        XCTAssertEqual(workers[0].subsystem, "jobs")
    }

    func testIgnoresOrdinaryShellPane() {
        let workers = WorkerDetector.workers(
            from: [
                TmuxPane(
                    session: "server",
                    window: "zsh",
                    pane: "%2",
                    panePID: 10,
                    currentPath: "/repo",
                    currentCommand: "zsh",
                    attached: false
                )
            ],
            projectResolver: WorkerProjectResolver()
        )

        XCTAssertTrue(workers.isEmpty)
    }

    func testDetectsGeminiWorkerFromTmuxPane() {
        let workers = WorkerDetector.workers(
            from: [
                TmuxPane(
                    session: "gemini-demo-app-back",
                    window: "server",
                    pane: "%3",
                    panePID: 42,
                    currentPath: "/Users/dev/Projects/demo-app",
                    currentCommand: "node",
                    attached: false
                )
            ],
            projectResolver: WorkerProjectResolver()
        )

        XCTAssertEqual(workers.count, 1)
        XCTAssertEqual(workers[0].kind, .gemini)
        XCTAssertEqual(workers[0].name, "gemini-demo-app-back")
    }
}

private struct WorkerProjectResolver: ProjectResolving {
    func project(for path: String?) -> ProjectIdentity? {
        ProjectIdentity(name: "demo-app", rootPath: "/Users/dev/Projects/demo-app", subsystem: "jobs")
    }
}
