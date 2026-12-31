import AppKit
import Foundation

public enum ProfileSignInError: Error, Equatable, CustomStringConvertible {
    case alreadySignedIn(String)
    case appStillRunning
    case timedOut
    case cancelled

    public var description: String {
        switch self {
        case .alreadySignedIn(let name):
            return "\(name) already looks signed in. If its window shows the sign-in screen, "
                + "leave it open and run this again"
        case .appStillRunning:
            return "another Claude app did not quit, so sign-in was not started"
        case .timedOut:
            return "sign-in was not finished in time"
        case .cancelled:
            return "cancelled"
        }
    }
}

/// Signs in to a profile with every other Claude app closed.
///
/// The browser ends sign-in with a `claude://` link. macOS sees all profiles as
/// one app, so with several running the link can reach the wrong one.
public final class ProfileSignIn {
    public struct System {
        public var running: () throws -> [ClaudeProcess]
        /// Asks an app to quit; the app may refuse.
        public var quit: (Int32) -> Void
        /// Runs `/usr/bin/open` with these arguments.
        public var open: ([String]) throws -> Void
        public var sleep: (TimeInterval) -> Void

        public init(running: @escaping () throws -> [ClaudeProcess],
                    quit: @escaping (Int32) -> Void,
                    open: @escaping ([String]) throws -> Void,
                    sleep: @escaping (TimeInterval) -> Void) {
            self.running = running
            self.quit = quit
            self.open = open
            self.sleep = sleep
        }

        public static func live(claudeBinaryPath: String) -> System {
            System(
                running: { ClaudeProcess.parse(try ClaudeProcess.snapshot(), binaryPath: claudeBinaryPath) },
                quit: { _ = NSRunningApplication(processIdentifier: $0)?.terminate() },
                open: { arguments in
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                    p.arguments = arguments
                    try p.run()
                    p.waitUntilExit()
                },
                sleep: { Thread.sleep(forTimeInterval: $0) })
        }
    }

    private let manager: ProfileManager
    private let claudeAppPath: String
    private let system: System

    public init(manager: ProfileManager, claudeBinaryPath: String, system: System? = nil) {
        self.manager = manager
        // <app>/Contents/MacOS/Claude
        self.claudeAppPath = URL(fileURLWithPath: claudeBinaryPath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
        self.system = system ?? .live(claudeBinaryPath: claudeBinaryPath)
    }

    /// Claude records in its own config whether its window was last signed in.
    public static func isSignedIn(dataDir: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: dataDir + "/config.json"),
              let config = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return false }
        return config["windowSizeWasSignedIn"] as? Bool ?? false
    }

    /// Running Claude apps that must quit before `profile` can sign in.
    public func otherApps(than profile: Profile) throws -> [ClaudeProcess] {
        try system.running().filter { $0.dataDir != profile.dataDir }
    }

    /// Display name for an app returned by `otherApps`.
    public func name(of app: ClaudeProcess) throws -> String {
        guard let dataDir = app.dataDir else { return "Claude (regular app)" }
        return try manager.list().first { $0.dataDir == dataDir }?.name ?? dataDir
    }

    /// Quits the other apps, opens `profile`, waits for sign-in, then reopens
    /// the apps that quit — also when sign-in fails or is cancelled.
    public func run(_ profile: Profile,
                    quitTimeout: TimeInterval = 120,
                    signInTimeout: TimeInterval = 900,
                    isCancelled: () -> Bool = { false },
                    report: (String) -> Void = { _ in }) throws {
        if Self.isSignedIn(dataDir: profile.dataDir) {
            throw ProfileSignInError.alreadySignedIn(profile.name)
        }

        let others = try otherApps(than: profile)
        defer { reopen(others, report: report) }

        if !others.isEmpty {
            report("Quitting other Claude apps. If one asks to confirm, choose Quit.")
            others.forEach { system.quit($0.pid) }
            let quit = try wait(quitTimeout, isCancelled) { try self.otherApps(than: profile).isEmpty }
            if !quit { throw ProfileSignInError.appStillRunning }
        }

        try manager.launch(id: profile.id)
        report("Sign in from the \(profile.name) window.")
        let signedIn = try wait(signInTimeout, isCancelled) { Self.isSignedIn(dataDir: profile.dataDir) }
        if !signedIn { throw ProfileSignInError.timedOut }
        report("\(profile.name) is signed in.")
    }

    private func wait(_ timeout: TimeInterval, _ isCancelled: () -> Bool,
                      until done: () throws -> Bool) throws -> Bool {
        var elapsed: TimeInterval = 0
        while try !done() {
            if isCancelled() { throw ProfileSignInError.cancelled }
            if elapsed >= timeout { return false }
            system.sleep(1)
            elapsed += 1
        }
        return true
    }

    private func reopen(_ apps: [ClaudeProcess], report: (String) -> Void) {
        // Unknown is treated as "none running": a duplicate window beats a missing app.
        var open = ((try? system.running()) ?? []).map(\.dataDir)
        let profiles = (try? manager.list()) ?? []
        for app in apps where !open.contains(app.dataDir) {
            open.append(app.dataDir)
            // -n: otherwise macOS only brings the running profile to the front.
            var arguments = ["-n", "-a", claudeAppPath]
            if let dataDir = app.dataDir {
                if let profile = profiles.first(where: { $0.dataDir == dataDir }) {
                    arguments = [profile.appPath]
                } else {
                    arguments += ["--args", "--user-data-dir=\(dataDir)"]
                }
            }
            do {
                try system.open(arguments)
            } catch {
                report("Could not reopen a Claude app: \(error)")
            }
        }
    }
}
