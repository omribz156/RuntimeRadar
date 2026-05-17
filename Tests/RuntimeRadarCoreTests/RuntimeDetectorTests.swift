import XCTest
@testable import RuntimeRadarCore

final class RuntimeDetectorTests: XCTestCase {
    func testDetectorMergesLabelsAndProbeStatus() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 4173, pid: 12345, processName: "node")
        ])
        let labels = LabelStore(labels: [
            "localhost:4173": ServiceLabel(project: "navi", name: "front", kind: .web)
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .success(200))),
            labels: labels
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services[0].project, "navi")
        XCTAssertEqual(services[0].name, "front")
        XCTAssertEqual(services[0].status, .live)
        XCTAssertEqual(services[0].confidence, .labeled)
    }

    func testDetectorFallsBackToInferredNameAndKind() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 5432, pid: 4321, processName: "postgres")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: LabelStore()
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services[0].name, "postgres")
        XCTAssertEqual(services[0].kind, .database)
        XCTAssertEqual(services[0].status, .local)
        XCTAssertEqual(services[0].confidence, .inferred)
    }

    func testDetectorSortsByPort() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 7000, pid: 1, processName: "node"),
            ListeningPort(host: "localhost", port: 4173, pid: 2, processName: "node")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: LabelStore()
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 2)
        XCTAssertEqual(services[0].port, 4173)
        XCTAssertEqual(services[1].port, 7000)
    }

    func testLabelFallbackDoesNotApplyToNonLoopbackHost() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "192.168.1.5", port: 3000, pid: 123, processName: "node")
        ])
        let labels = LabelStore(labels: [
            "localhost:3000": ServiceLabel(project: "navi", name: "front", kind: .web)
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: labels
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 1)
        XCTAssertNil(services[0].project)
        XCTAssertEqual(services[0].name, "node")
    }

    func testSortsByPortThenHostThenPidThenName() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 3000, pid: 10, processName: "node"),
            ListeningPort(host: "127.0.0.1", port: 3000, pid: 5, processName: "node"),
            ListeningPort(host: "localhost", port: 3000, pid: 5, processName: "beta"),
            ListeningPort(host: "localhost", port: 3000, pid: 5, processName: "alpha")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: LabelStore()
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 4)
        XCTAssertEqual(services[0].host, "127.0.0.1")
        XCTAssertEqual(services[0].pid, 5)
        XCTAssertEqual(services[1].host, "localhost")
        XCTAssertEqual(services[1].pid, 5)
        XCTAssertEqual(services[1].name, "alpha:3000")
        XCTAssertEqual(services[2].host, "localhost")
        XCTAssertEqual(services[2].pid, 5)
        XCTAssertEqual(services[2].name, "beta:3000")
        XCTAssertEqual(services[3].host, "localhost")
        XCTAssertEqual(services[3].pid, 10)
        XCTAssertEqual(services[3].name, "node")
    }

    func testDetectorDedupesExactListeningPortEntries() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 3000, pid: 1, processName: "node"),
            ListeningPort(host: "localhost", port: 3000, pid: 1, processName: "node"),
            ListeningPort(host: "localhost", port: 3000, pid: 2, processName: "node")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: LabelStore()
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 2)
        XCTAssertEqual(services[0].host, "localhost")
        XCTAssertEqual(services[0].port, 3000)
        XCTAssertEqual(services[0].pid, 1)
        XCTAssertEqual(services[1].pid, 2)
    }

    func testDetectorPropagatesCancellationFromProber() async {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 4173, pid: 12345, processName: "node")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cancelled)))),
            labels: LabelStore()
        )

        do {
            _ = try await detector.detect()
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testDetectorAddsTmuxMetadataForPortProcessDescendant() async throws {
        let scanner = StubPortScanner(ports: [
            ListeningPort(host: "localhost", port: 4173, pid: 300, processName: "node")
        ])
        let detector = RuntimeDetector(
            scanner: scanner,
            prober: HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost)))),
            labels: LabelStore(),
            tmuxInspector: StubTmuxInspector(panes: [
                TmuxPane(
                    session: "codex-navi-front",
                    window: "node",
                    pane: "%2",
                    panePID: 100,
                    currentPath: "/Users/sirmacm/Projects/navi",
                    currentCommand: "node",
                    attached: false
                )
            ]),
            processTreeScanner: StubProcessTreeScanner(tree: ProcessTree(parentByPID: [
                300: 200,
                200: 100
            ]))
        )

        let services = try await detector.detect()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services[0].tmux?.session, "codex-navi-front")
        XCTAssertEqual(services[0].tmux?.window, "node")
        XCTAssertEqual(services[0].tmux?.pane, "%2")
        XCTAssertEqual(services[0].tmux?.attached, false)
        XCTAssertTrue(services[0].source.contains(.tmux))
    }
}

private struct StubPortScanner: PortScanning {
    let ports: [ListeningPort]

    func scan() throws -> [ListeningPort] {
        ports
    }
}

private struct StubHTTPClient: HTTPClient {
    let result: Result<Int, Error>

    func statusCode(for url: URL) async throws -> Int {
        switch result {
        case .success(let code): return code
        case .failure(let error): throw error
        }
    }
}

private struct StubTmuxInspector: TmuxInspecting {
    let panes: [TmuxPane]

    func scan() throws -> [TmuxPane] {
        panes
    }
}

private struct StubProcessTreeScanner: ProcessTreeScanning {
    let tree: ProcessTree

    func scan() throws -> ProcessTree {
        tree
    }
}
