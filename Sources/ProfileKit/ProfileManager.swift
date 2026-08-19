import Foundation

public enum ProfileManagerError: Error, Equatable {
    case duplicateName(String)
    case invalidName(String)
}

public final class ProfileManager {
    public typealias Launcher = (String) throws -> Void

    public static let defaultLauncher: Launcher = { path in
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = [path]
        try p.run()
        p.waitUntilExit()
    }

    private let store: ProfileStore
    private let builder: StubAppBuilder
    private let appsDir: String
    private let dataRoot: String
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

    public func list() throws -> [Profile] { try store.load() }

    @discardableResult
    public func create(name: String, color: String) throws -> Profile {
        let id = Profile.slugify(name)
        if id.isEmpty {
            throw ProfileManagerError.invalidName(name)
        }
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

    @discardableResult
    public func migrate(name: String, color: String, from sourcePath: String) throws -> Profile {
        let profile = try create(name: name, color: color)
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourcePath) else { return profile }
        let items = try fm.contentsOfDirectory(atPath: sourcePath)
        for item in items {
            let from = sourcePath + "/" + item
            let to = profile.dataDir + "/" + item
            if fm.fileExists(atPath: to) { try fm.removeItem(atPath: to) }
            try fm.copyItem(atPath: from, toPath: to)
        }
        return profile
    }

    @discardableResult
    public func setColor(id: String, color: String) throws -> Profile {
        var profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        var updated = profile
        updated.color = color
        try builder.build(profile: updated)
        try store.update(updated)
        return updated
    }

    @discardableResult
    public func rename(id oldID: String, to newName: String) throws -> Profile {
        let profiles = try store.load()
        guard let old = profiles.first(where: { $0.id == oldID }) else {
            throw ProfileStoreError.notFound(oldID)
        }
        let newID = Profile.slugify(newName)
        if newID.isEmpty {
            throw ProfileManagerError.invalidName(newName)
        }
        if newID != oldID, profiles.contains(where: { $0.id == newID }) {
            throw ProfileManagerError.duplicateName(newName)
        }

        let fm = FileManager.default
        let newDataDir = "\(dataRoot)/\(newID)"
        if newID != oldID {
            if fm.fileExists(atPath: newDataDir) {
                try fm.removeItem(atPath: newDataDir)
            }
            if fm.fileExists(atPath: old.dataDir) {
                try fm.moveItem(atPath: old.dataDir, toPath: newDataDir)
            }
        }
        let newProfile = Profile(
            id: newID, name: newName, color: old.color,
            dataDir: newDataDir,
            appPath: "\(appsDir)/Claude - \(newName).app")

        if fm.fileExists(atPath: old.appPath) {
            try fm.removeItem(atPath: old.appPath)
        }
        try builder.build(profile: newProfile)

        try store.remove(id: oldID)
        try store.add(newProfile)

        if tracker.lastLaunchedId() == oldID {
            try tracker.record(id: newID)
        }
        return newProfile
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
