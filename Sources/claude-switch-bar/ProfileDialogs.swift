import AppKit
import ProfileKit

enum ProfileDialogs {
    static func showError(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        // Error texts start in lowercase because the CLI prints them after "Error: ".
        alert.informativeText = message.prefix(1).uppercased() + message.dropFirst()
        run(alert)
    }

    /// The trimmed text, or nil if cancelled.
    static func askText(title: String, message: String, value: String, button: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(string: value)
        field.frame = NSRect(x: 0, y: 0, width: 230, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard run(alert) == .alertFirstButtonReturn else { return nil }
        return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether to delete the data too, or nil if cancelled.
    static func confirmRemove(_ profile: Profile) -> Bool? {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Remove \(profile.name)?"
        alert.informativeText = "The profile's app is deleted. Its data stays in \(profile.dataDir) "
            + "unless you also delete it."
        let remove = alert.addButton(withTitle: "Remove")
        remove.hasDestructiveAction = true
        remove.keyEquivalent = ""  // Return must not remove by accident.
        alert.addButton(withTitle: "Cancel")
        let deleteData = NSButton(
            checkboxWithTitle: "Also delete its sign-in and data (cannot be undone)",
            target: nil, action: nil)
        alert.accessoryView = deleteData
        guard run(alert) == .alertFirstButtonReturn else { return nil }
        return deleteData.state == .on
    }

    static func confirmSignIn(_ profile: Profile, quitting apps: [String]) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Sign in to \(profile.name)?"
        alert.informativeText = "These apps will quit, then reopen after you sign in:\n\n"
            + apps.joined(separator: "\n")
            + "\n\nClaude sessions running in them will be interrupted."
        alert.addButton(withTitle: "Quit and Sign In")
        alert.addButton(withTitle: "Cancel")
        return run(alert) == .alertFirstButtonReturn
    }

    @discardableResult
    private static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
