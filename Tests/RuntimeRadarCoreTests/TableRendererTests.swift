import XCTest
@testable import RuntimeRadarCore

final class TableRendererTests: XCTestCase {
    func testRenderTableIncludesTabSeparatedHeaderAndColumns() {
        let services = [
            Service(
                id: "localhost:4173",
                project: "demo-app",
                name: "front-end",
                host: "localhost",
                port: 4173,
                url: "http://localhost:4173",
                kind: .web,
                status: .live,
                pid: 12345,
                processName: "node",
                command: nil,
                source: [.portScan, .process, .httpProbe],
                confidence: .labeled
            )
        ]

        let table = TableRenderer.render(services)
        let lines = table.split(separator: "\n")

        XCTAssertEqual(lines[0], "PROJECT\tNAME\tADDRESS\tSTATUS\tKIND")
        XCTAssertEqual(lines[1], "demo-app\tfront-end\tlocalhost:4173\tlive\tweb")
    }

    func testRenderKeepsLongAndUnicodeValuesWithoutTruncation() {
        let services = [
            Service(
                id: "localhost:8000",
                project: "project-with-a-very-long-name",
                name: "service-name-with-emoji-😀😀😀",
                host: "127.0.0.1",
                port: 8000,
                url: "http://127.0.0.1:8000",
                kind: .database,
                status: .local,
                pid: 99,
                processName: "postgres",
                command: nil,
                source: [.portScan, .process],
                confidence: .inferred
            )
        ]

        let table = TableRenderer.render(services)
        let line = table.split(separator: "\n")[1]

        XCTAssertTrue(line.contains("project-with-a-very-long-name"))
        XCTAssertTrue(line.contains("service-name-with-emoji-😀😀😀"))
        XCTAssertFalse(line.contains("…"))
    }
}
