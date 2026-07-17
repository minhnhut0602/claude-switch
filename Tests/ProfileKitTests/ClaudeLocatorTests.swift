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

    func testFindsIconWhenAppExists() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Claude-\(UUID().uuidString).app")
        let resDir = root.appendingPathComponent("Contents/Resources")
        let binDir = root.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: resDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: binDir.appendingPathComponent("Claude").path, contents: Data())
        let icon = resDir.appendingPathComponent("electron.icns")
        FileManager.default.createFile(atPath: icon.path, contents: Data([1,2,3]))

        let locator = ClaudeLocator(searchPaths: [root.path])
        XCTAssertEqual(try locator.iconPath(), icon.path)
    }
}
