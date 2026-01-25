// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Katharsis",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "katharsis", targets: ["Katharsis"]),
        .library(name: "KatharsisCore", targets: ["KatharsisCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0"),
    ],
    targets: [
        // Core library (testable)
        .target(
            name: "KatharsisCore",
            dependencies: [],
            path: "Sources/Core"
        ),
        // Main executable
        .executableTarget(
            name: "Katharsis",
            dependencies: [
                "KatharsisCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources",
            sources: ["App", "CLI", "Config"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreServices"),
                .linkedFramework("DiskArbitration"),
            ]
        ),
        // Test target (swift-testing is built into Swift 6)
        .testTarget(
            name: "KatharsisTests",
            dependencies: [
                "KatharsisCore",
            ],
            path: "Tests"
        ),
    ]
)
