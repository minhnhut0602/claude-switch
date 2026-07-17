import Foundation

public final class LastLaunchedTracker {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func lastLaunchedId() -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func record(id: String) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try id.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
