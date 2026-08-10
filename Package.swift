// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "claude-switch",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "ProfileKit"),
        .executableTarget(
            name: "claude-switch",
            dependencies: ["ProfileKit"]
        ),
        .executableTarget(
            name: "claude-switch-bar",
            dependencies: ["ProfileKit"]
        ),
        .testTarget(
            name: "ProfileKitTests",
            dependencies: ["ProfileKit"]
        ),
    ]
)
