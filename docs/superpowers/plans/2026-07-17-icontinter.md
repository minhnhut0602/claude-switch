# IconTinter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Generate a per-profile `.icns` — Claude base icon plus a colored corner badge with the profile's white initial — and wire it into each stub `.app`.

**Architecture:** New `IconTinter` type in `ProfileKit`, rendering with AppKit and assembling the `.icns` via the Apple `iconutil` CLI. `StubAppBuilder` gains a base-icon path and calls `IconTinter`, then sets `CFBundleIconFile`. `ClaudeLocator` gains an `iconPath()`. The CLI wires the located icon path into `StubAppBuilder`.

**Tech Stack:** Swift 5.9+, AppKit, Foundation, XCTest, `iconutil`. macOS 12+.

Spec: `docs/superpowers/specs/2026-07-17-icontinter-design.md`

---

## Task 1: NSColor(hex:) helper

**Files:**
- Create: `Sources/ProfileKit/ColorParsing.swift`
- Test: `Tests/ProfileKitTests/ColorParsingTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/ColorParsingTests.swift`:
```swift
import XCTest
import AppKit
@testable import ProfileKit

final class ColorParsingTests: XCTestCase {
    func testParsesHashHex() throws {
        let c = try NSColor(hexString: "#3B82F6")
        let rgb = c.usingColorSpace(.sRGB)!
        XCTAssertEqual(Double(rgb.redComponent),   0x3B/255.0, accuracy: 0.01)
        XCTAssertEqual(Double(rgb.greenComponent), 0x82/255.0, accuracy: 0.01)
        XCTAssertEqual(Double(rgb.blueComponent),  0xF6/255.0, accuracy: 0.01)
    }

    func testParsesBareHex() throws {
        _ = try NSColor(hexString: "10B981")
    }

    func testInvalidThrows() {
        XCTAssertThrowsError(try NSColor(hexString: "xyz"))
        XCTAssertThrowsError(try NSColor(hexString: "#12345"))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ColorParsingTests`
Expected: FAIL — `NSColor(hexString:)` not defined.

- [ ] **Step 3: Implement the helper**

`Sources/ProfileKit/ColorParsing.swift`:
```swift
import AppKit

public enum IconTinterError: Error, Equatable {
    case invalidColor(String)
    case baseIconLoadFailed
    case iconutilFailed(Int32)
}

public extension NSColor {
    convenience init(hexString: String) throws {
        var s = hexString
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = Int(s, radix: 16) else {
            throw IconTinterError.invalidColor(hexString)
        }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ColorParsingTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add NSColor(hexString:) parser"
```

---

## Task 2: IconTinter render + writeICNS

**Files:**
- Create: `Sources/ProfileKit/IconTinter.swift`
- Test: `Tests/ProfileKitTests/IconTinterTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/IconTinterTests.swift`:
```swift
import XCTest
import AppKit
@testable import ProfileKit

final class IconTinterTests: XCTestCase {
    // A tiny solid-blue base image standing in for electron.icns.
    private func fakeBaseIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 512, height: 512))
        img.lockFocus()
        NSColor.blue.setFill()
        NSRect(x: 0, y: 0, width: 512, height: 512).fill()
        img.unlockFocus()
        return img
    }

    func testRenderProducesExactPixelSize() throws {
        let tinter = IconTinter()
        let rep = try tinter.render(base: fakeBaseIcon(),
                                    color: try NSColor(hexString: "#3B82F6"),
                                    letter: "W",
                                    pixels: 256)
        XCTAssertEqual(rep.pixelsWide, 256)
        XCTAssertEqual(rep.pixelsHigh, 256)
    }

    func testWriteICNSProducesNonEmptyFile() throws {
        let tinter = IconTinter()
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString).icns")
        try tinter.writeICNS(base: fakeBaseIcon(),
                             color: try NSColor(hexString: "#10B981"),
                             letter: "B",
                             to: out)
        let size = try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0
        XCTAssertGreaterThan(size, 0)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter IconTinterTests`
Expected: FAIL — `IconTinter` not defined.

- [ ] **Step 3: Implement IconTinter**

`Sources/ProfileKit/IconTinter.swift`:
```swift
import AppKit
import Foundation

public struct IconTinter {
    public init() {}

    /// Render a single badged bitmap at the given pixel size.
    public func render(base: NSImage, color: NSColor, letter: String, pixels: Int) throws -> NSBitmapImageRep {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw IconTinterError.baseIconLoadFailed
        }
        rep.size = NSSize(width: pixels, height: pixels)

        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx

        let full = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        base.draw(in: full, from: .zero, operation: .copy, fraction: 1.0)

        // Badge: circle in bottom-right, diameter 40% of icon.
        let d = CGFloat(pixels) * 0.4
        let inset = CGFloat(pixels) * 0.04
        let badgeRect = NSRect(x: full.maxX - d - inset, y: inset, width: d, height: d)
        color.setFill()
        NSBezierPath(ovalIn: badgeRect).fill()

        // Letter, only when large enough to read.
        if pixels >= 32, let ch = letter.first {
            let fontSize = d * 0.6
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white,
            ]
            let str = NSString(string: String(ch).uppercased())
            let textSize = str.size(withAttributes: attrs)
            let origin = NSPoint(
                x: badgeRect.midX - textSize.width / 2,
                y: badgeRect.midY - textSize.height / 2)
            str.draw(at: origin, withAttributes: attrs)
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// Standard icon sizes as (base points, scale) — Apple iconset layout.
    private static let variants: [(points: Int, scale: Int)] = [
        (16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)
    ]

    /// Render all sizes, assemble a .icns via iconutil, write to `dest`.
    public func writeICNS(base: NSImage, color: NSColor, letter: String, to dest: URL) throws {
        let fm = FileManager.default
        let iconset = fm.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString).iconset")
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: iconset) }

        for v in Self.variants {
            let pixels = v.points * v.scale
            let rep = try render(base: base, color: color, letter: letter, pixels: pixels)
            guard let png = rep.representation(using: .png, properties: [:]) else {
                throw IconTinterError.baseIconLoadFailed
            }
            let suffix = v.scale == 2 ? "@2x" : ""
            let name = "icon_\(v.points)x\(v.points)\(suffix).png"
            try png.write(to: iconset.appendingPathComponent(name))
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        proc.arguments = ["-c", "icns", iconset.path, "-o", dest.path]
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            throw IconTinterError.iconutilFailed(proc.terminationStatus)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter IconTinterTests`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add IconTinter (badged icon render + icns assembly)"
```

---

## Task 3: ClaudeLocator.iconPath()

**Files:**
- Modify: `Sources/ProfileKit/ClaudeLocator.swift`
- Test: `Tests/ProfileKitTests/ClaudeLocatorTests.swift` (add case)

- [ ] **Step 1: Write the failing test**

Add to `ClaudeLocatorTests.swift`:
```swift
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ClaudeLocatorTests`
Expected: FAIL — `iconPath()` not defined.

- [ ] **Step 3: Implement iconPath()**

Add to `ClaudeLocator` in `Sources/ProfileKit/ClaudeLocator.swift`:
```swift
    public func iconPath() throws -> String {
        for appPath in searchPaths {
            let icon = appPath + "/Contents/Resources/electron.icns"
            if FileManager.default.fileExists(atPath: icon) {
                return icon
            }
        }
        throw ClaudeLocatorError.notFound
    }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ClaudeLocatorTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add ClaudeLocator.iconPath()"
```

---

## Task 4: Wire icon into StubAppBuilder

**Files:**
- Modify: `Sources/ProfileKit/StubAppBuilder.swift`
- Test: `Tests/ProfileKitTests/StubAppBuilderTests.swift` (add case)

- [ ] **Step 1: Write the failing test**

Add to `StubAppBuilderTests.swift`:
```swift
    func testWritesIconAndSetsIconFile() throws {
        // Build a fake base icns via a tiny NSImage so we don't depend on Claude.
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
```
Add `import AppKit` at the top of the test file if not present.

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter StubAppBuilderTests`
Expected: FAIL — `StubAppBuilder(claudeBinaryPath:baseIconPath:)` not defined.

- [ ] **Step 3: Modify StubAppBuilder**

In `Sources/ProfileKit/StubAppBuilder.swift`:

Change the stored properties and init:
```swift
    private let claudeBinaryPath: String
    private let baseIconPath: String?

    public init(claudeBinaryPath: String, baseIconPath: String? = nil) {
        self.claudeBinaryPath = claudeBinaryPath
        self.baseIconPath = baseIconPath
    }
```

Add `CFBundleIconFile` to the plist `<dict>` (after the `CFBundleExecutable` keys):
```swift
            <key>CFBundleIconFile</key>
            <string>icon</string>
```

After writing the launcher and setting its permissions, add icon generation:
```swift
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
```
Add `import AppKit` at the top of `StubAppBuilder.swift`.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter StubAppBuilderTests`
Expected: PASS (3 tests: existing 2 + new).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: StubAppBuilder writes per-profile badged icon"
```

---

## Task 5: Wire base icon path through the CLI

**Files:**
- Modify: `Sources/claude-multi/CLI.swift`

- [ ] **Step 1: Pass the located icon into the builder**

In `CLI.swift`, inside the `do` block where the builder is created, change:
```swift
            let binary = try locator.binaryPath()
            let builder = StubAppBuilder(claudeBinaryPath: binary)
```
to:
```swift
            let binary = try locator.binaryPath()
            let iconPath = try? locator.iconPath()   // non-fatal if missing
            let builder = StubAppBuilder(claudeBinaryPath: binary, baseIconPath: iconPath)
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: build succeeds.

- [ ] **Step 3: Manual smoke test (real Claude)**

Run:
```bash
swift run claude-multi create Alpha --color '#3B82F6'
swift run claude-multi create Beta  --color '#10B981'
```
Then verify the icns exist:
```bash
ls -la ~/Applications/Claude\ -\ Alpha.app/Contents/Resources/icon.icns
ls -la ~/Applications/Claude\ -\ Beta.app/Contents/Resources/icon.icns
```
Expected: both files exist, non-empty. Open Finder / dock — icons show distinct
colored corner badges with letters A and B.

- [ ] **Step 4: Refresh icon cache if stale (optional)**

If macOS shows a cached generic icon, run:
```bash
touch ~/Applications/Claude\ -\ Alpha.app ~/Applications/Claude\ -\ Beta.app
killall Finder
```

- [ ] **Step 5: Clean up smoke test**

Run:
```bash
swift run claude-multi remove Alpha --delete-data
swift run claude-multi remove Beta  --delete-data
```

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat: wire base icon path through CLI"
```

---

## Task 6: Update docs

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update README**

Remove the note that per-profile icons are future work. Add under features:
```markdown
Each profile's app gets a distinct dock icon: the Claude icon with a colored
corner badge (the profile color) and the profile's initial.
```

- [ ] **Step 2: Commit**

```bash
git add -A
git commit -m "docs: document per-profile icons"
```

---

## Self-review notes

- **Spec coverage:** hex parse (Task 1), render + icns assembly with size
  variants and letter-suppression <32px (Task 2), base-icon location (Task 3),
  StubAppBuilder wiring + CFBundleIconFile + non-fatal fallback (Task 4), CLI
  wiring with non-fatal missing icon (Task 5), docs (Task 6). Manual eyeball in
  Task 5.
- **Type consistency:** `NSColor(hexString:)`, `IconTinterError`,
  `IconTinter.render(base:color:letter:pixels:)`,
  `IconTinter.writeICNS(base:color:letter:to:)`,
  `StubAppBuilder(claudeBinaryPath:baseIconPath:)`, `ClaudeLocator.iconPath()`
  used consistently across tasks. `baseIconPath` optional so existing tests that
  omit it still compile (default nil).
- **Backward compat:** existing StubAppBuilder tests pass `claudeBinaryPath` only;
  the default `baseIconPath: nil` keeps them green (icon step skipped).
- **Deferred:** custom fonts, gradient/shadow, multi-char labels, menu-bar app.
