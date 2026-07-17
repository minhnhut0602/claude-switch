import Foundation

public enum ClaudeLocatorError: Error, Equatable {
    case notFound
}

public struct ClaudeLocator {
    private let searchPaths: [String]

    public init(searchPaths: [String] = ["/Applications/Claude.app"]) {
        self.searchPaths = searchPaths
    }

    public func binaryPath() throws -> String {
        for appPath in searchPaths {
            let bin = appPath + "/Contents/MacOS/Claude"
            if FileManager.default.fileExists(atPath: bin) {
                return bin
            }
        }
        throw ClaudeLocatorError.notFound
    }

    public func iconPath() throws -> String {
        for appPath in searchPaths {
            let icon = appPath + "/Contents/Resources/electron.icns"
            if FileManager.default.fileExists(atPath: icon) {
                return icon
            }
        }
        throw ClaudeLocatorError.notFound
    }
}
