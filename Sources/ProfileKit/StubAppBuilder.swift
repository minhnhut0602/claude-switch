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
            <key>CFBundleIconFile</key>
            <string>icon</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>CFBundleShortVersionString</key>
            <string>1.0</string>
            <key>LSMinimumSystemVersion</key>
            <string>12.0</string>
        </dict>
        </plist>
        """
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        try plist.write(to: plistURL, atomically: true, encoding: .utf8)

        // Launcher script
        let launcher = """
        #!/bin/sh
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
