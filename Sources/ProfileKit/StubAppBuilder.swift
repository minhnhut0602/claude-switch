import AppKit
import Foundation

public struct StubAppBuilder {
    private let claudeBinaryPath: String
    private let baseIconPath: String?

    public init(claudeBinaryPath: String, baseIconPath: String? = nil) {
        self.claudeBinaryPath = claudeBinaryPath
        self.baseIconPath = baseIconPath
    }

    public func build(profile: Profile) throws {
        let fm = FileManager.default
        let appURL = URL(fileURLWithPath: profile.appPath)
        let macOSDir = appURL.appendingPathComponent("Contents/MacOS")
        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        // Info.plist
        let plist: [String: Any] = [
            "CFBundleName": profile.name,
            "CFBundleDisplayName": profile.name,
            "CFBundleIdentifier": "com.claudemulti.\(profile.id)",
            "CFBundleExecutable": "launcher",
            "CFBundleIconFile": "icon",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "LSMinimumSystemVersion": "12.0",
        ]
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(
            to: appURL.appendingPathComponent("Contents/Info.plist"), options: .atomic)

        // Launcher script. --user-data-dir only covers the desktop app; Claude Code
        // reads ~/.claude unless CLAUDE_CONFIG_DIR is set. Keeping it inside the
        // data dir means rename and remove handle it too.
        let launcher = """
        #!/bin/sh
        export CLAUDE_CONFIG_DIR="\(profile.dataDir)/claude-config"
        exec arch -arm64 "\(claudeBinaryPath)" --user-data-dir="\(profile.dataDir)" "$@"
        """
        let launcherURL = macOSDir.appendingPathComponent("launcher")
        try launcher.write(to: launcherURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcherURL.path)

        // Icon (non-fatal on failure).
        if let baseIconPath, let base = NSImage(contentsOfFile: baseIconPath) {
            let resDir = appURL.appendingPathComponent("Contents/Resources")
            try fm.createDirectory(at: resDir, withIntermediateDirectories: true)
            let letter = profile.name.first.map(String.init) ?? "?"
            do {
                let color = try NSColor(hexString: profile.color)
                try IconTinter().writeICNS(
                    base: base, color: color, letter: letter,
                    to: resDir.appendingPathComponent("icon.icns"))
            } catch {
                FileHandle.standardError.write(
                    Data("warning: icon generation failed: \(error)\n".utf8))
            }
        }
    }
}
