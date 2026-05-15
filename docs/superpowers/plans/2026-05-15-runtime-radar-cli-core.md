# Runtime Radar CLI Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the first verified Runtime Radar slice: a SwiftPM CLI that detects local listening services, classifies HTTP services as `live`, and prints table or JSON output.

**Architecture:** Use a Swift package with a reusable `RuntimeRadarCore` library and a thin `runtime-radar` executable. The core owns service models, command execution, port parsing, HTTP probing, label merging, and final detection. The future macOS menu bar app should consume `RuntimeRadarCore` instead of shelling out to an unrelated implementation.

**Tech Stack:** Swift 5.10+, Swift Package Manager, XCTest, Foundation networking/process APIs, macOS command-line tools (`lsof`, optional `tmux`).

---

## File Structure

- Create `Package.swift`: SwiftPM package with library, executable, and tests.
- Create `Sources/RuntimeRadarCore/Service.swift`: shared service model and status/kind enums.
- Create `Sources/RuntimeRadarCore/CommandRunner.swift`: small process runner protocol plus live implementation.
- Create `Sources/RuntimeRadarCore/PortScanner.swift`: parse `lsof` output and scan listening ports.
- Create `Sources/RuntimeRadarCore/HTTPProber.swift`: classify likely web ports as `live` when HTTP responds.
- Create `Sources/RuntimeRadarCore/LabelStore.swift`: load app-managed labels from JSON if present.
- Create `Sources/RuntimeRadarCore/RuntimeDetector.swift`: merge scan, labels, and probes into final services.
- Create `Sources/runtime-radar/main.swift`: CLI argument parsing and table/JSON rendering.
- Create `Tests/RuntimeRadarCoreTests/*.swift`: focused tests for parser, probe behavior, label merge, and output model.
- Create `README.md`: project purpose, current CLI usage, and v1 scope.

## Task 1: Package Scaffold And Service Model

**Files:**
- Create: `Package.swift`
- Create: `Sources/RuntimeRadarCore/Service.swift`
- Create: `Tests/RuntimeRadarCoreTests/ServiceTests.swift`

- [ ] **Step 1: Write the service model test**

```swift
import XCTest
@testable import RuntimeRadarCore

final class ServiceTests: XCTestCase {
    func testServiceEncodesStableJSONShape() throws {
        let service = Service(
            id: "localhost:4173",
            project: "navi",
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

        XCTAssertTrue(json.contains("\"project\":\"navi\""))
        XCTAssertTrue(json.contains("\"status\":\"live\""))
        XCTAssertTrue(json.contains("\"port\":4173"))
    }
}
```

- [ ] **Step 2: Run the test and verify it fails**

Run: `swift test --filter ServiceTests`

Expected: FAIL because `Package.swift` and `RuntimeRadarCore` do not exist yet.

- [ ] **Step 3: Create the Swift package and model**

```swift
// Package.swift
// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PBJ",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "RuntimeRadarCore", targets: ["RuntimeRadarCore"]),
        .executable(name: "runtime-radar", targets: ["runtime-radar"])
    ],
    targets: [
        .target(name: "RuntimeRadarCore"),
        .executableTarget(name: "runtime-radar", dependencies: ["RuntimeRadarCore"]),
        .testTarget(name: "RuntimeRadarCoreTests", dependencies: ["RuntimeRadarCore"])
    ]
)
```

```swift
// Sources/RuntimeRadarCore/Service.swift
import Foundation

public enum ServiceKind: String, Codable, Equatable, Sendable {
    case web
    case database
    case unknown
}

public enum ServiceStatus: String, Codable, Equatable, Sendable {
    case local
    case live
}

public enum ServiceSource: String, Codable, Equatable, Sendable {
    case portScan = "port-scan"
    case process
    case httpProbe = "http-probe"
    case labelStore = "label-store"
    case tmux
}

public enum ServiceConfidence: String, Codable, Equatable, Sendable {
    case inferred
    case labeled
}

public struct Service: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var project: String?
    public var name: String
    public var host: String
    public var port: Int
    public var url: String?
    public var kind: ServiceKind
    public var status: ServiceStatus
    public var pid: Int?
    public var processName: String?
    public var command: String?
    public var source: [ServiceSource]
    public var confidence: ServiceConfidence

    public init(
        id: String,
        project: String?,
        name: String,
        host: String,
        port: Int,
        url: String?,
        kind: ServiceKind,
        status: ServiceStatus,
        pid: Int?,
        processName: String?,
        command: String?,
        source: [ServiceSource],
        confidence: ServiceConfidence
    ) {
        self.id = id
        self.project = project
        self.name = name
        self.host = host
        self.port = port
        self.url = url
        self.kind = kind
        self.status = status
        self.pid = pid
        self.processName = processName
        self.command = command
        self.source = source
        self.confidence = confidence
    }
}

public extension JSONEncoder {
    static var runtimeRadar: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
```

- [ ] **Step 4: Run test and verify it passes**

Run: `swift test --filter ServiceTests`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Package.swift Sources/RuntimeRadarCore/Service.swift Tests/RuntimeRadarCoreTests/ServiceTests.swift
git commit -m "feat: add runtime radar service model"
```

## Task 2: Parse Listening Ports From lsof

**Files:**
- Create: `Sources/RuntimeRadarCore/CommandRunner.swift`
- Create: `Sources/RuntimeRadarCore/PortScanner.swift`
- Create: `Tests/RuntimeRadarCoreTests/PortScannerTests.swift`

- [ ] **Step 1: Write parser tests**

```swift
import XCTest
@testable import RuntimeRadarCore

final class PortScannerTests: XCTestCase {
    func testParseLsofListeningTCPRows() throws {
        let output = """
        COMMAND   PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
        node    12345 sam   22u  IPv6 0xabcd      0t0  TCP *:4173 (LISTEN)
        postgres 222 sam    8u  IPv4 0xbeef      0t0  TCP 127.0.0.1:55432 (LISTEN)
        Control 333 sam   10u  IPv4 0xbeef      0t0  TCP *:7000 (LISTEN)
        """

        let rows = PortScanner.parseLsof(output)

        XCTAssertEqual(rows.map(\.port), [4173, 55432, 7000])
        XCTAssertEqual(rows[0].processName, "node")
        XCTAssertEqual(rows[0].pid, 12345)
        XCTAssertEqual(rows[1].host, "127.0.0.1")
    }
}
```

- [ ] **Step 2: Run test and verify it fails**

Run: `swift test --filter PortScannerTests`

Expected: FAIL because `PortScanner` does not exist.

- [ ] **Step 3: Implement command runner and parser**

```swift
// Sources/RuntimeRadarCore/CommandRunner.swift
import Foundation

public protocol CommandRunning: Sendable {
    func run(_ executable: String, _ arguments: [String]) throws -> String
}

public struct ProcessCommandRunner: CommandRunning {
    public init() {}

    public func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self)
    }
}
```

```swift
// Sources/RuntimeRadarCore/PortScanner.swift
import Foundation

public struct ListeningPort: Equatable, Sendable {
    public var host: String
    public var port: Int
    public var pid: Int
    public var processName: String

    public init(host: String, port: Int, pid: Int, processName: String) {
        self.host = host
        self.port = port
        self.pid = pid
        self.processName = processName
    }
}

public struct PortScanner: Sendable {
    private let runner: CommandRunning

    public init(runner: CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    public func scan() throws -> [ListeningPort] {
        let output = try runner.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN"])
        return Self.parseLsof(output)
    }

    public static func parseLsof(_ output: String) -> [ListeningPort] {
        output
            .split(separator: "\n")
            .dropFirst()
            .compactMap { parseLine(String($0)) }
            .sorted { lhs, rhs in lhs.port < rhs.port }
    }

    private static func parseLine(_ line: String) -> ListeningPort? {
        let columns = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard columns.count >= 9, let pid = Int(columns[1]) else { return nil }
        guard let nameIndex = columns.firstIndex(where: { $0.contains(":") && !$0.contains("IPv") }) else { return nil }

        let endpoint = columns[nameIndex]
        guard let colon = endpoint.lastIndex(of: ":") else { return nil }
        let rawHost = String(endpoint[..<colon])
        let rawPort = String(endpoint[endpoint.index(after: colon)...])
        guard let port = Int(rawPort) else { return nil }

        let host = rawHost == "*" ? "localhost" : rawHost
        return ListeningPort(host: host, port: port, pid: pid, processName: columns[0])
    }
}
```

- [ ] **Step 4: Run test and verify it passes**

Run: `swift test --filter PortScannerTests`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/RuntimeRadarCore/CommandRunner.swift Sources/RuntimeRadarCore/PortScanner.swift Tests/RuntimeRadarCoreTests/PortScannerTests.swift
git commit -m "feat: parse listening local ports"
```

## Task 3: Classify HTTP Services As Live

**Files:**
- Create: `Sources/RuntimeRadarCore/HTTPProber.swift`
- Create: `Tests/RuntimeRadarCoreTests/HTTPProberTests.swift`

- [ ] **Step 1: Write probe tests with a stub client**

```swift
import XCTest
@testable import RuntimeRadarCore

final class HTTPProberTests: XCTestCase {
    func testSuccessfulHTTPProbeMarksServiceLive() async {
        let prober = HTTPProber(client: StubHTTPClient(result: .success(204)))
        let result = await prober.probe(host: "localhost", port: 4173)

        XCTAssertEqual(result.status, .live)
        XCTAssertEqual(result.url, "http://localhost:4173")
    }

    func testFailedHTTPProbeKeepsServiceLocal() async {
        let prober = HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost))))
        let result = await prober.probe(host: "localhost", port: 55432)

        XCTAssertEqual(result.status, .local)
        XCTAssertEqual(result.url, nil)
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
```

- [ ] **Step 2: Run test and verify it fails**

Run: `swift test --filter HTTPProberTests`

Expected: FAIL because `HTTPProber` does not exist.

- [ ] **Step 3: Implement HTTP prober**

```swift
// Sources/RuntimeRadarCore/HTTPProber.swift
import Foundation

public protocol HTTPClient: Sendable {
    func statusCode(for url: URL) async throws -> Int
}

public struct URLSessionHTTPClient: HTTPClient {
    public init() {}

    public func statusCode(for url: URL) async throws -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 0.8
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}

public struct HTTPProbeResult: Equatable, Sendable {
    public var status: ServiceStatus
    public var url: String?
}

public struct HTTPProber: Sendable {
    private let client: HTTPClient

    public init(client: HTTPClient = URLSessionHTTPClient()) {
        self.client = client
    }

    public func probe(host: String, port: Int) async -> HTTPProbeResult {
        let urlString = "http://\(host):\(port)"
        guard let url = URL(string: urlString) else {
            return HTTPProbeResult(status: .local, url: nil)
        }

        do {
            let code = try await client.statusCode(for: url)
            if (200..<500).contains(code) {
                return HTTPProbeResult(status: .live, url: urlString)
            }
            return HTTPProbeResult(status: .local, url: nil)
        } catch {
            return HTTPProbeResult(status: .local, url: nil)
        }
    }
}
```

- [ ] **Step 4: Run test and verify it passes**

Run: `swift test --filter HTTPProberTests`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/RuntimeRadarCore/HTTPProber.swift Tests/RuntimeRadarCoreTests/HTTPProberTests.swift
git commit -m "feat: classify http services"
```

## Task 4: Merge Labels And Detect Services

**Files:**
- Create: `Sources/RuntimeRadarCore/LabelStore.swift`
- Create: `Sources/RuntimeRadarCore/RuntimeDetector.swift`
- Create: `Tests/RuntimeRadarCoreTests/RuntimeDetectorTests.swift`

- [ ] **Step 1: Write detector merge tests**

```swift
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
}

private struct StubPortScanner: PortScanning {
    let ports: [ListeningPort]
    func scan() throws -> [ListeningPort] { ports }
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
```

- [ ] **Step 2: Run test and verify it fails**

Run: `swift test --filter RuntimeDetectorTests`

Expected: FAIL because `PortScanning`, `LabelStore`, and `RuntimeDetector` do not exist.

- [ ] **Step 3: Add scanner protocol, label store, and detector**

Modify `Sources/RuntimeRadarCore/PortScanner.swift`:

```swift
public protocol PortScanning: Sendable {
    func scan() throws -> [ListeningPort]
}

extension PortScanner: PortScanning {}
```

Create `Sources/RuntimeRadarCore/LabelStore.swift`:

```swift
import Foundation

public struct ServiceLabel: Codable, Equatable, Sendable {
    public var project: String?
    public var name: String
    public var kind: ServiceKind

    public init(project: String?, name: String, kind: ServiceKind) {
        self.project = project
        self.name = name
        self.kind = kind
    }
}

public struct LabelStore: Sendable {
    private let labels: [String: ServiceLabel]

    public init(labels: [String: ServiceLabel] = [:]) {
        self.labels = labels
    }

    public static func loadDefault(fileManager: FileManager = .default) -> LabelStore {
        guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return LabelStore()
        }
        let url = support.appendingPathComponent("Runtime Radar/labels.json")
        guard let data = try? Data(contentsOf: url),
              let labels = try? JSONDecoder().decode([String: ServiceLabel].self, from: data) else {
            return LabelStore()
        }
        return LabelStore(labels: labels)
    }

    public func label(for host: String, port: Int) -> ServiceLabel? {
        labels["\(host):\(port)"] ?? labels["localhost:\(port)"]
    }
}
```

Create `Sources/RuntimeRadarCore/RuntimeDetector.swift`:

```swift
import Foundation

public struct RuntimeDetector: Sendable {
    private let scanner: PortScanning
    private let prober: HTTPProber
    private let labels: LabelStore

    public init(
        scanner: PortScanning = PortScanner(),
        prober: HTTPProber = HTTPProber(),
        labels: LabelStore = .loadDefault()
    ) {
        self.scanner = scanner
        self.prober = prober
        self.labels = labels
    }

    public func detect() async throws -> [Service] {
        let ports = try scanner.scan()
        var services: [Service] = []

        for port in ports {
            let label = labels.label(for: port.host, port: port.port)
            let probe = await prober.probe(host: port.host, port: port.port)
            let kind = label?.kind ?? (probe.status == .live ? .web : inferKind(processName: port.processName, port: port.port))
            let name = label?.name ?? inferName(processName: port.processName, port: port.port)
            var sources: [ServiceSource] = [.portScan, .process]
            if probe.status == .live { sources.append(.httpProbe) }
            if label != nil { sources.append(.labelStore) }

            services.append(Service(
                id: "\(port.host):\(port.port)",
                project: label?.project,
                name: name,
                host: port.host,
                port: port.port,
                url: probe.url,
                kind: kind,
                status: probe.status,
                pid: port.pid,
                processName: port.processName,
                command: nil,
                source: sources,
                confidence: label == nil ? .inferred : .labeled
            ))
        }

        return services.sorted { $0.port < $1.port }
    }

    private func inferKind(processName: String, port: Int) -> ServiceKind {
        let lowered = processName.lowercased()
        if lowered.contains("postgres") || port == 5432 || port == 55432 {
            return .database
        }
        return .unknown
    }

    private func inferName(processName: String, port: Int) -> String {
        let lowered = processName.lowercased()
        if lowered.contains("postgres") { return "postgres" }
        if lowered.contains("node") { return "node" }
        return "\(processName):\(port)"
    }
}
```

- [ ] **Step 4: Run test and verify it passes**

Run: `swift test --filter RuntimeDetectorTests`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/RuntimeRadarCore/PortScanner.swift Sources/RuntimeRadarCore/LabelStore.swift Sources/RuntimeRadarCore/RuntimeDetector.swift Tests/RuntimeRadarCoreTests/RuntimeDetectorTests.swift
git commit -m "feat: detect labeled local services"
```

## Task 5: Add CLI Output

**Files:**
- Create: `Sources/runtime-radar/main.swift`
- Create: `Tests/RuntimeRadarCoreTests/TableRendererTests.swift`
- Modify: `Sources/RuntimeRadarCore/Service.swift`

- [ ] **Step 1: Write table renderer test**

```swift
import XCTest
@testable import RuntimeRadarCore

final class TableRendererTests: XCTestCase {
    func testRenderTableIncludesProjectNamePortAndStatus() {
        let services = [
            Service(
                id: "localhost:4173",
                project: "navi",
                name: "front",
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

        XCTAssertTrue(table.contains("navi"))
        XCTAssertTrue(table.contains("front"))
        XCTAssertTrue(table.contains("4173"))
        XCTAssertTrue(table.contains("live"))
    }
}
```

- [ ] **Step 2: Run test and verify it fails**

Run: `swift test --filter TableRendererTests`

Expected: FAIL because `TableRenderer` does not exist.

- [ ] **Step 3: Add renderer and CLI main**

Append to `Sources/RuntimeRadarCore/Service.swift`:

```swift
public enum TableRenderer {
    public static func render(_ services: [Service]) -> String {
        var lines = ["PROJECT       NAME          ADDRESS              STATUS  KIND"]
        for service in services {
            let project = (service.project ?? "unassigned").padding(toLength: 12, withPad: " ", startingAt: 0)
            let name = service.name.padding(toLength: 13, withPad: " ", startingAt: 0)
            let address = "\(service.host):\(service.port)".padding(toLength: 20, withPad: " ", startingAt: 0)
            let status = service.status.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0)
            lines.append("\(project)\(name)\(address)\(status)\(service.kind.rawValue)")
        }
        return lines.joined(separator: "\n")
    }
}
```

```swift
// Sources/runtime-radar/main.swift
import Foundation
import RuntimeRadarCore

@main
struct RuntimeRadarCLI {
    static func main() async {
        let args = CommandLine.arguments.dropFirst()

        do {
            let services = try await RuntimeDetector().detect()
            if args.contains("--json") {
                let data = try JSONEncoder.runtimeRadar.encode(services)
                print(String(decoding: data, as: UTF8.self))
            } else {
                print(TableRenderer.render(services))
            }
        } catch {
            fputs("runtime-radar: \(error)\n", stderr)
            exit(1)
        }
    }
}
```

- [ ] **Step 4: Run tests and CLI**

Run: `swift test`

Expected: PASS.

Run: `swift run runtime-radar`

Expected: table output with any currently listening local services, including known dev ports such as `localhost:4173` when running.

Run: `swift run runtime-radar --json`

Expected: pretty JSON array.

- [ ] **Step 5: Commit**

```bash
git add Sources/runtime-radar/main.swift Sources/RuntimeRadarCore/Service.swift Tests/RuntimeRadarCoreTests/TableRendererTests.swift
git commit -m "feat: add runtime radar cli"
```

## Task 6: README And First-Slice Verification

**Files:**
- Create: `README.md`
- Modify: `docs/superpowers/specs/2026-05-15-runtime-radar-design.md` only if implementation intentionally differs from spec.

- [ ] **Step 1: Write README**

```markdown
# PBJ / Runtime Radar

Runtime Radar is a small local-dev utility that answers:

> What is running on my machine, where is it, and what does it belong to?

The first slice is a Swift CLI/core detector. The planned product is a polished macOS menu bar app that uses the same core.

## Current Status

- Detects listening local TCP ports with `lsof`.
- Classifies HTTP responders as `live`.
- Keeps non-HTTP listeners as `local`.
- Prints table or JSON output.
- Does not start, stop, or restart processes.

## Usage

```bash
swift run runtime-radar
swift run runtime-radar --json
```

## Status Meaning

- `local`: a local process is listening on the port.
- `live`: an HTTP endpoint responded on that port.

## Scope

V1 is read-only. Control-center features can come later after detection is trustworthy.
```

- [ ] **Step 2: Run full verification**

Run: `swift test`

Expected: PASS.

Run: `swift run runtime-radar --json`

Expected: valid JSON array.

Run: `git status --short`

Expected: only intended README/doc changes are uncommitted.

- [ ] **Step 3: Commit**

```bash
git add README.md docs/superpowers/specs/2026-05-15-runtime-radar-design.md
git commit -m "docs: document runtime radar cli"
```

## Self-Review

- Spec coverage: This plan implements the CLI/core detector, shared service model, local/live status, label-store merge point, table/JSON output, and read-only scope. It intentionally leaves the macOS menu bar UI for the next plan after the CLI truth engine is verified.
- Red-flag scan: no incomplete markers are left in task steps.
- Type consistency: `Service`, `ServiceStatus`, `ServiceKind`, `ServiceSource`, `LabelStore`, `HTTPProber`, `RuntimeDetector`, and `TableRenderer` names are consistent across tasks.
