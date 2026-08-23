// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "AgentsPanel",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "AgentsPanel",
            path: "Sources/AgentsPanel",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
