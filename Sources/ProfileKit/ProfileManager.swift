import Foundation

public enum ProfileManagerError: Error, Equatable {
    case duplicateName(String)
    case invalidName(String)
}

public final class ProfileManager {
    public typealias Launcher = (String) throws -> Void

    private let store: ProfileStore
    private let builder: StubAppBuilder
    private let appsDir: String
    private let dataRoot: String
    private let tracker: LastLaunchedTracker
    private let launcher: Launcher

    public static let defaultLauncher: Launcher = { path in
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = [path]
        try p.run()
        p.waitUntilExit()
    }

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
        // Copy contents of source into the (already-created) empty data dir.
        let items = try fm.contentsOfDirectory(atPath: sourcePath)
        for item in items {
            let from = sourcePath + "/" + item
            let to = profile.dataDir + "/" + item
            if fm.fileExists(atPath: to) { try fm.removeItem(atPath: to) }
            try fm.copyItem(atPath: from, toPath: to)
        }
        return profile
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
