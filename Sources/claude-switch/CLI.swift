import Foundation
import ProfileKit

enum CLI {
    static func run(_ args: [String]) -> Int32 {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let store = ProfileStore(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-switch/profiles.json"))
        let tracker = LastLaunchedTracker(
            fileURL: URL(fileURLWithPath: "\(home)/.claude-switch/last-launched"))
        let locator = ClaudeLocator()

        guard args.count >= 2 else { return usage() }
        let command = args[1]
        let rest = Array(args.dropFirst(2))

        do {
            let binary = try locator.binaryPath()
            let iconPath = try? locator.iconPath()
            let builder = StubAppBuilder(claudeBinaryPath: binary, baseIconPath: iconPath)
            let mgr = ProfileManager(
                store: store, builder: builder,
                appsDir: "\(home)/Applications",
                dataRoot: "\(home)/.claude-switch/data",
                tracker: tracker)

            switch command {
            case "create":
                guard let name = rest.first else { return usage() }
                let color = flagValue(rest, "--color") ?? "#3B82F6"
                let p = try mgr.create(name: name, color: color)
                print("Created \(p.name) -> \(p.appPath)")
            case "list":
                for p in try mgr.list() { print("\(p.id)\t\(p.name)\t\(p.color)") }
            case "launch":
                guard let name = rest.first else { return usage() }
                let id = Profile.slugify(name)
                do {
                    try mgr.launch(id: id)
                } catch ProfileStoreError.notFound {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
            case "signin":
                guard let name = rest.first, !name.hasPrefix("--") else { return usage() }
                do {
                    return try SignInCommand.run(
                        rest, manager: mgr, claudeBinaryPath: binary,
                        logPath: "\(home)/.claude-switch/signin.log")
                } catch ProfileStoreError.notFound {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
            case "migrate":
                let name = rest.first ?? "Main"
                let color = flagValue(rest, "--color") ?? "#10B981"
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let source = flagValue(rest, "--from")
                    ?? "\(home)/Library/Application Support/Claude"
                let p = try mgr.migrate(name: name, color: color, from: source)
                print("Migrated into \(p.name) (\(p.dataDir))")
            case "edit":
                guard let name = rest.first, let color = flagValue(rest, "--color") else {
                    return usage()
                }
                do {
                    let p = try mgr.setColor(id: Profile.slugify(name), color: color)
                    print("Updated \(p.name) color -> \(p.color)")
                } catch ProfileStoreError.notFound {
                    FileHandle.standardError.write(Data("No such profile: \(name)\n".utf8))
                    return 1
                }
            case "rename":
                guard rest.count == 2 else { return usage() }
                do {
                    let p = try mgr.rename(id: Profile.slugify(rest[0]), to: rest[1])
                    print("Renamed \(rest[0]) -> \(p.name)")
                } catch ProfileStoreError.notFound {
                    FileHandle.standardError.write(Data("No such profile: \(rest[0])\n".utf8))
                    return 1
                }
            case "remove":
                guard let name = rest.first else { return usage() }
                let deleteData = rest.contains("--delete-data")
                try mgr.remove(id: Profile.slugify(name), deleteData: deleteData)
                print("Removed \(name)")
            default:
                return usage()
            }
            return 0
        } catch ClaudeLocatorError.notFound {
            FileHandle.standardError.write(Data("Claude.app not found in /Applications.\n".utf8))
            return 1
        } catch {
            FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
            return 1
        }
    }

    private static func flagValue(_ args: [String], _ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private static func usage() -> Int32 {
        print("""
        claude-switch <command>
          create <name> [--color #RRGGBB]
          list
          launch <name>
          signin <name> [--yes]
          edit <name> --color #RRGGBB
          rename <old-name> <new-name>
          migrate [name] [--from <dir>] [--color #RRGGBB]
          remove <name> [--delete-data]
        """)
        return 2
    }
}
