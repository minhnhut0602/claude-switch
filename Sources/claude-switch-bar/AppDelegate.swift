import AppKit
import SwiftUI
import ProfileKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var mgr: ProfileManager?
    private var claudeBinaryPath = ""
    private let signIn = SignInController()
    private var quitAfterSignIn = false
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
            claudeBinaryPath = binary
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
            let profiles = ((try? mgr?.list()) ?? [])
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            let running = (try? mgr?.runningIDs()) ?? []
            for p in profiles {
                // Launching another Claude app now could catch the sign-in link.
                let item = NSMenuItem(
                    title: p.name, action: signIn.isRunning ? nil : #selector(launchProfile(_:)),
                    keyEquivalent: "")
                item.target = self
                item.representedObject = p.id
                if running.contains(p.id) {
                    item.state = .on
                    item.toolTip = "\(p.name) is running"
                }
                item.image = coloredCircle(for: p.color)
                menu.addItem(item)
            }

            menu.addItem(.separator())

            let createItem = NSMenuItem(title: "+ New Profile…", action: #selector(openCreateDialog), keyEquivalent: "")
            createItem.target = self
            menu.addItem(createItem)

            if let name = signIn.profileName {
                menu.addItem(.separator())
                menu.addItem(NSMenuItem(
                    title: "Signing in to \(name)…", action: nil, keyEquivalent: ""))
                let cancel = NSMenuItem(
                    title: "Cancel Sign-In", action: #selector(cancelSignIn), keyEquivalent: "")
                cancel.target = self
                menu.addItem(cancel)
            } else if !profiles.isEmpty {
                let manage = NSMenuItem(title: "Manage Profiles", action: nil, keyEquivalent: "")
                manage.submenu = manageMenu(profiles)
                menu.addItem(manage)
            }
        }

        menu.addItem(.separator())

        if #available(macOS 13, *) {
            let loginItem = NSMenuItem(
                title: "Open at Login", action: #selector(toggleOpenAtLogin), keyEquivalent: "")
            loginItem.target = self
            loginItem.state = LoginItem.isOn ? .on : .off
            menu.addItem(loginItem)
        }

        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    private func manageMenu(_ profiles: [Profile]) -> NSMenu {
        let menu = NSMenu()
        for profile in profiles {
            let actions = NSMenu()
            for (title, action) in [
                ("Sign In…", #selector(signInProfile(_:))),
                ("Rename…", #selector(renameProfile(_:))),
                ("Change Color…", #selector(recolorProfile(_:))),
                ("Remove…", #selector(removeProfile(_:))),
            ] {
                let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
                item.target = self
                item.representedObject = profile
                actions.addItem(item)
            }
            let item = NSMenuItem(title: profile.name, action: nil, keyEquivalent: "")
            item.image = coloredCircle(for: profile.color)
            item.submenu = actions
            menu.addItem(item)
        }
        return menu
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
            ProfileDialogs.showError("Could not open \(sender.title)", error.localizedDescription)
        }
        refreshBadge()
    }

    @objc private func renameProfile(_ sender: NSMenuItem) {
        guard let mgr, let profile = sender.representedObject as? Profile,
              let name = ProfileDialogs.askText(
                title: "Rename \(profile.name)", message: "Quit the profile first if it is running.",
                value: profile.name, button: "Rename"),
              name != profile.name else { return }
        perform("Could not rename \(profile.name)") { try mgr.rename(id: profile.id, to: name) }
    }

    @objc private func recolorProfile(_ sender: NSMenuItem) {
        guard let mgr, let profile = sender.representedObject as? Profile,
              let color = ProfileDialogs.askText(
                title: "Change color of \(profile.name)", message: "Enter a hex color like #3B82F6.",
                value: profile.color, button: "Change") else { return }
        perform("Could not change color") { try mgr.setColor(id: profile.id, color: color) }
    }

    @objc private func removeProfile(_ sender: NSMenuItem) {
        guard let mgr, let profile = sender.representedObject as? Profile,
              let deleteData = ProfileDialogs.confirmRemove(profile) else { return }
        perform("Could not remove \(profile.name)") {
            try mgr.remove(id: profile.id, deleteData: deleteData)
        }
    }

    @objc private func signInProfile(_ sender: NSMenuItem) {
        guard let mgr, let profile = sender.representedObject as? Profile else { return }
        let session = ProfileSignIn(manager: mgr, claudeBinaryPath: claudeBinaryPath)
        let title = "Could not sign in to \(profile.name)"
        // Checked here so nobody is asked to quit apps for nothing.
        if ProfileSignIn.isSignedIn(dataDir: profile.dataDir) {
            ProfileDialogs.showError(
                "\(profile.name) is already signed in",
                "There is nothing to do. Click \(profile.name) in the menu to open it.\n\n"
                    + "If its window still shows the sign-in screen, keep that window open "
                    + "and choose Sign In… again.")
            return
        }
        do {
            let others = try session.otherApps(than: profile).map { try session.name(of: $0) }
            if !others.isEmpty, !ProfileDialogs.confirmSignIn(profile, quitting: others) { return }
        } catch {
            ProfileDialogs.showError(title, error.localizedDescription)
            return
        }
        signIn.start(session, profile: profile) { [weak self] error, warnings in
            guard let self else { return }
            self.refreshBadge()
            if self.quitAfterSignIn {
                NSApp.reply(toApplicationShouldTerminate: true)
                return
            }
            if let error, error as? ProfileSignInError != .cancelled {
                ProfileDialogs.showError(
                    title, ([error.localizedDescription] + warnings).joined(separator: "\n"))
            } else if !warnings.isEmpty {
                ProfileDialogs.showError("Some Claude apps did not reopen",
                                         warnings.joined(separator: "\n"))
            }
        }
    }

    @available(macOS 13, *)
    @objc private func toggleOpenAtLogin() {
        do {
            if LoginItem.isOn {
                try LoginItem.turnOff()
                return
            }
            // Fails when the user switched it off in System Settings; handled below.
            if !LoginItem.needsApproval { try LoginItem.turnOn() }
        } catch where !LoginItem.needsApproval {
            ProfileDialogs.showError("Could not change Open at Login", error.localizedDescription)
            return
        } catch {}
        if LoginItem.needsApproval {
            ProfileDialogs.showError(
                "Allow Claude Switch Bar to open at login",
                "macOS has it switched off. Turn on Claude Switch Bar in the Login Items list "
                    + "that opens next.")
            LoginItem.openSettings()
        }
    }

    @objc private func cancelSignIn() { signIn.cancel() }

    /// Quitting mid sign-in would leave the other Claude apps closed.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard signIn.isRunning else { return .terminateNow }
        quitAfterSignIn = true
        signIn.cancel()
        return .terminateLater
    }

    private func perform<T>(_ failureTitle: String, _ action: () throws -> T) {
        do {
            _ = try action()
        } catch {
            ProfileDialogs.showError(failureTitle, error.localizedDescription)
        }
        refreshBadge()
    }

    private func refreshBadge() {
        statusItem.button?.image = statusBadgeIcon()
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
                self?.refreshBadge()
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
