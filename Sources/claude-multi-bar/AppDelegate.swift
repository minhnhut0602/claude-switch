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
