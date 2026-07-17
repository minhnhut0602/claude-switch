import XCTest
@testable import ProfileKit

final class ClaudeLocatorTests: XCTestCase {
    func testFindsBinaryWhenAppExists() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Claude-\(UUID().uuidString).app")
        let binDir = root.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let bin = binDir.appendingPathComponent("Claude")
        FileManager.default.createFile(atPath: bin.path, contents: Data())

        let locator = ClaudeLocator(searchPaths: [root.path])
        XCTAssertEqual(try locator.binaryPath(), bin.path)
    }

    func testThrowsWhenMissing() {
        let locator = ClaudeLocator(searchPaths: ["/nonexistent/Claude.app"])
        XCTAssertThrowsError(try locator.binaryPath())
    }
}
