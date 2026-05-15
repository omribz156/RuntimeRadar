import XCTest
@testable import RuntimeRadarCore

final class LabelStoreTests: XCTestCase {
    func testSettingLabelStoresByHostAndPort() {
        let store = LabelStore()
            .setting(ServiceLabel(project: "navi", name: "front", kind: .web), for: "127.0.0.1", port: 4173)

        XCTAssertEqual(store.label(for: "127.0.0.1", port: 4173)?.project, "navi")
        XCTAssertEqual(store.label(for: "127.0.0.1", port: 4173)?.name, "front")
        XCTAssertEqual(store.labels["localhost:4173"]?.name, "front")
    }

    func testSaveAndLoadRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("labels.json")

        let store = LabelStore()
            .setting(ServiceLabel(project: "navi", name: "api", kind: .web), for: "localhost", port: 3001)

        try store.save(to: url)
        let loaded = LabelStore.load(from: url)

        XCTAssertEqual(loaded.label(for: "localhost", port: 3001)?.project, "navi")
        XCTAssertEqual(loaded.label(for: "localhost", port: 3001)?.name, "api")

        try? FileManager.default.removeItem(at: directory)
    }
}
