import Foundation

/// A running Claude desktop app (its main process, not the helpers).
public struct ClaudeProcess: Equatable {
    public let pid: Int32
    /// nil for the regular Claude app, which is started without `--user-data-dir`.
    public let dataDir: String?

    public init(pid: Int32, dataDir: String?) {
        self.pid = pid
        self.dataDir = dataDir
    }

    /// All processes, one per line, as `pid ppid command`.
    public static func snapshot() throws -> String {
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-axww", "-o", "pid=,ppid=,command="]
        let output = Pipe()
        ps.standardOutput = output
        try ps.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    public static func parse(_ snapshot: String, binaryPath: String) -> [ClaudeProcess] {
        rows(snapshot).compactMap { row in
            guard row.command == binaryPath || row.command.hasPrefix(binaryPath + " ") else { return nil }
            var dataDir: String?
            if let flag = row.command.range(of: " --user-data-dir=") {
                let rest = row.command[flag.upperBound...]
                dataDir = String(rest[..<(rest.range(of: " --")?.lowerBound ?? rest.endIndex)])
            }
            return ClaudeProcess(pid: row.pid, dataDir: dataDir)
        }
    }

    /// Parent, grandparent, … of `pid`.
    public static func ancestors(of pid: Int32, in snapshot: String) -> [Int32] {
        let parents = Dictionary(rows(snapshot).map { ($0.pid, $0.parent) }, uniquingKeysWith: { a, _ in a })
        var result: [Int32] = []
        var current = pid
        while let parent = parents[current], parent > 0, !result.contains(parent) {
            result.append(parent)
            current = parent
        }
        return result
    }

    private static func rows(_ snapshot: String) -> [(pid: Int32, parent: Int32, command: String)] {
        snapshot.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int32(parts[0]), let parent = Int32(parts[1]) else { return nil }
            return (pid, parent, parts[2].trimmingCharacters(in: .whitespaces))
        }
    }
}
