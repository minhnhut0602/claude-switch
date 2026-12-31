import XCTest
@testable import ProfileKit

final class ProfileSignInTests: XCTestCase {
    private let claude = "/Applications/Claude.app/Contents/MacOS/Claude"

    /// Stands in for the running apps: quitting removes one, opening is recorded.
    private final class FakeSystem {
        var running: [ClaudeProcess] = []
        var refusesToQuit: Set<Int32> = []
        var opened: [[String]] = []
        var elapsed: TimeInterval = 0
        var openError: Error?
        var onSleep: (TimeInterval) throws -> Void = { _ in }

        var system: ProfileSignIn.System {
            .init(
                running: { self.running },
                quit: { pid in
                    if !self.refusesToQuit.contains(pid) { self.running.removeAll { $0.pid == pid } }
                },
                open: {
                    if let error = self.openError { throw error }
                    self.opened.append($0)
                },
                sleep: { self.elapsed += $0; try? self.onSleep(self.elapsed) })
        }
    }

    private func makeSignIn(_ fake: FakeSystem) throws -> (ProfileSignIn, Profile, Profile) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        let mgr = ProfileManager(
            store: ProfileStore(fileURL: base.appendingPathComponent("profiles.json")),
            builder: StubAppBuilder(claudeBinaryPath: claude),
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: LastLaunchedTracker(fileURL: base.appendingPathComponent("last-launched")),
            launcher: { fake.opened.append([$0]) })
        let me = try mgr.create(name: "Me", color: "#3B82F6")
        let job = try mgr.create(name: "Job", color: "#3B82F6")
        return (ProfileSignIn(manager: mgr, claudeBinaryPath: claude, system: fake.system), me, job)
    }

    private func writeConfig(_ json: String, for profile: Profile) throws {
        try json.write(toFile: profile.dataDir + "/config.json", atomically: true, encoding: .utf8)
    }

    func testParsesMainProcessesOnly() {
        let ps = """
          10 1 \(claude)
          11 1 \(claude) --user-data-dir=/Users/x/my data/me
          12 1 \(claude) --user-data-dir=/Users/x/job --flag
          13 10 /Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper --user-data-dir=/x
          14 1 /bin/zsh -c grep \(claude)
        """
        XCTAssertEqual(ClaudeProcess.parse(ps, binaryPath: claude), [
            ClaudeProcess(pid: 10, dataDir: nil),
            ClaudeProcess(pid: 11, dataDir: "/Users/x/my data/me"),
            ClaudeProcess(pid: 12, dataDir: "/Users/x/job"),
        ])
    }

    func testFindsAncestors() {
        XCTAssertEqual(ClaudeProcess.ancestors(of: 30, in: "10 1 app\n20 10 zsh\n30 20 cli\n40 1 other"),
                       [20, 10, 1])
    }

    func testSignedInFollowsTheFlagClaudeWrites() throws {
        let (_, me, _) = try makeSignIn(FakeSystem())
        XCTAssertFalse(ProfileSignIn.isSignedIn(dataDir: me.dataDir))
        try writeConfig(#"{"windowSizeWasSignedIn":true}"#, for: me)
        XCTAssertTrue(ProfileSignIn.isSignedIn(dataDir: me.dataDir))
        // Claude keeps the last account after signing out.
        try writeConfig(#"{"windowSizeWasSignedIn":false,"lastKnownAccountUuid":"a"}"#, for: me)
        XCTAssertFalse(ProfileSignIn.isSignedIn(dataDir: me.dataDir))
    }

    func testQuitsOthersThenReopensThemAfterSignIn() throws {
        let fake = FakeSystem()
        let (signIn, me, job) = try makeSignIn(fake)
        let mine = ClaudeProcess(pid: 1, dataDir: me.dataDir)
        fake.running = [mine, ClaudeProcess(pid: 2, dataDir: nil), ClaudeProcess(pid: 3, dataDir: job.dataDir)]
        fake.onSleep = { elapsed in
            guard elapsed >= 5 else { return }
            XCTAssertEqual(fake.running, [mine])
            XCTAssertEqual(fake.opened, [[me.appPath]], "nothing may reopen before sign-in")
            fake.onSleep = { _ in }
            try self.writeConfig(#"{"windowSizeWasSignedIn":true}"#, for: me)
        }

        try signIn.run(me)

        XCTAssertEqual(fake.opened, [
            [me.appPath], ["-n", "-a", "/Applications/Claude.app"], [job.appPath]])
    }

    func testReopensOnlyWhatQuitWhenAnAppRefuses() throws {
        let fake = FakeSystem()
        let (signIn, me, job) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil), ClaudeProcess(pid: 3, dataDir: job.dataDir)]
        fake.refusesToQuit = [2]

        XCTAssertThrowsError(try signIn.run(me)) {
            XCTAssertEqual($0 as? ProfileSignInError, .appStillRunning)
        }
        XCTAssertEqual(fake.opened, [[job.appPath]])
    }

    func testReopensOthersOnTimeout() throws {
        let fake = FakeSystem()
        let (signIn, me, _) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil)]

        XCTAssertThrowsError(try signIn.run(me)) {
            XCTAssertEqual($0 as? ProfileSignInError, .timedOut)
        }
        XCTAssertEqual(fake.opened.last, ["-n", "-a", "/Applications/Claude.app"])
    }

    func testReopensOthersWhenCancelled() throws {
        let fake = FakeSystem()
        let (signIn, me, _) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil)]

        XCTAssertThrowsError(try signIn.run(me, isCancelled: { fake.elapsed > 3 })) {
            XCTAssertEqual($0 as? ProfileSignInError, .cancelled)
        }
        XCTAssertEqual(fake.opened.last, ["-n", "-a", "/Applications/Claude.app"])
    }

    func testDoesNotReopenAnAppTheUserAlreadyReopened() throws {
        let fake = FakeSystem()
        let (signIn, me, _) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil)]
        fake.onSleep = { elapsed in
            guard elapsed >= 5 else { return }
            fake.running = [ClaudeProcess(pid: 9, dataDir: nil)]
            try self.writeConfig(#"{"windowSizeWasSignedIn":true}"#, for: me)
        }

        try signIn.run(me)
        XCTAssertEqual(fake.opened, [[me.appPath]])
    }

    func testLiveOpenReportsFailure() {
        let live = ProfileSignIn.System.live(claudeBinaryPath: claude)
        XCTAssertThrowsError(try live.open(["/nonexistent-\(UUID().uuidString).app"]))
    }

    func testReopenFailureIsReportedAsWarning() throws {
        let fake = FakeSystem()
        let (signIn, me, _) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil)]
        fake.openError = OpenCommandError(message: "no app")
        fake.onSleep = { _ in try self.writeConfig(#"{"windowSizeWasSignedIn":true}"#, for: me) }
        var reports: [String] = [], warnings: [String] = []

        try signIn.run(me, report: { reports.append($0) }, warn: { warnings.append($0) })

        XCTAssertEqual(warnings, ["Could not reopen a Claude app: no app"])
        XCTAssertEqual(reports.last, "Me is signed in.")
    }

    func testErrorsReadWellInDialogs() {
        XCTAssertEqual((ProfileSignInError.timedOut as Error).localizedDescription,
                       "sign-in was not finished in time")
        XCTAssertEqual((IconTinterError.invalidColor("red") as Error).localizedDescription,
                       "invalid color \"red\": use a hex value like #3B82F6")
        XCTAssertEqual((ProfileStoreError.notFound("work") as Error).localizedDescription,
                       "no profile with id \"work\"")
    }

    func testRefusesWhenAlreadySignedIn() throws {
        let fake = FakeSystem()
        let (signIn, me, _) = try makeSignIn(fake)
        fake.running = [ClaudeProcess(pid: 2, dataDir: nil)]
        try writeConfig(#"{"windowSizeWasSignedIn":true}"#, for: me)

        XCTAssertThrowsError(try signIn.run(me)) {
            XCTAssertEqual($0 as? ProfileSignInError, .alreadySignedIn("Me"))
        }
        XCTAssertEqual(fake.running.count, 1)
        XCTAssertEqual(fake.opened, [])
    }
}
