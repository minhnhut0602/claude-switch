import ServiceManagement

/// Opens this app when the user logs in to the Mac.
@available(macOS 13, *)
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Turned on here, but switched off by the user in System Settings.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func turnOn() throws { try SMAppService.mainApp.register() }
    static func turnOff() throws { try SMAppService.mainApp.unregister() }
    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
