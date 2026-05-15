import XCTest
@testable import RuntimeRadarCore

final class PortScannerTests: XCTestCase {
    func testCommandRunnerThrowsOnNonZeroExitWithStderrContext() throws {
        let runner = ProcessCommandRunner()

        do {
            _ = try runner.run("/bin/sh", ["-c", "echo failing-on-purpose 1>&2; exit 13"])
            XCTFail("Expected non-zero exit to throw")
        } catch let error as CommandRunnerError {
            if case .nonZeroExit(let status, let stderr) = error {
                XCTAssertEqual(status, 13)
                XCTAssertTrue(stderr.contains("failing-on-purpose"))
            } else {
                XCTFail("Wrong command runner error type")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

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

    func testParseLsofSkipsHeadersAndNormalizesIPv6BracketsRobustly() throws {
        let output = """
        this is a random log line
        COMMAND   PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
        node    12345 sam   22u  IPv6 0xabcd      0t0  TCP *:4173 (LISTEN)
        broken line with no fields
        web    999 root    4u  IPv6 0xabc      0t0  TCP [::1]:5173 (LISTEN)
        skipme
        """

        let rows = PortScanner.parseLsof(output)

        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].host, "localhost")
        XCTAssertEqual(rows[0].port, 4173)
        XCTAssertEqual(rows[1].host, "::1")
        XCTAssertEqual(rows[1].port, 5173)
    }
}
