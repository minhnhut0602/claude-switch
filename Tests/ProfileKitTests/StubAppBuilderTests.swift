import XCTest
import AppKit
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
        XCTAssertTrue(script.contains(#"--user-data-dir="/tmp/cm-data/work""#))

        // Plist carries the derived bundle id and name.
        let plistText = try String(contentsOf: plist, encoding: .utf8)
        XCTAssertTrue(plistText.contains("com.claudemulti.work"))
        XCTAssertTrue(plistText.contains("Work"))

        // Launcher is executable.
        let attrs = try FileManager.default.attributesOfItem(atPath: launcher.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        XCTAssertEqual(perms & 0o111, 0o111)
    }

    func testQuotesDataDirWithSpaces() throws {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let profile = Profile(id: "work", name: "Work", color: "#3B82F6",
                              dataDir: "/tmp/cm data/work",
                              appPath: out.appendingPathComponent("Claude - Work.app").path)

        let builder = StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude")
        try builder.build(profile: profile)

        let appURL = URL(fileURLWithPath: profile.appPath)
        let launcher = appURL.appendingPathComponent("Contents/MacOS/launcher")
        let script = try String(contentsOf: launcher, encoding: .utf8)

        XCTAssertTrue(script.contains(#"--user-data-dir="/tmp/cm data/work""#))
    }

    func testPlistIsValidWhenNameHasXMLCharacters() throws {
        let app = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)/Claude - R&D.app")
        try StubAppBuilder(claudeBinaryPath: "/bin/true").build(profile: Profile(
            id: "r-d", name: "R&D <x>", color: "#3B82F6", dataDir: "/tmp/x", appPath: app.path))

        let data = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        XCTAssertEqual(plist?["CFBundleName"] as? String, "R&D <x>")
    }

    func testLauncherGivesProfileItsOwnClaudeCodeConfig() throws {
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        // Stand-in for Claude that reports what it was launched with.
        let fake = out.appendingPathComponent("fake-claude")
        try "#!/bin/sh\nprintf '%s|%s' \"$CLAUDE_CONFIG_DIR\" \"$1\"\n"
            .write(to: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        let app = out.appendingPathComponent("Claude - Me.app")
        try StubAppBuilder(claudeBinaryPath: fake.path).build(profile: Profile(
            id: "me", name: "Me", color: "#3B82F6", dataDir: "/tmp/cm data/me", appPath: app.path))

        let proc = Process()
        proc.executableURL = app.appendingPathComponent("Contents/MacOS/launcher")
        // A config dir inherited from another profile must not leak in.
        proc.environment = ["PATH": "/usr/bin:/bin", "CLAUDE_CONFIG_DIR": "/tmp/other"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        try proc.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        proc.waitUntilExit()

        XCTAssertEqual(output, "/tmp/cm data/me/claude-config|--user-data-dir=/tmp/cm data/me")
    }

    func testWritesIconAndSetsIconFile() throws {
        let base = NSImage(size: NSSize(width: 128, height: 128))
        base.lockFocus(); NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: 128, height: 128).fill(); base.unlockFocus()
        let baseIcon = FileManager.default.temporaryDirectory
            .appendingPathComponent("base-\(UUID().uuidString).icns")
        try IconTinter().writeICNS(base: base, color: try NSColor(hexString: "#3B82F6"),
                                   letter: "X", to: baseIcon)

        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let profile = Profile(id: "work", name: "Work", color: "#3B82F6",
                              dataDir: "/tmp/cm-data/work",
                              appPath: out.appendingPathComponent("Claude - Work.app").path)

        let builder = StubAppBuilder(
            claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude",
            baseIconPath: baseIcon.path)
        try builder.build(profile: profile)

        let appURL = URL(fileURLWithPath: profile.appPath)
        let icns = appURL.appendingPathComponent("Contents/Resources/icon.icns")
        XCTAssertTrue(FileManager.default.fileExists(atPath: icns.path))
        let plistText = try String(
            contentsOf: appURL.appendingPathComponent("Contents/Info.plist"), encoding: .utf8)
        XCTAssertTrue(plistText.contains("CFBundleIconFile"))
        XCTAssertTrue(plistText.contains("<string>icon</string>"))
    }
}
