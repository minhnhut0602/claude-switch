import XCTest
@testable import ProfileKit

final class ProfileManagerTests: XCTestCase {
    private func makeManager(launcher: ProfileManager.Launcher? = nil) throws -> (ProfileManager, URL) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        let store = ProfileStore(fileURL: base.appendingPathComponent("profiles.json"))
        let builder = StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude")
        let tracker = LastLaunchedTracker(
            fileURL: base.appendingPathComponent("last-launched"))
        let mgr = ProfileManager(
            store: store,
            builder: builder,
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: tracker,
            launcher: launcher ?? { _ in }
        )
        return (mgr, base)
    }

    func testCreateAddsProfileAndBundle() throws {
        let (mgr, _) = try makeManager()
        let p = try mgr.create(name: "Work", color: "#3B82F6")
        XCTAssertEqual(p.id, "work")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: p.appPath + "/Contents/MacOS/launcher"))
        XCTAssertEqual(try mgr.list().map(\.id), ["work"])
    }

    func testCreateDuplicateThrows() throws {
        let (mgr, _) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")
        XCTAssertThrowsError(try mgr.create(name: "Work", color: "#000000"))
    }

    func testRemoveDeletesBundleKeepsDataByDefault() throws {
        let (mgr, _) = try makeManager()
        let p = try mgr.create(name: "Work", color: "#3B82F6")
        try FileManager.default.createDirectory(
            atPath: p.dataDir, withIntermediateDirectories: true)
        try mgr.remove(id: "work", deleteData: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: p.appPath))
        XCTAssertTrue(FileManager.default.fileExists(atPath: p.dataDir))
        XCTAssertEqual(try mgr.list(), [])
    }

    func testMigrateCopiesSourceIntoNewProfileDataDir() throws {
        let (mgr, base) = try makeManager()
        let src = base.appendingPathComponent("SourceClaude")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try "token".write(to: src.appendingPathComponent("session"),
                          atomically: true, encoding: .utf8)

        let p = try mgr.migrate(name: "Main", color: "#10B981", from: src.path)
        let copied = p.dataDir + "/session"
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied))
        // Source untouched (non-destructive).
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: src.appendingPathComponent("session").path))
    }

    func testCreateThrowsInvalidNameWhenSlugIsEmpty() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.create(name: "!!!", color: "#3B82F6")) { error in
            guard case ProfileManagerError.invalidName(let name) = error else {
                XCTFail("Expected invalidName, got \(error)")
                return
            }
            XCTAssertEqual(name, "!!!")
        }
    }

    func testCreateDetectsSlugCollisionFromDifferentName() throws {
        let (mgr, _) = try makeManager()
        try mgr.create(name: "Work", color: "#3B82F6")
        // "Work" and "Work!" both slugify to "work"
        XCTAssertThrowsError(try mgr.create(name: "Work!", color: "#10B981")) { error in
            guard case ProfileManagerError.duplicateName(let name) = error else {
                XCTFail("Expected duplicateName, got \(error)")
                return
            }
            XCTAssertEqual(name, "Work!")
        }
    }

    func testLaunchThrowsForMissingProfile() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.launch(id: "nonexistent"))
    }

    func testLaunchCallsLauncherAndRecordsLastLaunched() throws {
        let (mgr, base) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")

        var capturedPath: String?
        let spyTracker = LastLaunchedTracker(fileURL: base.appendingPathComponent("spy-ll"))
        let mgr2 = ProfileManager(
            store: ProfileStore(fileURL: base.appendingPathComponent("spy-profiles.json")),
            builder: StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude"),
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: spyTracker,
            launcher: { path in capturedPath = path }
        )
        _ = try mgr2.create(name: "Work", color: "#3B82F6")
        try mgr2.launch(id: "work")

        XCTAssertEqual(capturedPath, base.appendingPathComponent("Applications/Claude - Work.app").path)
        let recorded = LastLaunchedTracker(fileURL: base.appendingPathComponent("spy-ll")).lastLaunchedId()
        XCTAssertEqual(recorded, "work")
    }
}
