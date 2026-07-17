import Foundation

public struct Profile: Codable, Equatable {
    public var id: String
    public var name: String
    public var color: String
    public var dataDir: String
    public var appPath: String

    public init(id: String, name: String, color: String, dataDir: String, appPath: String) {
        self.id = id
        self.name = name
        self.color = color
        self.dataDir = dataDir
        self.appPath = appPath
    }

    public static func slugify(_ name: String) -> String {
        let lowered = name.lowercased()
        let mapped = lowered.map { ch -> Character in
            (ch.isLetter || ch.isNumber) ? ch : "-"
        }
        let joined = String(mapped)
        let parts = joined.split(separator: "-", omittingEmptySubsequences: true)
        return parts.joined(separator: "-")
    }
}
