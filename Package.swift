// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "claude-multi",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "ProfileKit"),
        .executableTarget(
            name: "claude-multi",
            dependencies: ["ProfileKit"]
        ),
        .executableTarget(
            name: "claude-multi-bar",
            dependencies: ["ProfileKit"]
        ),
        .testTarget(
            name: "ProfileKitTests",
            dependencies: ["ProfileKit"]
        ),
    ]
)
