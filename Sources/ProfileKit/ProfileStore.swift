import Foundation

public enum ProfileStoreError: Error, Equatable {
    case duplicateID(String)
    case notFound(String)
}

extension ProfileStoreError: LocalizedError, CustomStringConvertible {
    public var description: String {
        switch self {
        case .duplicateID(let id): return "a profile with id \"\(id)\" already exists"
        case .notFound(let id): return "no profile with id \"\(id)\""
        }
    }

    public var errorDescription: String? { description }
}

public final class ProfileStore {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    private struct Root: Codable { var profiles: [Profile] }

    public func load() throws -> [Profile] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(Root.self, from: data).profiles
    }

    private func save(_ profiles: [Profile]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(Root(profiles: profiles)).write(to: fileURL, options: .atomic)
    }

    public func add(_ profile: Profile) throws {
        var profiles = try load()
        guard !profiles.contains(where: { $0.id == profile.id }) else {
            throw ProfileStoreError.duplicateID(profile.id)
        }
        profiles.append(profile)
        try save(profiles)
    }

    public func update(_ profile: Profile) throws {
        try replace(id: profile.id, with: profile)
    }

    /// Swaps the entry with `id` for `profile` in a single save, keeping its position.
    public func replace(id: String, with profile: Profile) throws {
        var profiles = try load()
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        if profile.id != id, profiles.contains(where: { $0.id == profile.id }) {
            throw ProfileStoreError.duplicateID(profile.id)
        }
        profiles[idx] = profile
        try save(profiles)
    }

    public func remove(id: String) throws {
        var profiles = try load()
        guard profiles.contains(where: { $0.id == id }) else {
            throw ProfileStoreError.notFound(id)
        }
        profiles.removeAll { $0.id == id }
        try save(profiles)
    }
}
