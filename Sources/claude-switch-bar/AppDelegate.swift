import AppKit
import SwiftUI
import ProfileKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var mgr: ProfileManager?
    private var tracker: LastLaunchedTracker!
    private var claudeMissing: Bool = false
    private var createWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let store = ProfileStore(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-switch/profiles.json"))
        tracker = LastLaunchedTracker(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-switch/last-launched"))
        let locator = ClaudeLocator()

        if let binary = try? locator.binaryPath() {
            let iconPath = try? locator.iconPath()
            let builder = StubAppBuilder(claudeBinaryPath: binary, baseIconPath: iconPath)
            mgr = ProfileManager(
                store: store, builder: builder,
                appsDir: "\(home)/Applications",
                dataRoot: "\(home)/.claude-switch/data",
                tracker: tracker)
            claudeMissing = false
        } else {
            claudeMissing = true
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = statusBadgeIcon()
            if let img {
                button.imagePosition = .imageOnly
                button.image = img
            } else {
                button.title = "CM"
            }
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
        let header = NSMenuItem(title: "Claude Switch", action: nil, keyEquivalent: "")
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
            let profiles = (try? mgr?.list()) ?? []
            for p in profiles.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
                let item = NSMenuItem(title: p.name, action: #selector(launchProfile(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = p.id
                item.image = coloredCircle(for: p.color)
                menu.addItem(item)
            }

            menu.addItem(.separator())

            let createItem = NSMenuItem(title: "+ New Profile…", action: #selector(openCreateDialog), keyEquivalent: "")
            createItem.target = self
            menu.addItem(createItem)
        }

        menu.addItem(.separator())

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
        do {
            try mgr?.launch(id: id)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not open \(sender.title)"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        if let button = statusItem.button {
            button.image = statusBadgeIcon()
        }
    }

    @objc private func openCreateDialog() {
        guard let mgr = mgr else { return }

        // If already open, just focus it.
        if let existing = createWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let view = CreateProfileView(
            mgr: mgr,
            onCreated: { [weak self] in
                self?.closeCreateWindow()
                if let button = self?.statusItem?.button {
                    button.image = self?.statusBadgeIcon()
                }
            },
            onCancel: { [weak self] in
                self?.closeCreateWindow()
            }
        )

        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "New Profile"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.delegate = self

        // Anchor near the status button: top-right under the menu bar icon.
        if let button = statusItem?.button,
           let buttonWindow = button.window {
            let buttonScreenRect = buttonWindow.convertToScreen(
                button.convert(button.bounds, to: nil))
            window.layoutIfNeeded()
            let size = window.frame.size
            let originX = buttonScreenRect.midX - size.width / 2
            let originY = buttonScreenRect.minY - size.height - 4
            window.setFrameOrigin(NSPoint(x: originX, y: originY))
        } else {
            window.center()
        }

        createWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func closeCreateWindow() {
        createWindow?.close()
        createWindow = nil
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === createWindow {
            createWindow = nil
        }
    }

    // MARK: - Status icon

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
        guard let accent = try? NSColor(hexString: "#D97706"),
              let rep = try? tinter.renderBadge(color: accent, letter: "M", pixels: 44),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        let image = NSImage(data: data)
        image?.isTemplate = false
        image?.size = NSSize(width: 18, height: 18)
        return image
    }
}
