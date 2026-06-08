import XCTest
@testable import RuntimeRadarCore

final class CLIArgumentParserTests: XCTestCase {
    func testParsesNoArgsAsTableMode() throws {
        let mode = try parseRuntimeRadarArguments([])
        XCTAssertEqual(mode, .table)
    }

    func testParsesJsonFlag() throws {
        let mode = try parseRuntimeRadarArguments(["--json"])
        XCTAssertEqual(mode, .json)
    }

    func testParsesSnapshotFlag() throws {
        let mode = try parseRuntimeRadarArguments(["--snapshot"])
        XCTAssertEqual(mode, .snapshot)
    }

    func testHelpFlagTakesPrecedenceOverExtras() throws {
        let mode = try parseRuntimeRadarArguments(["--json", "--help", "--json"])
        XCTAssertEqual(mode, .help)
    }

    func testShortHelpFlagIsAccepted() throws {
        let mode = try parseRuntimeRadarArguments(["-h"])
        XCTAssertEqual(mode, .help)
    }

    func testUnknownArgumentReturnsUsageError() {
        XCTAssertThrowsError(try parseRuntimeRadarArguments(["--bad-flag"])) { error in
            XCTAssertTrue(error is RuntimeRadarArgumentError)
            let message = String(describing: error)
            XCTAssertTrue(message.contains("Unknown argument"))
        }
    }

    func testMultipleRecognizedArgumentsIsError() {
        XCTAssertThrowsError(try parseRuntimeRadarArguments(["--json", "--snapshot"])) { error in
            XCTAssertTrue(error is RuntimeRadarArgumentError)
            let message = String(describing: error)
            XCTAssertTrue(message.contains("Too many arguments"))
        }
    }
}
