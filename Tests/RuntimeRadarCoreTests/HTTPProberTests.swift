import XCTest
@testable import RuntimeRadarCore

final class HTTPProberTests: XCTestCase {
    func testSuccessfulHTTPProbeMarksServiceLive() async throws {
        let prober = HTTPProber(client: StubHTTPClient(result: .success(204)))
        let result = try await prober.probe(host: "localhost", port: 4173)

        XCTAssertEqual(result.status, .live)
        XCTAssertEqual(result.url, "http://localhost:4173")
    }

    func testFailedHTTPProbeKeepsServiceLocal() async throws {
        let prober = HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cannotConnectToHost))))
        let result = try await prober.probe(host: "localhost", port: 55432)

        XCTAssertEqual(result.status, .local)
        XCTAssertEqual(result.url, nil)
    }

    func testInvalidHostReturnsLocalWithNilURL() async throws {
        let prober = HTTPProber(client: StubHTTPClient(result: .success(204)))
        let result = try await prober.probe(host: "loca lhost", port: 4173)

        XCTAssertEqual(result.status, .local)
        XCTAssertNil(result.url)
    }

    func testIPv6HostUsesBracketedURL() async throws {
        let prober = HTTPProber(client: StubHTTPClient(result: .success(204)))
        let result = try await prober.probe(host: "::1", port: 5173)

        XCTAssertEqual(result.status, .live)
        XCTAssertEqual(result.url, "http://[::1]:5173")
    }

    func testCancellationPropagates() async {
        let prober = HTTPProber(client: DelayedHTTPClient())
        let task = Task {
            try await prober.probe(host: "localhost", port: 4173)
        }

        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testURLErrorCancelledThrowsCancellationError() async {
        let prober = HTTPProber(client: StubHTTPClient(result: .failure(URLError(.cancelled))))

        do {
            _ = try await prober.probe(host: "localhost", port: 4173)
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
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

private struct DelayedHTTPClient: HTTPClient {
    func statusCode(for url: URL) async throws -> Int {
        try await Task.sleep(nanoseconds: 200_000_000)
        return 204
    }
}
