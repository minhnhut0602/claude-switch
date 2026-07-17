# claude-multi-bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menu-bar app (NSStatusItem + SwiftUI) reusing ProfileKit — colored letter status icon, alphabetical profile list with colored dots, create popover, centralized launch via ProfileManager with last-launched tracking.

**Architecture:** New `claude-multi-bar` executable target in the existing SwiftPM package. All logic through `ProfileManager` (new `launch(id:)` + `LastLaunchedTracker`). New `IconTinter.renderBadge()` for status icon rendering.

**Tech Stack:** Swift 5.9+, AppKit, SwiftUI, Foundation, XCTest. macOS 12+.

Spec: `docs/superpowers/specs/2026-07-17-claude-multi-bar-design.md`

---

## Task 1: LastLaunchedTracker

**Files:**
- Create: `Sources/ProfileKit/LastLaunched.swift`
- Test: `Tests/ProfileKitTests/LastLaunchedTests.swift`

- [ ] **Step 1: Write the failing test**

`Tests/ProfileKitTests/LastLaunchedTests.swift`:
```swift
import XCTest
@testable import ProfileKit

final class LastLaunchedTests: XCTestCase {
    private func tempTracker() -> (LastLaunchedTracker, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("cm-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("last-launched")
        return (LastLaunchedTracker(fileURL: url), url)
    }

    func testMissingFileReturnsNil() {
        let (tracker, _) = tempTracker()
        XCTAssertNil(tracker.lastLaunchedId())
    }

    func testRoundTrip() throws {
        let (tracker, _) = tempTracker()
        try tracker.record(id: "work")
        XCTAssertEqual(tracker.lastLaunchedId(), "work")
    }

    func testOverwritesPreviousValue() throws {
        let (tracker, _) = tempTracker()
        try tracker.record(id: "alpha")
        try tracker.record(id: "beta")
        XCTAssertEqual(tracker.lastLaunchedId(), "beta")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter LastLaunchedTests`
Expected: FAIL — `LastLaunchedTracker` not defined.

- [ ] **Step 3: Implement LastLaunchedTracker**

`Sources/ProfileKit/LastLaunched.swift`:
```swift
import Foundation

public final class LastLaunchedTracker {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func lastLaunchedId() -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func record(id: String) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try id.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter LastLaunchedTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add LastLaunchedTracker"
```

---

## Task 2: IconTinter.renderBadge

**Files:**
- Modify: `Sources/ProfileKit/IconTinter.swift`
- Test: `Tests/ProfileKitTests/IconTinterTests.swift` (add cases)

- [ ] **Step 1: Write the failing test**

Add to `IconTinterTests.swift`:
```swift
    func testRenderBadgeProducesExactPixelSize() throws {
        let tinter = IconTinter()
        let rep = try tinter.renderBadge(
            color: try NSColor(hexString: "#3B82F6"), letter: "W", pixels: 22)
        XCTAssertEqual(rep.pixelsWide, 22)
        XCTAssertEqual(rep.pixelsHigh, 22)
    }

    func testRenderBadgeAt44px() throws {
        let tinter = IconTinter()
        let rep = try tinter.renderBadge(
            color: try NSColor(hexString: "#10B981"), letter: "A", pixels: 44)
        XCTAssertEqual(rep.pixelsWide, 44)
        XCTAssertEqual(rep.pixelsHigh, 44)
    }
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter IconTinterTests/testRenderBadge`
Expected: FAIL — `renderBadge` not defined.

- [ ] **Step 3: Implement renderBadge**

Add to `IconTinter` (in `Sources/ProfileKit/IconTinter.swift`):
```swift
    /// Render a standalone colored badge (circle with white letter) at the given pixel size.
    /// Used for menu-bar status item icons. Letter always drawn (unlike corner badge).
    public func renderBadge(color: NSColor, letter: String, pixels: Int) throws -> NSBitmapImageRep {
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
        // Circle centered, 85% of canvas
        let margin = CGFloat(pixels) * 0.075
        let circleRect = full.insetBy(dx: margin, dy: margin)
        color.setFill()
        NSBezierPath(ovalIn: circleRect).fill()

        // Letter centered
        let fontSize = circleRect.width * 0.55
        if let ch = letter.first {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: fontSize),
                .foregroundColor: NSColor.white,
            ]
            let str = NSString(string: String(ch).uppercased())
            let textSize = str.size(withAttributes: attrs)
            let origin = NSPoint(
                x: circleRect.midX - textSize.width / 2,
                y: circleRect.midY - textSize.height / 2)
            str.draw(at: origin, withAttributes: attrs)
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter IconTinterTests`
Expected: PASS (4 tests: 2 existing + 2 new).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: add IconTinter.renderBadge for status icons"
```

---

## Task 3: ProfileManager.launch(id:) + LastLaunchedTracker injection + Launcher seam

**Files:**
- Modify: `Sources/ProfileKit/ProfileManager.swift`
- Modify: `Tests/ProfileKitTests/ProfileManagerTests.swift`
- Modify: `Sources/claude-multi/CLI.swift` (refactor to use new launch)

> **F1 fix:** launch() must NOT run `/usr/bin/open` directly — that spawns a
> Claude GUI during `swift test`. Inject `Launcher` typealias as a constructor
> parameter with a default that runs `open`. Tests inject a spy capturing the
> path; real `open` runs only in CLI + manual smoke.

- [ ] **Step 1: Write the failing test**

In `ProfileManagerTests.swift`, update `makeManager()` to include a tracker AND a spy launcher, and add new test cases.

Update `makeManager()`:
```swift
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
```

Add test cases:
```swift
    func testLaunchThrowsForMissingProfile() throws {
        let (mgr, _) = try makeManager()
        XCTAssertThrowsError(try mgr.launch(id: "nonexistent"))
    }

    func testLaunchCallsLauncherAndRecordsLastLaunched() throws {
        let (mgr, base) = try makeManager()
        _ = try mgr.create(name: "Work", color: "#3B82F6")

        var capturedPath: String?
        let spyMgr = ProfileManager(
            store: ProfileStore(fileURL: base.appendingPathComponent("spy-profiles.json")),
            builder: StubAppBuilder(claudeBinaryPath: "/Applications/Claude.app/Contents/MacOS/Claude"),
            appsDir: base.appendingPathComponent("Applications").path,
            dataRoot: base.appendingPathComponent("data").path,
            tracker: LastLaunchedTracker(fileURL: base.appendingPathComponent("spy-ll")),
            launcher: { path in capturedPath = path }
        )
        // Create the same profile in the spy store
        _ = try spyMgr.create(name: "Work", color: "#3B82F6")
        try spyMgr.launch(id: "work")

        XCTAssertEqual(capturedPath, base.appendingPathComponent("Applications/Claude - Work.app").path)
        // Tracker recorded the id
        let recorded = LastLaunchedTracker(fileURL: base.appendingPathComponent("spy-ll")).lastLaunchedId()
        XCTAssertEqual(recorded, "work")
    }
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ProfileManagerTests`
Expected: FAIL — extra argument `tracker` / `launcher` + `launch` not defined.

- [ ] **Step 3: Implement launch + tracker + launcher seam**

In `ProfileManager.swift`:

Add the Launcher typealias and default:
```swift
    public typealias Launcher = (String) throws -> Void

    private static let defaultLauncher: Launcher = { path in
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = [path]
        try p.run()
        p.waitUntilExit()
    }
```

Add stored properties and update init:
```swift
    private let tracker: LastLaunchedTracker
    private let launcher: Launcher

    public init(store: ProfileStore, builder: StubAppBuilder,
                appsDir: String, dataRoot: String,
                tracker: LastLaunchedTracker,
                launcher: @escaping Launcher = ProfileManager.defaultLauncher) {
        self.store = store
        self.builder = builder
        self.appsDir = appsDir
        self.dataRoot = dataRoot
        self.tracker = tracker
        self.launcher = launcher
    }
```

Add `launch(id:)`:
```swift
    public func launch(id: String) throws {
        let profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        try launcher(profile.appPath)
        try tracker.record(id: id)
    }
```

- [ ] **Step 4: Run test to verify ProfileManager tests pass**

Run: `swift test --filter ProfileManagerTests`
Expected: PASS (8 tests — 6 existing + 2 new).

- [ ] **Step 5: Refactor CLI to use ProfileManager.launch**

In `Sources/claude-multi/CLI.swift`, update the `launch` case:

Old:
```swift
            case "launch":
                guard let name = rest.first else { return usage() }
                let id = Profile.slugify(name)
                guard let p = try mgr.list().first(where: { $0.id == id }) else {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
                openApp(p.appPath)
```

New:
```swift
            case "launch":
                guard let name = rest.first else { return usage() }
                let id = Profile.slugify(name)
                do {
                    try mgr.launch(id: id)
                } catch ProfileStoreError.notFound {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
```

Remove the `openApp` private method (no longer used).

Update ProfileManager construction in CLI to pass a tracker (launcher uses default):
```swift
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let tracker = LastLaunchedTracker(
                fileURL: URL(fileURLWithPath: "\(home)/.claude-multi/last-launched"))
            let mgr = ProfileManager(
                store: store, builder: builder,
                appsDir: "\(home)/Applications",
                dataRoot: "\(home)/.claude-multi/data",
                tracker: tracker)
```

Move `let home = ...` before the builder/mgr creation and use it for the tracker too.

- [ ] **Step 6: Build, run full test suite**

Run: `swift build && swift test`
Expected: build succeeds, all tests pass (~27 tests).

- [ ] **Step 7: Commit**

```bash
git add -A
git commit -m "feat: centralize launch in ProfileManager with Launcher seam + tracker"
```

---

## Task 4: Scaffold claude-multi-bar target

**Files:**
- Modify: `Package.swift`
- Create: `Sources/claude-multi-bar/main.swift`
- Create: `Sources/claude-multi-bar/AppDelegate.swift`

- [ ] **Step 1: Add the executable target to Package.swift**

```swift
        .executableTarget(
            name: "claude-multi-bar",
            dependencies: ["ProfileKit"]
        ),
```

- [ ] **Step 2: Write minimal main.swift**

`Sources/claude-multi-bar/main.swift`:
```swift
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let delegate = AppDelegate()
app.delegate = delegate

app.run()
```

- [ ] **Step 3: Write AppDelegate skeleton**

`Sources/claude-multi-bar/AppDelegate.swift`:
```swift
import AppKit
import SwiftUI
import ProfileKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var mgr: ProfileManager?
    private var tracker: LastLaunchedTracker!
    private var claudeMissing: Bool = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let store = ProfileStore(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-multi/profiles.json"))
        tracker = LastLaunchedTracker(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-multi/last-launched"))
        let locator = ClaudeLocator()

        if let binary = try? locator.binaryPath() {
            let iconPath = try? locator.iconPath()
            let builder = StubAppBuilder(claudeBinaryPath: binary, baseIconPath: iconPath)
            mgr = ProfileManager(
                store: store, builder: builder,
                appsDir: "\(home)/Applications",
                dataRoot: "\(home)/.claude-multi/data",
                tracker: tracker)
            claudeMissing = false
        } else {
            claudeMissing = true
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = statusBadgeIcon()
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        buildMenu(menu)
    }

    // MARK: - Menu builder

    private func buildMenu(_ menu: NSMenu) {
        // Task 5 fills this in.
    }

    // MARK: - Status icon

    private func statusBadgeIcon() -> NSImage? {
        // Task 6 fills this in.
        return nil
    }
}
```

Note: `try!` for locator.binaryPath() is intentional — if Claude.app is not
at /Applications, the status item still appears (fallback to gray "C") and the
menu shows an error item. We don't fatalError the app.

- [ ] **Step 4: Build**

Run: `swift build`
Expected: build succeeds (two executables: claude-multi + claude-multi-bar).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "chore: scaffold claude-multi-bar target"
```

---

## Task 5: Menu builder — profile list + colored dots

**Files:**
- Modify: `Sources/claude-multi-bar/AppDelegate.swift`

- [ ] **Step 1: Implement buildMenu**

Replace the stub `buildMenu` in AppDelegate:
```swift
    private func buildMenu(_ menu: NSMenu) {
        // Header
        let header = NSMenuItem(title: "Claude Multi", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        menu.addItem(.separator())

        if claudeMissing {
            let errorItem = NSMenuItem(
                title: "Claude.app not found in /Applications",
                action: nil, keyEquivalent: "")
            errorItem.isEnabled = false
            menu.addItem(errorItem)
        } else {
            // Profiles
            let profiles = (try? mgr?.list()) ?? []
            for p in profiles.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
                let item = NSMenuItem(title: p.name, action: #selector(launchProfile(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = p.id
                item.image = coloredCircle(for: p.color)
                menu.addItem(item)
            }

            menu.addItem(.separator())

            // Create
            let createItem = NSMenuItem(title: "+ New Profile…", action: #selector(openCreateDialog), keyEquivalent: "")
            createItem.target = self
            menu.addItem(createItem)
        }

        menu.addItem(.separator())

        // Quit
        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    private func coloredCircle(for hex: String) -> NSImage? {
        guard let color = try? NSColor(hexString: hex) else { return nil }
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size)
        image.lockFocus()
        color.setFill()
        let r = NSRect(origin: .zero, size: size)
        NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).fill()
        image.unlockFocus()
        return image
    }

    @objc private func launchProfile(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        _ = try? mgr?.launch(id: id)
        if let button = statusItem.button {
            button.image = statusBadgeIcon()
        }
    }

    @objc private func openCreateDialog() {
        // Task 7 fills this in.
    }
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "feat: add menu builder with profile list + colored dots"
```

---

## Task 6: Status icon rendering

**Files:**
- Modify: `Sources/claude-multi-bar/AppDelegate.swift`

- [ ] **Step 1: Implement statusBadgeIcon**

Replace the stub `statusBadgeIcon` in AppDelegate:
```swift
    private func statusBadgeIcon() -> NSImage? {
        let tinter = IconTinter()
        guard let id = tracker.lastLaunchedId(),
              let profiles = try? mgr?.list(),
              let profile = profiles.first(where: { $0.id == id }),
              let color = try? NSColor(hexString: profile.color) else {
            return fallbackBadge()
        }
        let letter = String(profile.name.prefix(1))
        guard let rep = try? tinter.renderBadge(color: color, letter: letter, pixels: 44) else {
            return fallbackBadge()
        }
        guard let data = rep.representation(using: .png, properties: [:]) else {
            return fallbackBadge()
        }
        let image = NSImage(data: data)
        image?.isTemplate = false
        image?.size = NSSize(width: 18, height: 18)
        return image
    }

    private func fallbackBadge() -> NSImage? {
        let tinter = IconTinter()
        guard let gray = try? NSColor(hexString: "#9CA3AF"),
              let rep = try? tinter.renderBadge(color: gray, letter: "C", pixels: 44),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        let image = NSImage(data: data)
        image?.isTemplate = false
        image?.size = NSSize(width: 18, height: 18)
        return image
    }
```

- [ ] **Step 2: Build**

Run: `swift build`
Expected: build succeeds.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "feat: render status icon badge from last-launched profile"
```

---

## Task 7: Create profile popover

**Files:**
- Create: `Sources/claude-multi-bar/CreateProfileView.swift`
- Modify: `Sources/claude-multi-bar/AppDelegate.swift`

- [ ] **Step 1: Write the SwiftUI create view**

`Sources/claude-multi-bar/CreateProfileView.swift`:
```swift
import SwiftUI
import ProfileKit

struct CreateProfileView: View {
    let mgr: ProfileManager
    let onCreated: () -> Void
    let onCancel: () -> Void

    @State private var name: String = ""
    @State private var color: String = "#3B82F6"
    @State private var errorMessage: String?

    private var parsedColor: Color? {
        guard let ns = try? NSColor(hexString: color) else { return nil }
        return Color(nsColor: ns)
    }

    private var nameInvalid: Bool {
        !name.isEmpty && Profile.slugify(name).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Profile").font(.headline)

            HStack {
                TextField("Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
            }

            if nameInvalid {
                Text("Name must contain at least one letter or number")
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                TextField("#3B82F6", text: $color)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                if let c = parsedColor {
                    Circle()
                        .fill(c)
                        .frame(width: 20, height: 20)
                } else {
                    Circle()
                        .stroke(Color.red, lineWidth: 1)
                        .frame(width: 20, height: 20)
                }
            }

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }

            HStack {
                Button("Cancel") { onCancel() }
                Button("Create") { create() }
                    .disabled(name.isEmpty || nameInvalid || parsedColor == nil)
                    .keyboardShortcut(.return)
            }
        }
        .padding()
        .frame(width: 250)
    }

    private func create() {
        do {
            _ = try mgr.create(name: name, color: color)
            onCreated()
        } catch ProfileManagerError.invalidName {
            errorMessage = "Name must contain at least one letter or number."
        } catch ProfileManagerError.duplicateName {
            errorMessage = "A profile with this name already exists."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
```

- [ ] **Step 2: Wire popover into AppDelegate**

In `AppDelegate.swift`, add a `popover` property:
```swift
    private var popover: NSPopover?
```

Implement `openCreateDialog`:
```swift
    @objc private func openCreateDialog() {
        guard let mgr = mgr else { return }
        if popover == nil {
            popover = NSPopover()
            popover?.behavior = .transient
        }
        let view = CreateProfileView(
            mgr: mgr,
            onCreated: { [weak self] in
                self?.popover?.close()
                self?.popover = nil
                if let button = self?.statusItem?.button {
                    button.image = self?.statusBadgeIcon()
                }
            },
            onCancel: { [weak self] in
                self?.popover?.close()
                self?.popover = nil
            }
        )
        popover?.contentViewController = NSHostingController(rootView: view)
        if let button = statusItem?.button {
            popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
```

- [ ] **Step 3: Build + full test suite**

Run: `swift build && swift test`
Expected: build succeeds, all existing tests pass.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat: add create profile popover"
```

---

## Task 8: Manual smoke test

**Files:** none (manual verification)

- [ ] **Step 1: Launch the menu-bar app**

```bash
swift run claude-multi-bar &
```

Expected: status item appears in menu bar (gray "C" if no profiles, otherwise colored letter of last-launched).

- [ ] **Step 2: Verify menu opens**

Click the status item. Expected: menu drops down — shows "Claude Multi" header, profile list (if any), "+ New Profile…", "Quit".

- [ ] **Step 3: Create a profile**

Click "+ New Profile…" — popover opens. Type "Work" + color "#3B82F6". Click Create.
Expected: popover closes, menu now shows "● Work" item. Status icon becomes blue "W".

- [ ] **Step 4: Launch a profile**

Click "Work" in the menu. Expected: Claude window opens. Status icon stays blue "W".
Check `~/.claude-multi/last-launched` contains "work".

- [ ] **Step 5: Verify CLI interop**

In a terminal:
```bash
swift run claude-multi create Personal --color '#10B981'
```
Click the menu-bar status item again.
Expected: "Personal" appears in the list (menu rebuilt fresh on open).

- [ ] **Step 6: Verify CLI launch records last-launched**

```bash
swift run claude-multi launch Personal
```
Then re-click the status item. Expected: status icon changes to green "P".

- [ ] **Step 7: Quit**

Click Quit in the menu. Expected: menu-bar icon disappears.

- [ ] **Step 8: Cleanup**

```bash
swift run claude-multi remove Work --delete-data
swift run claude-multi remove Personal --delete-data
```

---

## Task 9: Update docs

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update README**

Replace the menu-bar note at the bottom with:
```markdown
## Menu bar app

A companion menu-bar app is included:

    swift run claude-multi-bar &

It shows the last-launched profile as a colored letter badge in the menu bar.
Open the menu to launch profiles, create new ones, or quit. Alphabetical
profile list with colored dots.
```

- [ ] **Step 2: Commit**

```bash
git add -A
git commit -m "docs: document menu-bar app"
```

---

## Self-review notes

- **Spec coverage:** new `claude-multi-bar` target (Task 4), LastLaunchedTracker
  (Task 1), IconTinter.renderBadge (Task 2), ProfileManager.launch + Launcher
  seam + tracker injection + CLI refactor (Task 3), menu builder with
  alphabetical profile items + colored dots + Claude-missing guard (Task 5),
  status badge rendering with 18pt point size (Task 6), create popover
  with validation (Task 7), manual smoke test covering all GUI interactions
  (Task 8), docs (Task 9).
- **TDD:** Tasks 1-3 are fully unit-testable (LastLaunchedTracker,
  renderBadge dims, ProfileManager.launch records + throws; Launcher spy
  replaces real `open` so no GUI spawns during `swift test`). Tasks 4-7 are
  structural SwiftUI/AppKit code — build verification. Task 8 is manual-only.
- **Centralization:** ProfileManager.launch(id:) is the single launch point
  for both CLI and bar app. LastLaunchedTracker is injected — tests point it
  at temp files. Launcher is also injected (default = real `open`, tests use
  spy capturing the path). CLI call sites (`makeManager` in tests, CLI.swift)
  updated.
- **Menu freshness:** `menuWillOpen` rebuilds from `ProfileStore.load()` every
  time. No stale cache.
- **Constructor change:** ProfileManager gains `tracker: LastLaunchedTracker` +
  `launcher: Launcher` — all existing callers updated (CLI.swift,
  ProfileManagerTests.makeManager, AppDelegate). Default launcher value
  means CLI doesn't need to pass it.
- **Graceful Claude-missing:** AppDelegate uses `guard let` not `try!` — shows
  disabled error menu item instead of crashing.
- **Status icon sizing:** 44px bitmap rendered at 18pt point size — crisp on
  retina displays, fits in menu bar.
- **Deferred:** remove/migrate from menu bar, live-launch polling, preferences,
  login-item auto-launch, code-signing/notarization/.app packaging.
