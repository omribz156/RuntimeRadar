import XCTest
@testable import RuntimeRadarCore

final class LabelStoreTests: XCTestCase {
    func testSettingLabelStoresByHostAndPort() {
        let store = LabelStore()
            .setting(ServiceLabel(project: "demo-app", name: "front", kind: .web), for: "127.0.0.1", port: 4173)

        XCTAssertEqual(store.label(for: "127.0.0.1", port: 4173)?.project, "demo-app")
        XCTAssertEqual(store.label(for: "127.0.0.1", port: 4173)?.name, "front")
        XCTAssertEqual(store.labels["localhost:4173"]?.name, "front")
    }

    func testEntriesExposeExpectedServices() {
        let store = LabelStore(labels: [
            "localhost:3001": ServiceLabel(project: "demo-app", name: "backend", kind: .web),
            "localhost:4173": ServiceLabel(project: "demo-app", name: "frontend", kind: .web),
            "bad-key": ServiceLabel(project: nil, name: "bad", kind: .unknown)
        ])

        XCTAssertEqual(store.entries.map(\.port), [3001, 4173])
        XCTAssertEqual(store.entries[0].host, "localhost")
        XCTAssertEqual(store.entries[0].label.name, "backend")
    }

    func testRemovingLabelUsesCanonicalLoopbackHost() {
        let store = LabelStore()
            .setting(ServiceLabel(project: "demo-app", name: "front", kind: .web), for: "127.0.0.1", port: 4173)
            .removingLabel(for: "127.0.0.1", port: 4173)

        XCTAssertNil(store.label(for: "localhost", port: 4173))
        XCTAssertNil(store.label(for: "127.0.0.1", port: 4173))
        XCTAssertNil(store.labels["localhost:4173"])
    }

    func testSaveAndLoadRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = directory.appendingPathComponent("labels.json")

        let store = LabelStore()
            .setting(ServiceLabel(project: "demo-app", name: "api", kind: .web), for: "localhost", port: 3001)

        try store.save(to: url)
        let loaded = LabelStore.load(from: url)

        XCTAssertEqual(loaded.label(for: "localhost", port: 3001)?.project, "demo-app")
        XCTAssertEqual(loaded.label(for: "localhost", port: 3001)?.name, "api")

        try? FileManager.default.removeItem(at: directory)
    }
}
