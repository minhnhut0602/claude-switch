import XCTest
@testable import ProfileKit

final class DetachedProcessTests: XCTestCase {
    func testRunsInItsOwnSessionAndLogsOutput() throws {
        let log = NSTemporaryDirectory() + "cm-\(UUID().uuidString).log"
        let pid = try DetachedProcess.start(
            "/bin/sh", arguments: ["-c", "echo \"$1\"; echo err >&2; read _", "sh", "a b"], logPath: log)
        // The child leads its own session until reaped.
        XCTAssertEqual(getsid(pid), pid)
        XCTAssertNotEqual(getsid(pid), getsid(0))
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        XCTAssertEqual(try String(contentsOfFile: log, encoding: .utf8), "a b\nerr\n")
    }

    func testThrowsWhenProgramIsMissing() {
        XCTAssertThrowsError(try DetachedProcess.start(
            "/nonexistent", arguments: [], logPath: NSTemporaryDirectory() + "cm-\(UUID().uuidString).log"))
    }
}
