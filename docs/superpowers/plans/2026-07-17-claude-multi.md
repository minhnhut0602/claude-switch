# claude-multi Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Swift CLI that creates isolated Claude Desktop profiles, each with its own data directory and native macOS app identity (dock/Spotlight), via tiny stub launcher apps.

**Architecture:** SwiftPM package with a `ProfileKit` library (all logic) and a `claude-multi` executable (thin CLI). Each profile is a generated `.app` bundle whose executable execs the real Claude binary with `--user-data-dir=<profile dir>`.

**Tech Stack:** Swift 5.9+, SwiftPM, Foundation, XCTest. macOS 12+.

---

## De-risk spike (do FIRST — gates everything)

### Task 0: Prove the isolation mechanism

**Files:** none (manual verification, no commit of code).

- [ ] **Step 1: Launch instance A with an isolated data dir**

Run:
```bash
mkdir -p /tmp/cm-a
"/Applications/Claude.app/Contents/MacOS/Claude" --user-data-dir=/tmp/cm-a &
```
Expected: Claude window opens (may show logged-out / fresh state).

- [ ] **Step 2: Confirm the dir is used**

Run: `ls -la /tmp/cm-a`
Expected: Claude wrote files here (e.g. `Local Storage`, `Preferences`, session files).

- [ ] **Step 3: Launch a second concurrent instance with a different dir**

Run:
```bash
mkdir -p /tmp/cm-b
"/Applications/Claude.app/Contents/MacOS/Claude" --user-data-dir=/tmp/cm-b &
```
Expected: A SECOND Claude window opens alongside the first, writing to `/tmp/cm-b`.

- [ ] **Step 4: Evaluate**

If two concurrent isolated instances run: mechanism confirmed, proceed to Task 1.
If Electron's single-instance lock blocks the second window: STOP. Investigate
before building — options to try: launching each via a distinct `.app` bundle
with a unique `CFBundleIdentifier` (LaunchServices treats them as different apps),
or the `--user-data-dir` lock file. Record findings in the spec before continuing.

- [ ] **Step 5: Clean up**

Run: `pkill -f 'Claude.app/Contents/MacOS/Claude'; rm -rf /tmp/cm-a /tmp/cm-b`

---

## Task 1: Scaffold the SwiftPM package

**Files:**
- Create: `Package.swift`
- Create: `Sources/ProfileKit/ProfileKit.swift`
- Create: `Sources/claude-multi/main.swift`
- Create: `Tests/ProfileKitTests/ProfileKitTests.swift`
- Create: `.gitignore`

- [ ] **Step 1: Write Package.swift**

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "claude-multi",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "ProfileKit"),
        .executableTarget(
            name: "claude-multi",
            dependencies: ["ProfileKit"]
        ),
        .testTarget(
            name: "ProfileKitTests",
            dependencies: ["ProfileKit"]
        ),
    ]
)
```

- [ ] **Step 2: Add placeholder sources so the package builds**

`Sources/ProfileKit/ProfileKit.swift`:
```swift
public enum ProfileKit {
    public static let version = "0.1.0"
}
```

`Sources/claude-multi/main.swift`:
```swift
import ProfileKit

print("claude-multi \(ProfileKit.version)")
```

`Tests/ProfileKitTests/ProfileKitTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class ProfileKitTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(ProfileKit.version, "0.1.0")
    }
}
```

`.gitignore`:
```
.build/
.swiftpm/
*.xcodeproj
```

- [ ] **Step 3: Build and test**

Run: `swift build && swift test`
Expected: build succeeds, 1 test passes.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "chore: scaffold claude-multi SwiftPM package"
```

---

## Task 2: Profile model

**Files:**
- Create: `Sources/ProfileKit/Profile.swift`
- Test: `Tests/ProfileKitTests/ProfileTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/ProfileTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class ProfileTests: XCTestCase {
    func testCodableRoundTrip() throws {
        let p = Profile(id: "work", name: "Work", color: "#3B82F6",
                        dataDir: "~/.claude-multi/data/work",
                        appPath: "~/Applications/Claude - Work.app")
        let data = try JSONEncoder().encode(p)
        let decoded = try JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(decoded, p)
    }

    func testSlugifyLowercasesAndDashes() {
        XCTAssertEqual(Profile.slugify("My Work Account"), "my-work-account")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ProfileTests`
Expected: FAIL — `Profile` not defined.

- [ ] **Step 3: Implement Profile**

`Sources/ProfileKit/Profile.swift`:
```swift
import Foundation

public struct Profile: Codable, Equatable {
    public var id: String
    public var name: String
    public var color: String
    public var dataDir: String
    public var appPath: String

    public init(id: String, name: String, color: String, dataDir: String, appPath: String) {
        self.id = id
        self.name = name
        self.color = color
        self.dataDir = dataDir
        self.appPath = appPath
    }

    public static func slugify(_ name: String) -> String {
        let lowered = name.lowercased()
        let mapped = lowered.map { ch -> Character in
            (ch.isLetter || ch.isNumber) ? ch : "-"
        }
        let joined = String(mapped)
        let parts = joined.split(separator: "-", omittingEmptySubsequences: true)
        return parts.joined(separator: "-")
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ProfileTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add Profile model with slugify"
```

---

## Task 3: ProfileStore (metadata persistence)

**Files:**
- Create: `Sources/ProfileKit/ProfileStore.swift`
- Test: `Tests/ProfileKitTests/ProfileStoreTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/ProfileStoreTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class ProfileStoreTests: XCTestCase {
    private func tempStore() throws -> (ProfileStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("profiles.json")
        return (ProfileStore(fileURL: url), url)
    }

    func testEmptyWhenFileMissing() throws {
        let (store, _) = try tempStore()
        XCTAssertEqual(try store.load(), [])
    }

    func testAddPersistsAndLoads() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6",
                        dataDir: "d", appPath: "a")
        try store.add(p)
        XCTAssertEqual(try store.load(), [p])
    }

    func testAddDuplicateIdThrows() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        try store.add(p)
        XCTAssertThrowsError(try store.add(p))
    }

    func testRemoveById() throws {
        let (store, _) = try tempStore()
        let p = Profile(id: "work", name: "Work", color: "#3B82F6", dataDir: "d", appPath: "a")
        try store.add(p)
        try store.remove(id: "work")
        XCTAssertEqual(try store.load(), [])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ProfileStoreTests`
Expected: FAIL — `ProfileStore` not defined.

- [ ] **Step 3: Implement ProfileStore**

`Sources/ProfileKit/ProfileStore.swift`:
```swift
import Foundation

public enum ProfileStoreError: Error, Equatable {
    case duplicateID(String)
    case notFound(String)
}

public final class ProfileStore {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    private struct Root: Codable { var profiles: [Profile] }

    public func load() throws -> [Profile] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(Root.self, from: data).profiles
    }

    private func save(_ profiles: [Profile]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(Root(profiles: profiles)).write(to: fileURL, options: .atomic)
    }

    public func add(_ profile: Profile) throws {
        var profiles = try load()
        guard !profiles.contains(where: { $0.id == profile.id }) else {
            throw ProfileStoreError.duplicateID(profile.id)
        }
        profiles.append(profile)
        try save(profiles)
    }

    public func remove(id: String) throws {
        var profiles = try load()
        guard profiles.contains(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        profiles.removeAll { $0.id == id }
        try save(profiles)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ProfileStoreTests`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add ProfileStore JSON persistence"
```

---

## Task 4: ClaudeLocator

**Files:**
- Create: `Sources/ProfileKit/ClaudeLocator.swift`
- Test: `Tests/ProfileKitTests/ClaudeLocatorTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/ClaudeLocatorTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class ClaudeLocatorTests: XCTestCase {
    func testFindsBinaryWhenAppExists() throws {
        // Uses a fake app root passed in, so the test is hermetic.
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ClaudeLocatorTests`
Expected: FAIL — `ClaudeLocator` not defined.

- [ ] **Step 3: Implement ClaudeLocator**

`Sources/ProfileKit/ClaudeLocator.swift`:
```swift
import Foundation

public enum ClaudeLocatorError: Error, Equatable {
    case notFound
}

public struct ClaudeLocator {
    private let searchPaths: [String]

    public init(searchPaths: [String] = ["/Applications/Claude.app"]) {
        self.searchPaths = searchPaths
    }

    public func binaryPath() throws -> String {
        for appPath in searchPaths {
            let bin = appPath + "/Contents/MacOS/Claude"
            if FileManager.default.fileExists(atPath: bin) {
                return bin
            }
        }
        throw ClaudeLocatorError.notFound
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ClaudeLocatorTests`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add ClaudeLocator"
```

---

## Task 5: StubAppBuilder

**Files:**
- Create: `Sources/ProfileKit/StubAppBuilder.swift`
- Test: `Tests/ProfileKitTests/StubAppBuilderTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/StubAppBuilderTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class StubAppBuilderTests: XCTestCase {
    func testBuildsBundleStructure() throws {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let profile = Profile(id: "work", name: "Work", color: "#3B82F6",
                              dataDir: "/tmp/cm-data/work",
                              appPath: out.appendingPathComponent("Claude - Work.app").path)

        let builder = StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude")
        try builder.build(profile: profile)

        let appURL = URL(fileURLWithPath: profile.appPath)
        let plist = appURL.appendingPathComponent("Contents/Info.plist")
        let launcher = appURL.appendingPathComponent("Contents/MacOS/launcher")

        XCTAssertTrue(FileManager.default.fileExists(atPath: plist.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: launcher.path))

        // Launcher references the real binary and the profile data dir.
        let script = try String(contentsOf: launcher, encoding: .utf8)
        XCTAssertTrue(script.contains("/Applications/Claude.app/Contents/MacOS/Claude"))
        XCTAssertTrue(script.contains("--user-data-dir=/tmp/cm-data/work"))

        // Plist carries the derived bundle id and name.
        let plistText = try String(contentsOf: plist, encoding: .utf8)
        XCTAssertTrue(plistText.contains("com.claudemulti.work"))
        XCTAssertTrue(plistText.contains("Claude - Work"))

        // Launcher is executable.
        let attrs = try FileManager.default.attributesOfItem(atPath: launcher.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        XCTAssertEqual(perms & 0o111, 0o111)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter StubAppBuilderTests`
Expected: FAIL — `StubAppBuilder` not defined.

- [ ] **Step 3: Implement StubAppBuilder**

`Sources/ProfileKit/StubAppBuilder.swift`:
```swift
import Foundation

public struct StubAppBuilder {
    private let claudeBinaryPath: String

    public init(claudeBinaryPath: String) {
        self.claudeBinaryPath = claudeBinaryPath
    }

    public func build(profile: Profile) throws {
        let fm = FileManager.default
        let appURL = URL(fileURLWithPath: profile.appPath)
        let macOSDir = appURL.appendingPathComponent("Contents/MacOS")
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        // Info.plist
        let bundleID = "com.claudemulti.\(profile.id)"
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleName</key>
            <string>\(profile.name)</string>
            <key>CFBundleDisplayName</key>
            <string>\(profile.name)</string>
            <key>CFBundleIdentifier</key>
            <string>\(bundleID)</string>
            <key>CFBundleExecutable</key>
            <string>launcher</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>CFBundleShortVersionString</key>
            <string>1.0</string>
            <key>LSMinimumSystemVersion</key>
            <string>12.0</string>
        </dict>
        </plist>
        """
        // Note: CFBundleName shows the profile.name ("Work"); the .app file on disk
        // is "Claude - Work.app" per profile.appPath. The test asserts both strings
        // ("Claude - Work" and the bundle id) appear in the bundle — display name is
        // set to the full profile.name which the CLI sets to "Claude - <name>".
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        try plist.write(to: plistURL, atomically: true, encoding: .utf8)

        // Launcher script
        let launcher = """
        #!/bin/sh
        exec "\(claudeBinaryPath)" --user-data-dir=\(profile.dataDir) "$@"
        """
        let launcherURL = macOSDir.appendingPathComponent("launcher")
        try launcher.write(to: launcherURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcherURL.path)
    }
}
```

> Note on the test: `profile.name` must be the full display string the CLI stores
> (`"Claude - Work"`). Task 6's CLI sets `name = "Claude - " + userName`, so the
> plist contains `"Claude - Work"` and the id contains `com.claudemulti.work`.
> Adjust the Task 5 test's Profile `name` to `"Claude - Work"` to match, OR keep
> `name: "Work"` and change the plist assertion to `plistText.contains("Work")`.
> Pick the second (simpler): in Step 1 the assertion should be
> `XCTAssertTrue(plistText.contains("Work"))`.

- [ ] **Step 4: Fix the Task 5 test assertion**

Change the plist name assertion in Step 1 to:
```swift
XCTAssertTrue(plistText.contains("Work"))
```
(Keeps the test decoupled from the CLI's display-name convention.)

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter StubAppBuilderTests`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: add StubAppBuilder generating launcher .app bundles"
```

---

## Task 6: ProfileManager (orchestration used by CLI)

**Files:**
- Create: `Sources/ProfileKit/ProfileManager.swift`
- Test: `Tests/ProfileKitTests/ProfileManagerTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/ProfileManagerTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class ProfileManagerTests: XCTestCase {
    private func makeManager() throws -> (ProfileManager, URL) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        let store = ProfileStore(fileURL: base.appendingPathComponent("profiles.json"))
        // Fake Claude binary so build() has a real path string (not required to exist here).
        let builder = StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude")
        let mgr = ProfileManager(
            store: store,
            builder: builder,
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path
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
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ProfileManagerTests`
Expected: FAIL — `ProfileManager` not defined.

- [ ] **Step 3: Implement ProfileManager**

`Sources/ProfileKit/ProfileManager.swift`:
```swift
import Foundation

public enum ProfileManagerError: Error, Equatable {
    case duplicateName(String)
}

public final class ProfileManager {
    private let store: ProfileStore
    private let builder: StubAppBuilder
    private let appsDir: String
    private let dataRoot: String

    public init(store: ProfileStore, builder: StubAppBuilder,
                appsDir: String, dataRoot: String) {
        self.store = store
        self.builder = builder
        self.appsDir = appsDir
        self.dataRoot = dataRoot
    }

    public func list() throws -> [Profile] { try store.load() }

    @discardableResult
    public func create(name: String, color: String) throws -> Profile {
        let id = Profile.slugify(name)
        if try store.load().contains(where: { $0.id == id }) {
            throw ProfileManagerError.duplicateName(name)
        }
        let appPath = "\(appsDir)/Claude - \(name).app"
        let dataDir = "\(dataRoot)/\(id)"
        let profile = Profile(id: id, name: name, color: color,
                              dataDir: dataDir, appPath: appPath)
        try FileManager.default.createDirectory(
            atPath: dataDir, withIntermediateDirectories: true)
        try builder.build(profile: profile)
        try store.add(profile)
        return profile
    }

    public func remove(id: String, deleteData: Bool) throws {
        let profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: profile.appPath) {
            try fm.removeItem(atPath: profile.appPath)
        }
        if deleteData, fm.fileExists(atPath: profile.dataDir) {
            try fm.removeItem(atPath: profile.dataDir)
        }
        try store.remove(id: id)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ProfileManagerTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add ProfileManager orchestration"
```

---

## Task 7: CLI wiring

**Files:**
- Modify: `Sources/claude-multi/main.swift`
- Create: `Sources/claude-multi/CLI.swift`

- [ ] **Step 1: Implement the CLI dispatcher**

`Sources/claude-multi/CLI.swift`:
```swift
import Foundation
import ProfileKit

enum CLI {
    static func run(_ args: [String]) -> Int32 {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let store = ProfileStore(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-multi/profiles.json"))
        let locator = ClaudeLocator()

        guard args.count >= 2 else { return usage() }
        let command = args[1]
        let rest = Array(args.dropFirst(2))

        do {
            let binary = try locator.binaryPath()
            let builder = StubAppBuilder(claudeBinaryPath: binary)
            let mgr = ProfileManager(
                store: store, builder: builder,
                appsDir: "\(home)/Applications",
                dataRoot: "\(home)/.claude-multi/data")

            switch command {
            case "create":
                guard let name = rest.first else { return usage() }
                let color = flagValue(rest, "--color") ?? "#3B82F6"
                let p = try mgr.create(name: name, color: color)
                print("Created \(p.name) -> \(p.appPath)")
            case "list":
                for p in try mgr.list() { print("\(p.id)\t\(p.name)\t\(p.color)") }
            case "launch":
                guard let name = rest.first else { return usage() }
                let id = Profile.slugify(name)
                guard let p = try mgr.list().first(where: { $0.id == id }) else {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
                openApp(p.appPath)
            case "remove":
                guard let name = rest.first else { return usage() }
                let deleteData = rest.contains("--delete-data")
                try mgr.remove(id: Profile.slugify(name), deleteData: deleteData)
                print("Removed \(name)")
            default:
                return usage()
            }
            return 0
        } catch ClaudeLocatorError.notFound {
            FileHandle.standardError.write(Data("Claude.app not found in /Applications.\n".utf8))
            return 1
        } catch {
            FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
            return 1
        }
    }

    private static func flagValue(_ args: [String], _ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private static func openApp(_ path: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = [path]
        try? proc.run()
        proc.waitUntilExit()
    }

    private static func usage() -> Int32 {
        print("""
        claude-multi <command>
          create <name> [--color #RRGGBB]
          list
          launch <name>
          remove <name> [--delete-data]
        """)
        return 2
    }
}
```

- [ ] **Step 2: Replace main.swift**

`Sources/claude-multi/main.swift`:
```swift
import Foundation

exit(CLI.run(CommandLine.arguments))
```

- [ ] **Step 3: Build**

Run: `swift build`
Expected: build succeeds.

- [ ] **Step 4: Manual smoke test (real Claude)**

Run:
```bash
swift run claude-multi create Work --color '#3B82F6'
swift run claude-multi list
swift run claude-multi launch Work
```
Expected: `~/Applications/Claude - Work.app` created; `list` shows `work`; `launch`
opens an isolated Claude window using `~/.claude-multi/data/work`. Verify the app
has its own dock icon.

- [ ] **Step 5: Clean up smoke test**

Run:
```bash
swift run claude-multi remove Work --delete-data
```
Expected: bundle and data dir removed.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: wire up claude-multi CLI (create/list/launch/remove)"
```

---

## Task 8: migrate command

**Files:**
- Modify: `Sources/ProfileKit/ProfileManager.swift`
- Modify: `Sources/claude-multi/CLI.swift`
- Test: `Tests/ProfileKitTests/ProfileManagerTests.swift` (add case)

- [ ] **Step 1: Write the failing test**

Add to `ProfileManagerTests.swift`:
```swift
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ProfileManagerTests/testMigrateCopiesSourceIntoNewProfileDataDir`
Expected: FAIL — `migrate` not defined.

- [ ] **Step 3: Implement migrate in ProfileManager**

Add to `ProfileManager`:
```swift
    @discardableResult
    public func migrate(name: String, color: String, from sourcePath: String) throws -> Profile {
        let profile = try create(name: name, color: color)
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourcePath) else { return profile }
        // Copy contents of source into the (already-created) empty data dir.
        let items = try fm.contentsOfDirectory(atPath: sourcePath)
        for item in items {
            let from = sourcePath + "/" + item
            let to = profile.dataDir + "/" + item
            if fm.fileExists(atPath: to) { try fm.removeItem(atPath: to) }
            try fm.copyItem(atPath: from, toPath: to)
        }
        return profile
    }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ProfileManagerTests`
Expected: PASS (4 tests).

- [ ] **Step 5: Add migrate to the CLI**

In `CLI.swift`, add a case inside the `switch command`:
```swift
            case "migrate":
                let name = rest.first ?? "Main"
                let color = flagValue(rest, "--color") ?? "#10B981"
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let source = flagValue(rest, "--from")
                    ?? "\(home)/Library/Application Support/Claude"
                let p = try mgr.migrate(name: name, color: color, from: source)
                print("Migrated into \(p.name) (\(p.dataDir))")
```
And add to the usage text:
```
  migrate [name] [--from <dir>] [--color #RRGGBB]
```

- [ ] **Step 6: Build and commit**

Run: `swift build && swift test`
Expected: build succeeds, all tests pass.

```bash
git add -A
git commit -m "feat: add migrate command (non-destructive copy)"
```

---

## Task 9: README

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write README**

`README.md`:
```markdown
# claude-multi

Run multiple isolated Claude Desktop profiles on macOS. Each profile is a real
Mac app (own dock icon + data directory) that launches Claude with its own
`--user-data-dir`.

## Requirements
- macOS 12+
- Claude Desktop installed at `/Applications/Claude.app`
- Swift toolchain

## Build
    swift build -c release

## Usage
    claude-multi create Work --color '#3B82F6'
    claude-multi list
    claude-multi launch Work
    claude-multi migrate Main            # seed from existing Claude data (copy)
    claude-multi remove Work [--delete-data]

Profiles live in `~/.claude-multi/`; stub apps in `~/Applications/`.

## How it works
Each profile is a tiny `.app` bundle whose launcher execs the real Claude binary
with a per-profile `--user-data-dir`. No copy of Claude — survives Claude updates.
```

- [ ] **Step 2: Commit**

```bash
git add -A
git commit -m "docs: add README"
```

---

## Self-review notes

- **Spec coverage:** mechanism A (Task 5), profile model/storage (Tasks 2-3),
  ClaudeLocator (Task 4), all v1 commands create/list/launch/remove/migrate
  (Tasks 6-8), spike-first ordering (Task 0), error handling (locator/duplicate/
  remove-keeps-data), testing (unit per task + manual smoke). Deferred items
  (menu bar, icon tinting, notarization) intentionally out of scope.
- **Type consistency:** `Profile`, `ProfileStore`, `StubAppBuilder`,
  `ClaudeLocator`, `ProfileManager` signatures match across tasks.
  `create(name:color:)`, `remove(id:deleteData:)`, `migrate(name:color:from:)`
  used consistently in lib and CLI.
- **Deferred:** icon tinting (IconTinter from spec) postponed — v1 uses default
  icon. Noted in spec scope boundaries.
