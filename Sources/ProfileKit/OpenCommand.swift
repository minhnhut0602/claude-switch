import Foundation

public struct OpenCommandError: LocalizedError, CustomStringConvertible {
    public let message: String

    public var description: String { message }
    public var errorDescription: String? { message }
}

enum OpenCommand {
    /// Runs `/usr/bin/open` and throws what it printed if it fails.
    static func run(_ arguments: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = arguments
        let errors = Pipe()
        p.standardError = errors
        try p.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            let text = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw OpenCommandError(
                message: text.isEmpty ? "open failed with status \(p.terminationStatus)" : text)
        }
    }
}
