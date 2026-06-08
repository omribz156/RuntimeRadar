import XCTest
@testable import RuntimeRadarCore

final class TmuxInspectorTests: XCTestCase {
    func testParseTmuxListPanesOutput() {
        let output = "codex-demo-app-front\tPython\t%2\t67127\t/Users/dev/Projects/demo-app\tPython\t1\n"

        let panes = TmuxInspector.parseListPanes(output)

        XCTAssertEqual(panes.count, 1)
        XCTAssertEqual(panes[0].session, "codex-demo-app-front")
        XCTAssertEqual(panes[0].window, "Python")
        XCTAssertEqual(panes[0].pane, "%2")
        XCTAssertEqual(panes[0].panePID, 67127)
        XCTAssertEqual(panes[0].currentPath, "/Users/dev/Projects/demo-app")
        XCTAssertEqual(panes[0].currentCommand, "Python")
        XCTAssertTrue(panes[0].attached)
    }

    func testProcessTreeFindsAncestors() {
        let tree = ProcessTree(parentByPID: [
            300: 200,
            200: 100,
            100: 1
        ])

        XCTAssertTrue(tree.hasAncestor(100, of: 300))
        XCTAssertTrue(tree.hasAncestor(200, of: 300))
        XCTAssertFalse(tree.hasAncestor(999, of: 300))
    }

    func testParsePSOutput() {
        let output = """
          100     1
          200   100
          300   200
        """

        let tree = ProcessTreeScanner.parsePS(output)

        XCTAssertEqual(tree.parentByPID[100], 1)
        XCTAssertEqual(tree.parentByPID[200], 100)
        XCTAssertEqual(tree.parentByPID[300], 200)
    }
}
