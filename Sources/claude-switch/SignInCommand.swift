import Foundation
import ProfileKit

private var interrupted: sig_atomic_t = 0

enum SignInCommand {
    /// Set on the copy that keeps running after the terminal's own app quits.
    private static let detachedFlag = "--detached"

    static func run(_ args: [String], manager: ProfileManager, claudeBinaryPath: String,
                    logPath: String) throws -> Int32 {
        let name = args[0]
        guard let profile = try manager.list().first(where: { $0.id == Profile.slugify(name) }) else {
            throw ProfileStoreError.notFound(name)
        }
        if ProfileSignIn.isSignedIn(dataDir: profile.dataDir) {
            throw ProfileSignInError.alreadySignedIn(profile.name)
        }
        let signIn = ProfileSignIn(manager: manager, claudeBinaryPath: claudeBinaryPath)
        let detached = args.contains(detachedFlag)

        let others = try signIn.otherApps(than: profile)
        if !others.isEmpty, !args.contains("--yes") {
            print("These apps will quit, then reopen after you sign in:")
            for app in others { print("  \(try signIn.name(of: app))") }
            print("Claude sessions running in them will be interrupted. Continue? [y/N] ", terminator: "")
            fflush(stdout)
            guard readLine()?.lowercased() == "y" else {
                print("Cancelled.")
                return 1
            }
        }

        if !detached {
            let ancestors = ClaudeProcess.ancestors(of: getpid(), in: try ClaudeProcess.snapshot())
            if others.contains(where: { ancestors.contains($0.pid) }) {
                try DetachedProcess.start(
                    Bundle.main.executablePath ?? CommandLine.arguments[0],
                    arguments: ["signin", profile.id, "--yes", detachedFlag], logPath: logPath)
                print("This terminal belongs to an app that is about to quit, so sign-in continues in the background.")
                print("Sign in from the \(profile.name) window. Log: \(logPath)")
                return 0
            }
        }

        for sig in [SIGINT, SIGTERM, SIGHUP] { signal(sig) { _ in interrupted = 1 } }
        if !detached { print("Press Ctrl-C to stop and reopen the other apps.") }
        let report: (String) -> Void = { message in
            print(message)
            fflush(stdout)
            if detached { notify(message) }
        }
        do {
            try signIn.run(profile, isCancelled: { interrupted != 0 }, report: report)
        } catch let error as ProfileSignInError {
            if detached { notify("Sign-in stopped: \(error)") }
            throw error
        }
        return 0
    }

    private static func notify(_ message: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "on run argv",
                       "-e", "display notification (item 1 of argv) with title \"Claude Switch\"",
                       "-e", "end run", message]
        guard (try? p.run()) != nil else { return }
        p.waitUntilExit()
    }
}
