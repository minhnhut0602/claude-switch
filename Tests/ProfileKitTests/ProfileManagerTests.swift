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

    func testMigrateRefusesToOverwriteKeptData() throws {
        let (mgr, base) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        try "kept".write(toFile: work.dataDir + "/session", atomically: true, encoding: .utf8)
        try mgr.remove(id: "work", deleteData: false)
        let src = base.appendingPathComponent("SourceClaude")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try "new".write(to: src.appendingPathComponent("session"), atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try mgr.migrate(name: "Work", color: "#10B981", from: src.path)) {
            XCTAssertEqual($0 as? ProfileManagerError, .dataDirExists(work.dataDir))
        }

        XCTAssertEqual(try? String(contentsOfFile: work.dataDir + "/session", encoding: .utf8), "kept")
        XCTAssertEqual(try mgr.list(), [])
    }

    func testMigrateRejectsMissingSourceWithoutCreatingProfile() throws {
        let (mgr, base) = try makeManager()
        XCTAssertThrowsError(try mgr.migrate(
            name: "Main", color: "#10B981", from: base.appendingPathComponent("nope").path))
        XCTAssertEqual(try mgr.list(), [])
    }

    func testMigrateRejectsFileAsSourceWithoutCreatingProfile() throws {
        let (mgr, base) = try makeManager()
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let file = base.appendingPathComponent("file")
        try "x".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try mgr.migrate(name: "Main", color: "#10B981", from: file.path))
        XCTAssertEqual(try mgr.list(), [])
    }

    func testMigrateLeavesNothingBehindWhenCopyFails() throws {
        let (mgr, base) = try makeManager()
        let fm = FileManager.default
        let src = base.appendingPathComponent("SourceClaude")
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        let locked = src.appendingPathComponent("locked")
        try "x".write(to: locked, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)

        XCTAssertThrowsError(try mgr.migrate(name: "Main", color: "#10B981", from: src.path))

        XCTAssertEqual(try mgr.list(), [])
        let left = try? fm.contentsOfDirectory(atPath: base.appendingPathComponent("data").path)
        XCTAssertEqual(left ?? [], [])
        // Works once the cause is fixed, with no cleanup by hand.
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path)
        XCTAssertNoThrow(try mgr.migrate(name: "Main", color: "#10B981", from: src.path))
    }

    func testMigrateCopiesThroughSymlinkedSource() throws {
        let (mgr, base) = try makeManager()
        let fm = FileManager.default
        let real = base.appendingPathComponent("Real")
        try fm.createDirectory(at: real, withIntermediateDirectories: true)
        try "token".write(to: real.appendingPathComponent("session"), atomically: true, encoding: .utf8)
        let link = base.appendingPathComponent("Link")
        try fm.createSymbolicLink(at: link, withDestinationURL: real)

        let p = try mgr.migrate(name: "Main", color: "#10B981", from: link.path)

        XCTAssertNil(try? fm.destinationOfSymbolicLink(atPath: p.dataDir))
        XCTAssertTrue(fm.fileExists(atPath: p.dataDir + "/session"))
    }

    func testMigrateRefusesWhileSourceIsInUse() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("cm-\(UUID().uuidString)")
        let regular = base.appendingPathComponent("Regular").path
        let custom = base.appendingPathComponent("Custom").path
        for dir in [regular, custom] {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        }
        let binary = base.appendingPathComponent("Claude").path
        let mgr = ProfileManager(
            store: ProfileStore(fileURL: base.appendingPathComponent("profiles.json")),
            builder: StubAppBuilder(claudeBinaryPath: binary),
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: LastLaunchedTracker(fileURL: base.appendingPathComponent("last-launched")),
            claudeDataDir: regular,
            launcher: { _ in })

        // The regular app runs without --user-data-dir.
        let app = try startProcess(named: binary, arguments: [])
        XCTAssertThrowsError(try mgr.migrate(name: "A", color: "#10B981", from: regular + "/")) {
            XCTAssertEqual($0 as? ProfileManagerError, .sourceInUse(regular + "/"))
        }
        XCTAssertNoThrow(try mgr.migrate(name: "B", color: "#10B981", from: custom))
        app.terminate()
        app.waitUntilExit()

        let profile = try startProcess(named: binary, arguments: ["--user-data-dir=\(custom)"])
        defer { profile.terminate() }
        XCTAssertThrowsError(try mgr.migrate(name: "C", color: "#10B981", from: custom)) {
            XCTAssertEqual($0 as? ProfileManagerError, .sourceInUse(custom))
        }
        XCTAssertNoThrow(try mgr.migrate(name: "D", color: "#10B981", from: regular))
        XCTAssertEqual(try mgr.list().map(\.name), ["B", "D"])
    }

    func testRemoveWithDataRefusesWhileProfileIsRunning() throws {
        let (mgr, _) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        let proc = try startProcess(usingDataDir: work.dataDir)
        defer { proc.terminate() }

        XCTAssertThrowsError(try mgr.remove(id: "work", deleteData: true)) {
            XCTAssertEqual($0 as? ProfileManagerError, .profileRunning("Work"))
        }
        try assertIntact(work, in: mgr)
    }

    func testRunningIDsListsOnlyProfilesOpenInClaude() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("cm-\(UUID().uuidString)")
        let binary = base.appendingPathComponent("Claude").path
        let mgr = ProfileManager(
            store: ProfileStore(fileURL: base.appendingPathComponent("profiles.json")),
            builder: StubAppBuilder(claudeBinaryPath: binary),
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: LastLaunchedTracker(fileURL: base.appendingPathComponent("last-launched")),
            launcher: { _ in })
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        try mgr.create(name: "Work 2", color: "#3B82F6")
        XCTAssertEqual(try mgr.runningIDs(), [])

        // The regular app must not mark any profile.
        let regular = try startProcess(named: binary, arguments: [])
        defer { regular.terminate() }
        XCTAssertEqual(try mgr.runningIDs(), [])

        let app = try startProcess(named: binary, arguments: ["--user-data-dir=\(work.dataDir)"])
        XCTAssertEqual(try mgr.runningIDs(), ["work"])

        app.terminate()
        app.waitUntilExit()
        XCTAssertEqual(try mgr.runningIDs(), [])
    }

    func testLaunchReportsFailureAndKeepsLastLaunched() throws {
        let (mgr, base) = try makeManager(launcher: ProfileManager.defaultLauncher)
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        try FileManager.default.removeItem(atPath: work.appPath)

        XCTAssertThrowsError(try mgr.launch(id: "work"))

        XCTAssertNil(LastLaunchedTracker(
            fileURL: base.appendingPathComponent("last-launched")).lastLaunchedId())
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

    func testSetColorPersistsAndRebuildsBundle() throws {
        let (mgr, _) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")
        let updated = try mgr.setColor(id: "work", color: "#000000")
        XCTAssertEqual(updated.color, "#000000")
        XCTAssertEqual(try mgr.list().first?.color, "#000000")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: updated.appPath + "/Contents/MacOS/launcher"))
    }

    func testSetColorThrowsForMissingProfile() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.setColor(id: "nope", color: "#000000"))
    }

    func testRenameMovesDataAndUpdatesStoreAndBundle() throws {
        let (mgr, _) = try makeManager()
        let old = try mgr.create(name: "Work", color: "#3B82F6")
        try "token".write(toFile: old.dataDir + "/session",
                          atomically: true, encoding: .utf8)

        let new = try mgr.rename(id: "work", to: "Job")

        XCTAssertEqual(new.id, "job")
        XCTAssertEqual(new.name, "Job")
        // Data moved to new dir.
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.dataDir + "/session"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.dataDir))
        // Old bundle gone, new bundle built.
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.appPath))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: new.appPath + "/Contents/MacOS/launcher"))
        // Store reflects new id only.
        XCTAssertEqual(try mgr.list().map(\.id), ["job"])
    }

    func testRenameUpdatesLastLaunchedPointer() throws {
        let (mgr, _) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")
        try mgr.launch(id: "work")
        _ = try mgr.rename(id: "work", to: "Job")
        // Relaunch by new id must work.
        XCTAssertNoThrow(try mgr.launch(id: "job"))
    }

    func testRenameThrowsForMissingProfile() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.rename(id: "nope", to: "Job"))
    }

    func testRenameThrowsOnSlugCollision() throws {
        let (mgr, _) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")
        _ = try mgr.create(name: "Job", color: "#10B981")
        XCTAssertThrowsError(try mgr.rename(id: "work", to: "Job")) { error in
            guard case ProfileManagerError.duplicateName = error else {
                XCTFail("Expected duplicateName, got \(error)")
                return
            }
        }
    }

    func testRenameThrowsInvalidNameWhenSlugEmpty() throws {
        let (mgr, _) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")
        XCTAssertThrowsError(try mgr.rename(id: "work", to: "!!!")) { error in
            guard case ProfileManagerError.invalidName = error else {
                XCTFail("Expected invalidName, got \(error)")
                return
            }
        }
    }

    func testRenameSameSlugRelabelsWithoutDataMove() throws {
        let (mgr, _) = try makeManager()
        let old = try mgr.create(name: "work", color: "#3B82F6")
        try "token".write(toFile: old.dataDir + "/session",
                          atomically: true, encoding: .utf8)
        // "Work" slugifies to same id "work".
        let new = try mgr.rename(id: "work", to: "Work")
        XCTAssertEqual(new.id, "work")
        XCTAssertEqual(new.name, "Work")
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.dataDir + "/session"))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: new.appPath + "/Contents/MacOS/launcher"))
        XCTAssertEqual(try mgr.list().map(\.id), ["work"])
    }

    func testRenameRefusesToOverwriteKeptData() throws {
        let (mgr, _) = try makeManager()
        let job = try mgr.create(name: "Job", color: "#10B981")
        try "kept".write(toFile: job.dataDir + "/session", atomically: true, encoding: .utf8)
        try mgr.remove(id: "job", deleteData: false)
        let work = try mgr.create(name: "Work", color: "#3B82F6")

        XCTAssertThrowsError(try mgr.rename(id: "work", to: "Job"))

        XCTAssertEqual(try? String(contentsOfFile: job.dataDir + "/session", encoding: .utf8), "kept")
        try assertIntact(work, in: mgr)
    }

    func testRenameRollsBackWhenAppCannotBeCreated() throws {
        let (mgr, base) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        // Valid as a data dir name, but too long once wrapped in "Claude - ….app".
        XCTAssertThrowsError(try mgr.rename(id: "work", to: String(repeating: "a", count: 250)))
        try assertIntact(work, in: mgr)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(
            atPath: base.appendingPathComponent("Applications").path), ["Claude - Work.app"])
    }

    func testRenameRollsBackWhenStoreCannotBeSaved() throws {
        let (mgr, base) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: base.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: base.path) }

        XCTAssertThrowsError(try mgr.rename(id: "work", to: "Job"))

        try assertIntact(work, in: mgr)
        XCTAssertEqual(try fm.contentsOfDirectory(
            atPath: base.appendingPathComponent("Applications").path), ["Claude - Work.app"])
    }

    func testRenameRefusesWhileProfileIsRunning() throws {
        let (mgr, _) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        let proc = try startProcess(usingDataDir: work.dataDir)
        defer { proc.terminate() }

        XCTAssertThrowsError(try mgr.rename(id: "work", to: "Job"))
        try assertIntact(work, in: mgr)
    }

    func testRenameIgnoresOtherRunningProfileWithSamePrefix() throws {
        let (mgr, _) = try makeManager()
        try mgr.create(name: "Work", color: "#3B82F6")
        let other = try mgr.create(name: "Work 2", color: "#3B82F6")
        let proc = try startProcess(usingDataDir: other.dataDir)
        defer { proc.terminate() }

        XCTAssertNoThrow(try mgr.rename(id: "work", to: "Job"))
    }

    func testRenameSameSlugKeepsCustomDataDir() throws {
        let (mgr, base) = try makeManager()
        let legacy = Profile(id: "work", name: "work", color: "#3B82F6",
                             dataDir: base.appendingPathComponent("legacy/work").path,
                             appPath: base.appendingPathComponent("Applications/Claude - work.app").path)
        try ProfileStore(fileURL: base.appendingPathComponent("profiles.json")).add(legacy)

        XCTAssertEqual(try mgr.rename(id: "work", to: "Work").dataDir, legacy.dataDir)
    }

    func testRenameKeepsListPosition() throws {
        let (mgr, _) = try makeManager()
        try mgr.create(name: "Work", color: "#3B82F6")
        try mgr.create(name: "Home", color: "#3B82F6")
        try mgr.rename(id: "work", to: "Job")
        XCTAssertEqual(try mgr.list().map(\.id), ["job", "home"])
    }

    func testRenameRejectsSlashInName() throws {
        let (mgr, _) = try makeManager()
        let work = try mgr.create(name: "Work", color: "#3B82F6")
        XCTAssertThrowsError(try mgr.rename(id: "work", to: "A/B")) {
            XCTAssertEqual($0 as? ProfileManagerError, .invalidName("A/B"))
        }
        try assertIntact(work, in: mgr)
    }

    func testCreateRejectsSlashInName() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.create(name: "A/B", color: "#3B82F6")) {
            XCTAssertEqual($0 as? ProfileManagerError, .invalidName("A/B"))
        }
    }

    func testSetColorRejectsInvalidColor() throws {
        let (mgr, _) = try makeManager()
        try mgr.create(name: "Work", color: "#3B82F6")
        XCTAssertThrowsError(try mgr.setColor(id: "work", color: "red")) {
            XCTAssertEqual($0 as? IconTinterError, .invalidColor("red"))
        }
        XCTAssertEqual(try mgr.list().first?.color, "#3B82F6")
    }

    func testCreateRejectsInvalidColor() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.create(name: "Work", color: "red")) {
            XCTAssertEqual($0 as? IconTinterError, .invalidColor("red"))
        }
        XCTAssertEqual(try mgr.list(), [])
    }

    private func assertIntact(_ profile: Profile, in mgr: ProfileManager,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        let fm = FileManager.default
        XCTAssertEqual(try mgr.list(), [profile], file: file, line: line)
        XCTAssertTrue(fm.fileExists(atPath: profile.dataDir), "data dir missing", file: file, line: line)
        XCTAssertTrue(fm.fileExists(atPath: profile.appPath + "/Contents/MacOS/launcher"),
                      "app missing", file: file, line: line)
    }

    /// A real process carrying the same argument Claude is launched with.
    private func startProcess(usingDataDir dir: String) throws -> Process {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "read _", "sh", "--user-data-dir=\(dir)", "--other"]
        proc.standardInput = Pipe()
        try proc.run()
        return proc
    }

    /// A real process that `ps` lists under `name`.
    private func startProcess(named name: String, arguments: [String]) throws -> Process {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = ["-c", #"exec -a "$0" /bin/bash -c 'echo; read _' sh "$@""#, name] + arguments
        proc.standardInput = Pipe()
        let ready = Pipe()
        proc.standardOutput = ready
        try proc.run()
        _ = ready.fileHandleForReading.readData(ofLength: 1)
        return proc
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
