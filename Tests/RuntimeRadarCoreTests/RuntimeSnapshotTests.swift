import XCTest
@testable import RuntimeRadarCore

final class RuntimeSnapshotTests: XCTestCase {
    func testSnapshotGroupsProjectsToolsAndSystemServices() {
        let services = [
            service(project: "demo-app", root: "/Users/dev/Projects/demo-app", port: 4173, visibility: .project),
            service(name: "node", port: 3000, visibility: .tool),
            service(name: "ControlCe:5000", port: 5000, visibility: .system)
        ]
        let workers = [
            RuntimeWorker(
                id: "%1",
                name: "codex-jobs-worker",
                kind: .codex,
                pid: 49312,
                project: "demo-app",
                projectRoot: "/Users/dev/Projects/demo-app",
                subsystem: "jobs",
                session: "codex-jobs-worker",
                window: "worker",
                pane: "%1",
                attached: true,
                currentPath: "/Users/dev/Projects/demo-app/jobs",
                currentCommand: "codex"
            )
        ]

        let snapshot = RuntimeSnapshot.build(
            from: services,
            workers: workers,
            gitStateScanner: SnapshotGitScanner()
        )

        XCTAssertEqual(snapshot.projects.count, 1)
        XCTAssertEqual(snapshot.projects[0].name, "demo-app")
        XCTAssertEqual(snapshot.projects[0].rootPath, "/Users/dev/Projects/demo-app")
        XCTAssertEqual(snapshot.projects[0].gitState?.status, .clean)
        XCTAssertEqual(snapshot.projects[0].services.map(\.port), [4173])
        XCTAssertEqual(snapshot.projects[0].workers.map(\.name), ["codex-jobs-worker"])
        XCTAssertEqual(snapshot.tools.map(\.port), [3000])
        XCTAssertEqual(snapshot.system.map(\.port), [5000])
    }
}

private struct SnapshotGitScanner: GitStateScanning {
    func gitState(for rootPath: String?) -> GitState? {
        GitState(branch: "main", status: .clean, shortHash: "abc123")
    }
}

private func service(
    project: String? = nil,
    root: String? = nil,
    name: String = "front",
    port: Int,
    visibility: ServiceVisibility
) -> Service {
    Service(
        id: "localhost:\(port)",
        project: project,
        projectRoot: root,
        name: name,
        host: "localhost",
        port: port,
        url: nil,
        kind: .web,
        status: .live,
        pid: port,
        processName: name,
        command: nil,
        source: [.portScan, .process],
        confidence: .inferred,
        visibility: visibility
    )
}
