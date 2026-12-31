import AppKit
import Foundation

public enum ProfileManagerError: Error, Equatable {
    case duplicateName(String)
    case invalidName(String)
    case dataDirExists(String)
    case profileRunning(String)
    case sourceNotFound(String)
    case sourceInUse(String)
}

extension ProfileManagerError: LocalizedError, CustomStringConvertible {
    public var description: String {
        switch self {
        case .duplicateName(let name):
            return "a profile named \"\(name)\" already exists"
        case .invalidName(let name):
            return "invalid name \"\(name)\": use at least one letter or number, and no \"/\""
        case .dataDirExists(let path):
            return "data from an earlier profile already exists at \(path); move or delete it first"
        case .profileRunning(let name):
            return "\(name) is running; quit it first"
        case .sourceNotFound(let path):
            return "no folder to migrate from at \(path)"
        case .sourceInUse(let path):
            return "the Claude app using \(path) is running; quit it first"
        }
    }

    public var errorDescription: String? { description }
}

public final class ProfileManager {
    public typealias Launcher = (String) throws -> Void

    public static let defaultLauncher: Launcher = { path in
        try OpenCommand.run([path])
    }

    /// Where the regular Claude app keeps its data.
    public static let defaultClaudeDataDir =
        FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Application Support/Claude"

    private let store: ProfileStore
    private let builder: StubAppBuilder
    private let appsDir: String
    private let dataRoot: String
    private let tracker: LastLaunchedTracker
    private let claudeDataDir: String
    private let launcher: Launcher

    public init(store: ProfileStore, builder: StubAppBuilder,
                appsDir: String, dataRoot: String,
                tracker: LastLaunchedTracker,
                claudeDataDir: String = ProfileManager.defaultClaudeDataDir,
                launcher: @escaping Launcher = ProfileManager.defaultLauncher) {
        self.store = store
        self.builder = builder
        self.appsDir = appsDir
        self.dataRoot = dataRoot
        self.tracker = tracker
        self.claudeDataDir = claudeDataDir
        self.launcher = launcher
    }

    public func list() throws -> [Profile] { try store.load() }

    /// Ids of the profiles whose Claude app is open.
    public func runningIDs() throws -> Set<String> {
        let open = Set(try runningClaudeApps().compactMap(\.dataDir).map(Self.resolved))
        return Set(try list().filter { open.contains(Self.resolved($0.dataDir)) }.map(\.id))
    }

    private func runningClaudeApps() throws -> [ClaudeProcess] {
        ClaudeProcess.parse(try ClaudeProcess.snapshot(), binaryPath: builder.claudeBinaryPath)
    }

    @discardableResult
    public func create(name: String, color: String) throws -> Profile {
        let id = try Self.validatedID(for: name)
        _ = try NSColor(hexString: color)
        if try store.load().contains(where: { $0.id == id }) {
            throw ProfileManagerError.duplicateName(name)
        }
        let appPath = "\(appsDir)/Claude - \(name).app"
        let dataDir = "\(dataRoot)/\(id)"
        let profile = Profile(id: id, name: name, color: color,
                              dataDir: dataDir, appPath: appPath)
        try FileManager.default.createDirectory(
            atPath: dataDir, withIntermediateDirectories: true)
        try builder.build(profile: profile)
        try store.add(profile)
        return profile
    }

    /// Creates a profile from a copy of `sourcePath`. Never overwrites existing data,
    /// and leaves no profile behind if it fails.
    @discardableResult
    public func migrate(name: String, color: String, from sourcePath: String) throws -> Profile {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: sourcePath, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ProfileManagerError.sourceNotFound(sourcePath)
        }
        let id = try Self.validatedID(for: name)
        _ = try NSColor(hexString: color)
        if try store.load().contains(where: { $0.id == id }) {
            throw ProfileManagerError.duplicateName(name)
        }
        // May hold data kept by `remove`.
        let dataDir = "\(dataRoot)/\(id)"
        if fm.fileExists(atPath: dataDir) {
            throw ProfileManagerError.dataDirExists(dataDir)
        }
        // Copying databases while Claude writes to them can corrupt the copy.
        if try isSourceInUse(sourcePath) {
            throw ProfileManagerError.sourceInUse(sourcePath)
        }

        // Copy under a temporary name, so an interrupted copy never looks like a profile.
        try fm.createDirectory(atPath: dataRoot, withIntermediateDirectories: true)
        let staged = "\(dataRoot)/.migrating-\(UUID().uuidString)"
        do {
            try fm.copyItem(atPath: Self.resolved(sourcePath), toPath: staged)
            try fm.moveItem(atPath: staged, toPath: dataDir)
        } catch {
            try? fm.removeItem(atPath: staged)
            throw error
        }
        do {
            return try create(name: name, color: color)
        } catch {
            try? fm.removeItem(atPath: dataDir)
            throw error
        }
    }

    private func isSourceInUse(_ sourcePath: String) throws -> Bool {
        let source = Self.resolved(sourcePath)
        return try runningClaudeApps().contains { Self.resolved($0.dataDir ?? claudeDataDir) == source }
    }

    private static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    @discardableResult
    public func setColor(id: String, color: String) throws -> Profile {
        guard var profile = try store.load().first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        _ = try NSColor(hexString: color)
        profile.color = color
        try builder.build(profile: profile)
        try store.update(profile)
        return profile
    }

    /// Renames a profile, moving its data dir when the id changes.
    /// If any step fails, the completed steps are undone and the error rethrown.
    @discardableResult
    public func rename(id oldID: String, to newName: String) throws -> Profile {
        let profiles = try store.load()
        guard let old = profiles.first(where: { $0.id == oldID }) else {
            throw ProfileStoreError.notFound(oldID)
        }
        let newID = try Self.validatedID(for: newName)
        if newID != oldID, profiles.contains(where: { $0.id == newID }) {
            throw ProfileManagerError.duplicateName(newName)
        }

        let fm = FileManager.default
        var renamed = old
        renamed.id = newID
        renamed.name = newName
        renamed.appPath = "\(appsDir)/Claude - \(newName).app"
        if newID != oldID { renamed.dataDir = "\(dataRoot)/\(newID)" }

        let movesData = renamed.dataDir != old.dataDir
        if movesData {
            // May hold data kept by `remove`; never overwrite it.
            if fm.fileExists(atPath: renamed.dataDir) {
                throw ProfileManagerError.dataDirExists(renamed.dataDir)
            }
            if try Self.isDataDirInUse(old.dataDir) {
                throw ProfileManagerError.profileRunning(old.name)
            }
        }

        // Work next to the final location so every step is a same-volume move.
        let token = UUID().uuidString
        let stagedApp = "\(appsDir)/.claude-switch-new-\(token).app"
        let retiredApp = "\(appsDir)/.claude-switch-old-\(token).app"

        var undo: [() -> Void] = []
        do {
            undo.append { try? fm.removeItem(atPath: stagedApp) }
            var staged = renamed
            staged.appPath = stagedApp
            try builder.build(profile: staged)

            if fm.fileExists(atPath: old.appPath) {
                try fm.moveItem(atPath: old.appPath, toPath: retiredApp)
                undo.append { try? fm.moveItem(atPath: retiredApp, toPath: old.appPath) }
            }
            try fm.moveItem(atPath: stagedApp, toPath: renamed.appPath)
            undo.append { try? fm.removeItem(atPath: renamed.appPath) }

            if movesData, fm.fileExists(atPath: old.dataDir) {
                try fm.moveItem(atPath: old.dataDir, toPath: renamed.dataDir)
                undo.append { try? fm.moveItem(atPath: renamed.dataDir, toPath: old.dataDir) }
            }
            try store.replace(id: oldID, with: renamed)
        } catch {
            undo.reversed().forEach { $0() }
            throw error
        }

        // The rename is saved; leftovers here must not report it as failed.
        try? fm.removeItem(atPath: retiredApp)
        if tracker.lastLaunchedId() == oldID {
            try? tracker.record(id: newID)
        }
        return renamed
    }

    private static func validatedID(for name: String) throws -> String {
        let id = Profile.slugify(name)
        // "/" would turn the app name into a nested path.
        if id.isEmpty || name.contains("/") {
            throw ProfileManagerError.invalidName(name)
        }
        return id
    }

    /// Whether any process was started with this `--user-data-dir`.
    private static func isDataDirInUse(_ dataDir: String) throws -> Bool {
        let flag = "--user-data-dir=\(dataDir)"
        return try ClaudeProcess.snapshot()
            .split(separator: "\n")
            .contains { $0.hasSuffix(flag) || $0.contains(flag + " ") }
    }

    public func launch(id: String) throws {
        let profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        try launcher(profile.appPath)
        try tracker.record(id: id)
    }

    public func remove(id: String, deleteData: Bool) throws {
        let profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        if deleteData, try Self.isDataDirInUse(profile.dataDir) {
            throw ProfileManagerError.profileRunning(profile.name)
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: profile.appPath) {
            try fm.removeItem(atPath: profile.appPath)
        }
        if deleteData, fm.fileExists(atPath: profile.dataDir) {
            try fm.removeItem(atPath: profile.dataDir)
        }
        try store.remove(id: id)
    }
}
