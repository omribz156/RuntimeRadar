import XCTest
@testable import RuntimeRadarCore

final class ServiceTests: XCTestCase {
    func testServiceEncodesStableJSONShape() throws {
        let service = Service(
            id: "localhost:4173",
            project: "demo-app",
            name: "front",
            host: "localhost",
            port: 4173,
            url: "http://localhost:4173",
            kind: .web,
            status: .live,
            pid: 12345,
            processName: "node",
            command: "vite --host 0.0.0.0",
            source: [.portScan, .process, .httpProbe],
            confidence: .inferred
        )

        let data = try JSONEncoder.runtimeRadar.encode([service])
        let json = String(decoding: data, as: UTF8.self)
        let compactJSON = json.replacingOccurrences(of: " ", with: "")

        XCTAssertTrue(compactJSON.contains("\"project\":\"demo-app\""))
        XCTAssertTrue(compactJSON.contains("\"status\":\"live\""))
        XCTAssertTrue(compactJSON.contains("\"port\":4173"))
    }
}
